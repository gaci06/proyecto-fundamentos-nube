#!/usr/bin/env bash
# Se ejecuta DENTRO de la VM, lanzado por el pipeline con `az vm run-command`.
# Despliega una imagen nueva y deja la base de datos preparada. Es idempotente:
# se puede repetir en cada merge sin efectos secundarios.
#
# Variables (las pasa el pipeline):
#   ACR_NAME, IMAGE, STORAGE_ACCOUNT, KEY_VAULT, PG_HOST, PG_DATABASE, PG_ADMIN_USER
#   PG_ADMIN_PASSWORD  -> parámetro protegido: no aparece en los logs ni en la VM.
#
# Nada de este script escribe secretos en disco.
set -euo pipefail

: "${ACR_NAME:?}" "${IMAGE:?}" "${STORAGE_ACCOUNT:?}" "${KEY_VAULT:?}"
: "${PG_HOST:?}" "${PG_DATABASE:?}" "${PG_ADMIN_USER:?}" "${PG_ADMIN_PASSWORD:?}"

echo "==> Esperando a que termine cloud-init (Docker y Azure CLI)"
cloud-init status --wait >/dev/null || true

echo "==> Login con la identidad gestionada de la VM"
az login --identity --output none

echo "==> Descargando la imagen $IMAGE (rol AcrPull)"
az acr login --name "$ACR_NAME" --output none
docker pull "$IMAGE"

echo "==> Configuración no secreta en /etc/bixi/etl.env"
install -d -m 0755 /etc/bixi /var/lib/bixi-cache
chown 1000:1000 /var/lib/bixi-cache
cat > /etc/bixi/etl.env <<EOF
IMAGE=$IMAGE
ACR_NAME=$ACR_NAME
KEY_VAULT=$KEY_VAULT
PGHOST=$PG_HOST
PGDATABASE=$PG_DATABASE
PGUSER=etl_user
PGSSLMODE=require
AZURE_STORAGE_ACCOUNT_NAME=$STORAGE_ACCOUNT
EOF
chmod 0644 /etc/bixi/etl.env

echo "==> Instalando el lanzador /usr/local/bin/bixi-etl"
cat > /usr/local/bin/bixi-etl <<'EOF'
#!/usr/bin/env bash
# Lanza la ETL (o eda/predict) en un contenedor.
# Uso: bixi-etl --month 2025-01 [--from-blob]
#      bixi-etl eda --output-dir /cache/reports
# La contraseña del usuario ETL se lee de Key Vault con la identidad de la VM
# justo al arrancar y se pasa como variable de entorno: no se guarda en disco.
set -euo pipefail
set -a; . /etc/bixi/etl.env; set +a

az login --identity --output none
PGPASSWORD="$(az keyvault secret show --vault-name "$KEY_VAULT" \
  --name pg-etl-password --query value --output tsv)"
export PGPASSWORD

cmd=(etl)
if [[ "${1:-}" == "eda" || "${1:-}" == "predict" ]]; then cmd=("$1"); shift; fi

exec docker run --rm \
  --name "bixi-${cmd[0]}-$(date +%s)" \
  -e PGHOST -e PGDATABASE -e PGUSER -e PGPASSWORD -e PGSSLMODE \
  -e AZURE_STORAGE_ACCOUNT_NAME \
  -e IMAGE_TAG="${IMAGE##*:}" \
  -v /var/lib/bixi-cache:/cache \
  "$IMAGE" "${cmd[@]}" "$@"
EOF
chmod 0755 /usr/local/bin/bixi-etl

echo "==> Preparando PostgreSQL: esquema y usuario ETL con permisos mínimos"
workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
docker run --rm --entrypoint cat "$IMAGE" /app/sql/schema.sql > "$workdir/schema.sql"
docker run --rm --entrypoint cat "$IMAGE" /app/sql/create_etl_role.sql > "$workdir/create_etl_role.sql"

ETL_DB_PASSWORD="$(az keyvault secret show --vault-name "$KEY_VAULT" \
  --name pg-etl-password --query value --output tsv)"

export PGHOST="$PG_HOST" PGDATABASE="$PG_DATABASE" PGUSER="$PG_ADMIN_USER" \
       PGPASSWORD="$PG_ADMIN_PASSWORD" PGSSLMODE=require ETL_DB_PASSWORD
psql -v ON_ERROR_STOP=1 -q -f "$workdir/schema.sql"
psql -v ON_ERROR_STOP=1 -q -f "$workdir/create_etl_role.sql"
unset PGPASSWORD ETL_DB_PASSWORD PG_ADMIN_PASSWORD

echo "==> Comprobación: la imagen arranca"
docker run --rm "$IMAGE" etl --help >/dev/null

echo "==> Limpieza de imágenes antiguas"
docker image prune -af --filter "until=72h" >/dev/null || true

echo "Despliegue correcto: $IMAGE"

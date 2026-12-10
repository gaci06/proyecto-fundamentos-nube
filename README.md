# Proyecto Fundamentos + Nube · BIXI Montreal

ETL de los viajes de BIXI (Montreal, enero 2025 – junio 2026) que se ejecuta en Azure y carga los datos en
PostgreSQL Flexible. Sobre esa base de datos se hace la limpieza, el análisis exploratorio y la predicción del
2.º semestre de 2026.

Proyecto común de *Fundamentos de la ciencia de datos* e *Infraestructuras y Servicios en la Nube*.

## Estructura

| Carpeta / fichero | Contenido |
| --- | --- |
| `src/etl/` | ETL (`etl --month AAAA-MM`), análisis (`eda`) y predicción (`predict`) |
| `sql/` | Esquema de PostgreSQL y usuario `etl_user` con permisos mínimos |
| `tests/` | Tests de extracción, transformación, carga e informes |
| `terraform/` | Infraestructura de Azure por módulos (ver `terraform/README.md`) |
| `terraform/bootstrap/` | Estado remoto, identidades OIDC y presupuesto (se aplica una vez) |
| `Dockerfile` | Imagen de la ETL, instalada con `uv sync` desde `uv.lock`, sin secretos |
| `scripts/` | Despliegue en la VM (`vm-deploy.sh`) y ejecución remota (`run-on-vm.sh`) |
| `.github/workflows/` | `ci.yml` (pull requests), `deploy.yml` (merge en `main`), `etl-month.yml` (cargar un mes) |

## Arquitectura en una frase

GitHub Actions (OIDC, sin secretos) → `terraform apply` → imagen en **ACR** → la **VM** la descarga con su
identidad gestionada → el contenedor lee los originales de **Blob** (`raw/AAAA/MM/`), deja los intermedios en
`intermediate/` y carga en **PostgreSQL** con el usuario `etl_user`, cuya contraseña la VM lee de **Key Vault**
al arrancar el contenedor.

---

## 1. Requisitos

Necesitas Git, uv, Azure CLI y Terraform ≥ 1.11. Docker y `psql` son opcionales (solo para construir la
imagen en local o consultar la base de datos).

### Windows (con WSL)

Todo se ejecuta **dentro de Ubuntu en WSL**, no en PowerShell.

1. En PowerShell como administrador: `wsl --install -d Ubuntu`, reinicia y crea tu usuario de Ubuntu.
2. Abre la terminal **Ubuntu** y ejecuta:

```bash
sudo apt-get update
sudo apt-get install -y git curl unzip gnupg software-properties-common postgresql-client

# uv
curl -LsSf https://astral.sh/uv/install.sh | sh
source ~/.local/bin/env

# Azure CLI
curl -sL https://aka.ms/InstallAzureCLIDeb | sudo bash

# Terraform (repositorio oficial de HashiCorp)
wget -O- https://apt.releases.hashicorp.com/gpg | sudo gpg --dearmor -o /usr/share/keyrings/hashicorp.gpg
echo "deb [signed-by=/usr/share/keyrings/hashicorp.gpg] https://apt.releases.hashicorp.com $(lsb_release -cs) main" \
  | sudo tee /etc/apt/sources.list.d/hashicorp.list
sudo apt-get update && sudo apt-get install -y terraform
```

Docker (opcional): instala Docker Desktop en Windows y activa *Settings → Resources → WSL integration → Ubuntu*.

> Trabaja dentro de tu carpeta de Linux (`cd ~`), no en `/mnt/c/...`: es mucho más rápido y evita problemas de
> saltos de línea.

### macOS

Con [Homebrew](https://brew.sh):

```bash
brew install git uv azure-cli libpq
brew tap hashicorp/tap && brew install hashicorp/tap/terraform
echo 'export PATH="$(brew --prefix libpq)/bin:$PATH"' >> ~/.zshrc && source ~/.zshrc   # psql
```

Docker (opcional): `brew install --cask docker` y abre Docker Desktop una vez.

### Comprobar

```bash
git --version && uv --version && az version --output table && terraform version
```

---

## 2. Clonar y ejecutar los tests

```bash
git clone https://github.com/gaci06/proyecto-fundamentos-nube.git
cd proyecto-fundamentos-nube
uv sync            # crea .venv con las versiones exactas de uv.lock
uv run pytest      # tests de la ETL (los de PostgreSQL se saltan si no hay TEST_DATABASE_URL)
```

Para lanzar también los tests de carga contra un PostgreSQL local (con Docker):

```bash
docker run -d --name pg-test -e POSTGRES_PASSWORD=postgres -p 5432:5432 postgres:16
TEST_DATABASE_URL="postgresql://postgres:postgres@localhost:5432/postgres?sslmode=disable" uv run pytest -v
docker rm -f pg-test
```

## 3. Construir la imagen en local (opcional)

```bash
docker build -t bixi-etl .
docker run --rm bixi-etl etl --help
```

---

## 4. Acceso a Azure

Los miembros del grupo tienen rol en el grupo `rg-bixi` (lectura), en Key Vault (leer secretos) y en Blob.

```bash
az login                                   # abre el navegador
az account set --subscription f4b66d82-e93d-4be4-bebc-2f8d71106d49
```

**Tu IP y tu clave SSH.** El NSG de la VM y el firewall de PostgreSQL solo dejan entrar a las IP del grupo.
Para añadir la tuya, abre un pull request que edite `terraform/prod.tfvars`:

```bash
curl -s https://api.ipify.org          # tu IP pública → allowed_ips
ssh-keygen -t ed25519                  # si no tienes clave (Enter a todo)
cat ~/.ssh/id_ed25519.pub              # clave PÚBLICA → ssh_public_keys
```

Al fusionar el PR, el pipeline aplica la IP en el NSG y en el firewall de PostgreSQL. La clave SSH, en cambio,
no llega sola a la VM (Terraform ignora los cambios de `admin_ssh_key` para no recrearla): después del merge,
Gonzalo la añade con:

```bash
az vm user update -g rg-bixi -n vm-bixi-etl -u azureuser --ssh-key-value "ssh-ed25519 AAAA..."
```

Nada más se cambia a mano en el portal.

### Ver la infraestructura (solo lectura)

```bash
cd terraform
terraform init
terraform output                          # nombres de la VM, ACR, Key Vault, PostgreSQL...
terraform plan -lock=false -var-file=prod.tfvars
cd ..
```

`terraform apply` **nunca** se ejecuta en local: lo hace el pipeline tras la aprobación.

---

## 5. Cómo se despliega (CI/CD)

| Cuándo | Workflow | Qué hace |
| --- | --- | --- |
| Cada pull request | `ci.yml` | `terraform fmt`, `validate` y `plan` · tests de la ETL contra un PostgreSQL de servicio · `docker build` sin publicar · gitleaks sobre todo el historial |
| Merge en `main` | `deploy.yml` | Tests → **aprobación** de un miembro en el entorno `production` → `terraform apply` → imagen a ACR con la etiqueta = hash del commit → despliegue en la VM (`az vm run-command`) |
| A mano | `etl-month.yml` | Carga un mes en la VM (*Actions → Cargar mes → Run workflow*), también con aprobación |

El pipeline entra en Azure con **OIDC**: dos identidades gestionadas, `plan` (solo lectura, pull requests) y
`deploy` (solo desde el entorno `production`). No hay ningún secreto de cliente guardado en GitHub; los IDs
son variables del repositorio.

El despliegue en la VM (`scripts/vm-deploy.sh`) descarga la imagen con la identidad de la VM (`AcrPull`),
crea o actualiza el esquema y el usuario `etl_user` y deja instalado el lanzador `bixi-etl`. La contraseña de
administrador solo la usa ese paso: viaja como parámetro protegido de `run-command` y se enmascara en los logs.

---

## 6. Ejecutar la ETL en la nube

**Opción A, desde GitHub:** *Actions → Cargar mes → Run workflow*, escribe el mes (`2025-01`) y, si quieres
recargar sin volver a descargar, marca *from_blob*. Un miembro del grupo aprueba y se ejecuta en la VM.

**Opción B, por SSH en la VM:**

```bash
ssh azureuser@$(cd terraform && terraform output -raw vm_public_ip)
bixi-etl --month 2025-01               # descarga, guarda el original en Blob y carga
bixi-etl --month 2025-01 --from-blob   # recarga leyendo solo de Blob
bixi-etl eda --output-dir /cache/reports
bixi-etl predict --output-dir /cache/reports
```

`bixi-etl` lee la contraseña de `etl_user` de Key Vault con la identidad de la VM y la pasa al contenedor como
variable de entorno: no se guarda en disco ni en la imagen. Si la carga falla, el contenedor sale con código ≠ 0
y la ejecución queda como fallida en `bixi_load_runs`.

## 7. Consultar PostgreSQL desde el portátil

Tu IP tiene que estar en `allowed_ips`.

```bash
cd terraform
export PGHOST=$(terraform output -raw postgres_fqdn)
export PGDATABASE=$(terraform output -raw postgres_database)
export PGUSER=etl_user PGSSLMODE=require
export PGPASSWORD=$(az keyvault secret show --vault-name "$(terraform output -raw key_vault_name)" \
  --name pg-etl-password --query value -o tsv)
psql -c "SELECT source_month, status, rows_loaded FROM bixi_load_runs ORDER BY started_at DESC LIMIT 10;"
```

Comprobar los originales en Blob:

```bash
az storage blob list --auth-mode login --account-name "$(terraform output -raw storage_account_name)" \
  --container-name raw --query "[].name" -o tsv
```

## 8. Análisis en local

Con las variables `PG*` del apartado anterior exportadas:

```bash
uv run eda --output-dir reports
uv run predict --output-dir reports
```

Generan en `reports/` las tablas y gráficas de la memoria (meses, días de la semana, duraciones, estaciones,
flujos entre distritos, descartes por motivo, `cleaning_decisions.md` y la predicción).

---

## 9. Ahorrar crédito

```bash
az vm deallocate -g rg-bixi -n vm-bixi-etl
az postgres flexible-server stop -g rg-bixi -n "$(cd terraform && terraform output -raw postgres_fqdn | cut -d. -f1)"
```

El siguiente despliegue o carga los vuelve a arrancar. PostgreSQL se enciende solo a los 7 días. David y Enrique tienen el rol `Operador bixi`, que solo permite encender y apagar la VM y PostgreSQL (Gonzalo es Owner). La carga con *Cargar mes* y el despliegue también los arrancan si están parados. Ojo: el `terraform plan` de cada pull request necesita PostgreSQL encendido, porque su identidad solo lee y no puede arrancarlo. Si está apagado, enciéndelo antes de abrir o actualizar un PR.

## 10. Reglas del repositorio

- `main` está protegida: todo entra por rama y pull request, con la aprobación de otro miembro.
- Ningún secreto en el repositorio, la imagen o `cloud-init`: contraseñas generadas por Terraform y guardadas en
  Key Vault; identidades gestionadas y OIDC para todo lo demás. gitleaks revisa el historial en cada PR.
- La infraestructura solo la despliega el pipeline. La única excepción es `terraform/bootstrap/`
  (ver su README), que crea la cuenta del estado y las identidades del pipeline.

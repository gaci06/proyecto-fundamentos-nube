#!/usr/bin/env bash
# Ejecuta un script en la VM con `az vm run-command` (versión gestionada) y falla si
# el script falla. Se usa desde GitHub Actions, ya con `az login` por OIDC.
#
# Uso: run-on-vm.sh <grupo> <vm> <nombre> <script> [--parameters K=V ...] [--protected-parameters K=V ...]
# Los parámetros llegan al script como variables de entorno. Los protegidos no se
# muestran en los logs ni se pueden leer después desde Azure.
set -euo pipefail

rg="$1" vm="$2" name="$3" script="$4"
shift 4

# Encender la VM si está apagada (se apaga para ahorrar crédito).
state="$(az vm get-instance-view -g "$rg" -n "$vm" \
  --query "instanceView.statuses[?starts_with(code,'PowerState/')].code | [0]" -o tsv)"
if [[ "$state" != "PowerState/running" ]]; then
  echo "La VM está en $state: arrancándola"
  az vm start -g "$rg" -n "$vm" --output none
fi

az vm run-command create -g "$rg" --vm-name "$vm" --name "$name" \
  --script "$(cat "$script")" \
  --async-execution false \
  --timeout-in-seconds 5400 \
  "$@" \
  --output none || echo "run-command create devolvió error; se revisa la salida abajo"

view="$(az vm run-command show -g "$rg" --vm-name "$vm" --name "$name" \
  --instance-view --query instanceView -o json)"

echo "----- salida en la VM -----"
jq -r '.output // ""' <<<"$view"
echo "----- errores en la VM -----"
jq -r '.error // ""' <<<"$view"

exit_code="$(jq -r '.exitCode // 1' <<<"$view")"

# Se borra el recurso para no dejar el script ni sus parámetros guardados en Azure.
az vm run-command delete -g "$rg" --vm-name "$vm" --name "$name" --yes --output none || true

if [[ "$exit_code" != "0" ]]; then
  echo "::error::El script $name terminó en la VM con código $exit_code"
  exit 1
fi

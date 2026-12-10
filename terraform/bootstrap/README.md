# Bootstrap

Lo único que no despliega el pipeline. Lo aplica **una sola vez**, en local, el propietario de la
suscripción (rol Owner), porque crea justo lo que el pipeline necesita para poder funcionar:

| Recurso | Para qué |
| --- | --- |
| `rg-bixi-tfstate` + cuenta `stbixitfstate*` + contenedor `tfstate` | Estado remoto de Terraform. Privada: sin acceso anónimo, sin claves compartidas ni SAS (solo Entra ID), TLS 1.2, versionado y *soft delete* de 30 días |
| `rg-bixi` | Grupo del proyecto, vacío. El pipeline solo tiene permisos aquí. Los demás miembros del grupo tienen `Reader` para ver los recursos en el portal y el rol propio `Operador bixi` para encender y apagar la VM y PostgreSQL |
| Acceso del grupo al estado | `Storage Blob Data Contributor` sobre el contenedor `tfstate` para los tres miembros (`terraform plan` en local) |
| `id-bixi-github-plan` | Identidad de los pull requests (OIDC). `Reader`, `Key Vault Secrets User` y `Storage Blob Data Reader` sobre `rg-bixi`; escribe solo en el contenedor del estado (bloqueo) |
| `id-bixi-github-deploy` | Identidad del job con aprobación en el entorno `production` (OIDC). `Contributor`, `Key Vault Secrets Officer` y `AcrPush` sobre `rg-bixi`, más `Role Based Access Control Administrator` con una condición que solo le deja asignar `AcrPull`, `AcrPush`, `Storage Blob Data Contributor`, `Key Vault Secrets User` y `Key Vault Secrets Officer` |
| Presupuesto `budget-bixi-mensual` | Avisos por correo al 50 % y 80 % del gasto real y al 100 % del previsto |
| Registro de proveedores | `Microsoft.ContainerRegistry`, `Microsoft.DBforPostgreSQL`, `Microsoft.KeyVault`, `Microsoft.Consumption` (acción de suscripción que el pipeline no puede hacer) |

Las identidades viven en el grupo del estado y no en el del proyecto: el pipeline no puede borrarlas
ni ampliar sus propios permisos. Contrapartida: `terraform destroy` del proyecto deja `rg-bixi`
vacío pero no lo borra.

Las credenciales federadas usan el formato inmutable del claim `sub`
(`repo:gaci06@151931655/proyecto-fundamentos-nube@1480733375:...`): pull requests, push a `main`
(identidad `plan`) y el entorno `production` (identidad `deploy`).

## Aplicarlo

Requisitos: Terraform ≥ 1.11 y Azure CLI, con sesión iniciada como Owner de la suscripción.

Su estado está en la misma cuenta que crea, con la clave `bootstrap.tfstate` (versionado y *soft delete*).
No contiene secretos: no se genera ninguna contraseña ni clave.

**Para cambiar algo del bootstrap** (lo normal a partir de ahora):

```bash
az login
cd terraform/bootstrap
cp terraform.tfvars.example terraform.tfvars   # rellenar suscripción, correos y object ID
terraform init
terraform plan
terraform apply
```

**Desde cero, si la cuenta del estado no existiera** (huevo y gallina: el estado no se puede guardar en
una cuenta que todavía no existe):

1. Comentar el bloque `backend "azurerm"` de `versions.tf`.
2. `terraform init` y `terraform apply`: el estado queda en local.
3. Si cambia el nombre de la cuenta (lleva sufijo aleatorio), actualizarlo en el bloque `backend` de
   `versions.tf` y en el de `terraform/versions.tf`.
4. Descomentar el bloque y `terraform init -migrate-state`: el estado se copia a la cuenta.
5. Borrar el `terraform.tfstate` local.

## Después de aplicarlo

Cargar las salidas como variables del repositorio (no son secretos):

```bash
gh variable set AZURE_TENANT_ID        --body "$(terraform output -raw tenant_id)"
gh variable set AZURE_SUBSCRIPTION_ID  --body "$(terraform output -raw subscription_id)"
gh variable set AZURE_CLIENT_ID_PLAN   --body "$(terraform output -raw plan_client_id)"
gh variable set TFSTATE_RESOURCE_GROUP --body "$(terraform output -raw tfstate_resource_group)"
gh variable set TFSTATE_STORAGE_ACCOUNT --body "$(terraform output -raw tfstate_storage_account)"
gh variable set AZURE_CLIENT_ID_DEPLOY --env production --body "$(terraform output -raw deploy_client_id)"
```

El entorno `production` (con los revisores que aprueban) tiene que existir antes del último comando.

## Encender y apagar la VM y PostgreSQL

Cualquier miembro del grupo (rol `Operador bixi`). El deploy los enciende solo, pero no los apaga:

```bash
az vm start      -g rg-bixi -n vm-bixi-etl
az vm deallocate -g rg-bixi -n vm-bixi-etl                 # deallocate, no stop: así no se cobra el cómputo
az postgres flexible-server start -g rg-bixi -n psql-bixi-<sufijo>
az postgres flexible-server stop  -g rg-bixi -n psql-bixi-<sufijo>
```

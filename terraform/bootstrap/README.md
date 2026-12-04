# Bootstrap

Lo único que no despliega el pipeline. Lo aplica **una sola vez**, en local, el propietario de la
suscripción (rol Owner), porque crea justo lo que el pipeline necesita para poder funcionar:

| Recurso | Para qué |
| --- | --- |
| `rg-bixi-tfstate` + cuenta `stbixitfstate*` + contenedor `tfstate` | Estado remoto de Terraform. Privada: sin acceso anónimo, sin claves compartidas ni SAS (solo Entra ID), TLS 1.2, versionado y *soft delete* de 30 días |
| `rg-bixi` | Grupo del proyecto, vacío. El pipeline solo tiene permisos aquí |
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

```bash
az login
cd terraform/bootstrap
cp terraform.tfvars.example terraform.tfvars   # rellenar suscripción y correo
terraform init
terraform apply
```

El estado de esta carpeta es **local** (`terraform.tfstate`, ignorado por git): no hay dónde guardarlo
en remoto hasta que exista la cuenta que crea. No contiene secretos (no se genera ninguna contraseña
ni clave), y si se perdiera bastaría con importar los recursos.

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

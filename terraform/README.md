# Infraestructura (Terraform)

HEAD
- [`bootstrap/`](bootstrap/README.md): estado remoto, grupo de recursos, identidades OIDC del pipeline y
  alerta de presupuesto. Se aplica una sola vez en local; es la única excepción a la regla de abajo.
- Módulos `network`, `storage`, `registry`, `keyvault`, `database` y `compute` (pendiente).

Nadie ejecuta `terraform apply` en local sobre el proyecto: solo el pipeline de GitHub Actions.

- `bootstrap/`: estado remoto, grupo `rg-bixi`, identidades OIDC del pipeline y alerta de presupuesto.
  Se aplica una sola vez en local; es la única excepción a la regla de abajo.
- Esta carpeta: la infraestructura del proyecto, que **solo despliega el pipeline**.

| Módulo | Qué crea |
| --- | --- |
| `network` | VNet `10.20.0.0/16`, subred de la VM con *service endpoints* a Blob y Key Vault, NSG que solo abre el 22 a las IP del grupo |
| `storage` | Cuenta de datos con contenedores `raw` e `intermediate`, sin claves ni acceso anónimo, firewall (subred de la VM + IP del grupo), versionado y *soft delete* |
| `registry` | ACR Basic sin usuario administrador |
| `keyvault` | Key Vault con RBAC y los secretos `pg-admin-password` y `pg-etl-password` |
| `database` | PostgreSQL Flexible con SSL obligatorio, TLS 1.2, backups de 7 días y firewall (VM + IP del grupo) |
| `compute` | VM Ubuntu 24.04 con identidad gestionada, IP pública estática, SSH solo con clave; `cloud-init` instala Docker y Azure CLI |

`roles.tf` da a la VM `AcrPull` (ACR), `Storage Blob Data Contributor` (cuenta de datos) y
`Key Vault Secrets User` solo sobre el secreto de la ETL. Los miembros del grupo leen los secretos y Blob.

## Contraseñas

Terraform las genera como valores **efímeros** y las escribe con atributos *write-only* en PostgreSQL y
Key Vault: no quedan ni en el estado ni en el plan. Para rotarlas, subir `password_version` en un PR.

## Valores del entorno

`prod.tfvars` está en el repo a propósito y no contiene secretos: ID de suscripción, IP públicas del grupo,
object ID de Entra ID y claves SSH **públicas**. Para añadir tu IP o tu clave, abre un PR que lo modifique.

Las claves SSH solo se aplican al crear la VM: Terraform ignora sus cambios (`ignore_changes`) porque
cambiarlas obligaría a recrear la VM con otra identidad y otro disco. Para que una clave nueva entre en la
VM que ya existe, además del PR, con la VM encendida:

```bash
az vm user update -g rg-bixi -n vm-bixi-etl -u azureuser --ssh-key-value "ssh-ed25519 AAAA..."
```

## Comprobar un cambio en local (solo lectura)

```bash
az login
cd terraform
terraform init
terraform plan -lock=false -var-file=prod.tfvars
```

Nunca `terraform apply` en local: lo hace el pipeline tras la aprobación en el entorno `production`.
origin/main

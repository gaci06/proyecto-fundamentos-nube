# Infraestructura (Terraform)

- [`bootstrap/`](bootstrap/README.md): estado remoto, grupo de recursos, identidades OIDC del pipeline y
  alerta de presupuesto. Se aplica una sola vez en local; es la única excepción a la regla de abajo.
- Módulos `network`, `storage`, `registry`, `keyvault`, `database` y `compute` (pendiente).

Nadie ejecuta `terraform apply` en local sobre el proyecto: solo el pipeline de GitHub Actions.

# Infraestructura (Terraform)

Aquí irán `bootstrap/` (cuenta de almacenamiento del estado, se crea una sola vez) y los módulos
`network`, `storage`, `registry`, `keyvault`, `database` y `compute`.

Nadie ejecuta `terraform apply` en local: solo el pipeline de GitHub Actions.

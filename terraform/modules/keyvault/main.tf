# Key Vault con RBAC (sin políticas de acceso). Guarda las dos contraseñas de
# PostgreSQL, generadas por Terraform:
#   - pg-admin-password: la usa solo el paso que crea el usuario de la ETL.
#   - pg-etl-password:   la lee la VM con su identidad al arrancar el contenedor.
#
# Las contraseñas llegan como valores efímeros y se escriben con atributos
# write-only (value_wo): nunca se guardan en el estado de Terraform.

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"

  rbac_authorization_enabled = true

  # Sin protección de purga para que `terraform destroy` + `apply` funcione: el nombre
  # lleva un sufijo aleatorio, así que un almacén en borrado temporal no bloquea el siguiente.
  purge_protection_enabled   = false
  soft_delete_retention_days = 7

  # Acceso público por red porque el pipeline (runners de GitHub sin IP fija) escribe
  # los secretos; lo protege RBAC: solo identidades con rol sobre el almacén o el secreto.
  public_network_access_enabled = true
  network_acls {
    default_action = "Allow"
    bypass         = "None"
  }

  tags = var.tags
}

resource "azurerm_key_vault_secret" "this" {
  for_each = var.secret_names

  name         = each.value
  key_vault_id = azurerm_key_vault.this.id
  content_type = "password"

  value_wo         = var.secret_values[each.key]
  value_wo_version = var.secret_version
}

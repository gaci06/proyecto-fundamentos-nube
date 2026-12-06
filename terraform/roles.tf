# Roles sobre recursos concretos, nunca sobre la suscripción. La identidad deploy del
# pipeline solo puede asignar estos roles (condición puesta en el bootstrap).

# --- Identidad de la VM -----------------------------------------------------

resource "azurerm_role_assignment" "vm_acr_pull" {
  scope                = module.registry.id
  role_definition_name = "AcrPull"
  principal_id         = module.compute.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "vm_blob" {
  scope                = module.storage.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.compute.principal_id
  principal_type       = "ServicePrincipal"
}

# Solo el secreto del usuario de la ETL, no el del administrador.
resource "azurerm_role_assignment" "vm_kv_etl_secret" {
  scope                = module.keyvault.secret_ids["etl"]
  role_definition_name = "Key Vault Secrets User"
  principal_id         = module.compute.principal_id
  principal_type       = "ServicePrincipal"
}

# --- Miembros del grupo -----------------------------------------------------
# Leer las contraseñas para conectarse a PostgreSQL desde el portátil y ver/enseñar
# el contenido de Blob (`az storage blob list --auth-mode login`).

resource "azurerm_role_assignment" "group_kv" {
  for_each = toset(var.group_member_object_ids)

  scope                = module.keyvault.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = each.value
  principal_type       = "User"
}

resource "azurerm_role_assignment" "group_blob" {
  for_each = toset(var.group_member_object_ids)

  scope                = module.storage.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = each.value
  principal_type       = "User"
}

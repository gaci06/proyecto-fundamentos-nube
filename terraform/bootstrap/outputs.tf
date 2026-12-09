# Valores que van como variables (no secretos) del repositorio de GitHub y en el
# bloque backend del Terraform del proyecto. Ninguno es un secreto: con OIDC no hay
# contraseña de cliente que guardar.

output "tenant_id" {
  value = data.azurerm_client_config.current.tenant_id
}

output "subscription_id" {
  value = var.subscription_id
}

output "project_resource_group" {
  value = azurerm_resource_group.project.name
}

output "tfstate_resource_group" {
  value = azurerm_resource_group.tfstate.name
}

output "tfstate_storage_account" {
  value = azurerm_storage_account.tfstate.name
}

output "tfstate_container" {
  value = azurerm_storage_container.tfstate.name
}

output "plan_client_id" {
  description = "AZURE_CLIENT_ID_PLAN en GitHub."
  value       = azurerm_user_assigned_identity.plan.client_id
}

output "deploy_client_id" {
  description = "AZURE_CLIENT_ID_DEPLOY en GitHub (variable del entorno production)."
  value       = azurerm_user_assigned_identity.deploy.client_id
}

output "deploy_principal_id" {
  description = "Object ID de la identidad deploy (para dar acceso de lectura a Key Vault, etc.)."
  value       = azurerm_user_assigned_identity.deploy.principal_id
}

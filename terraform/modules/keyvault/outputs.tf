output "id" {
  value = azurerm_key_vault.this.id
}

output "name" {
  value = azurerm_key_vault.this.name
}

output "uri" {
  value = azurerm_key_vault.this.vault_uri
}

output "secret_ids" {
  description = "Clave lógica => ID del secreto sin versión (ámbito para asignar roles a nivel de secreto)."
  value       = { for k, s in azurerm_key_vault_secret.this : k => s.resource_versionless_id }
}

output "secret_names" {
  value = { for k, s in azurerm_key_vault_secret.this : k => s.name }
}

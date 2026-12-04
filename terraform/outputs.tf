# Ningún output es secreto: las contraseñas solo están en Key Vault.

output "vm_name" {
  value = module.compute.name
}

output "vm_public_ip" {
  value = module.compute.public_ip
}

output "vm_ssh" {
  value = "ssh ${module.compute.admin_username}@${module.compute.public_ip}"
}

output "acr_login_server" {
  value = module.registry.login_server
}

output "acr_name" {
  value = module.registry.name
}

output "storage_account_name" {
  value = module.storage.name
}

output "key_vault_name" {
  value = module.keyvault.name
}

output "key_vault_secret_names" {
  value = module.keyvault.secret_names
}

output "postgres_fqdn" {
  value = module.database.fqdn
}

output "postgres_admin_login" {
  value = module.database.admin_login
}

output "postgres_database" {
  value = module.database.database_name
}

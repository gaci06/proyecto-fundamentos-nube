output "id" {
  value = azurerm_linux_virtual_machine.this.id
}

output "name" {
  value = azurerm_linux_virtual_machine.this.name
}

output "principal_id" {
  description = "Object ID de la identidad gestionada de la VM."
  value       = azurerm_linux_virtual_machine.this.identity[0].principal_id
}

output "public_ip" {
  value = azurerm_public_ip.vm.ip_address
}

output "admin_username" {
  value = azurerm_linux_virtual_machine.this.admin_username
}

# PostgreSQL Flexible con acceso público restringido por firewall: solo la IP pública
# de la VM y las del grupo. Sin la regla 0.0.0.0 ("permitir servicios de Azure").
# SSL obligatorio y retención de copias configurada.

resource "azurerm_postgresql_flexible_server" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location

  version    = var.postgres_version
  sku_name   = var.sku_name
  storage_mb = var.storage_mb

  # Crece solo si se llena (sin parada): mejor que fallar en mitad de una carga.
  auto_grow_enabled = true

  backup_retention_days        = var.backup_retention_days
  geo_redundant_backup_enabled = false

  public_network_access_enabled = true

  authentication {
    password_auth_enabled         = true
    active_directory_auth_enabled = false
  }

  administrator_login               = var.admin_login
  administrator_password_wo         = var.admin_password
  administrator_password_wo_version = var.admin_password_version

  tags = var.tags

  lifecycle {
    # Azure elige la zona al crear el servidor; no queremos que Terraform intente moverlo.
    ignore_changes = [zone]
  }
}

resource "azurerm_postgresql_flexible_server_database" "this" {
  name      = var.database_name
  server_id = azurerm_postgresql_flexible_server.this.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# SSL obligatorio (ya es el valor por defecto; se fija para que se vea en el código y
# para que nadie lo desactive desde el portal sin que lo detecte el siguiente plan).
resource "azurerm_postgresql_flexible_server_configuration" "require_ssl" {
  name      = "require_secure_transport"
  server_id = azurerm_postgresql_flexible_server.this.id
  value     = "on"
}

resource "azurerm_postgresql_flexible_server_configuration" "min_tls" {
  name      = "ssl_min_protocol_version"
  server_id = azurerm_postgresql_flexible_server.this.id
  value     = "TLSv1.2"
}

resource "azurerm_postgresql_flexible_server_firewall_rule" "this" {
  for_each = var.firewall_ips

  name             = each.key
  server_id        = azurerm_postgresql_flexible_server.this.id
  start_ip_address = trimsuffix(each.value, "/32")
  end_ip_address   = trimsuffix(each.value, "/32")
}

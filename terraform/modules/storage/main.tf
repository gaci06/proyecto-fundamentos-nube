# Cuenta de datos de la ETL: contenedor `raw` (ZIP originales de BIXI, nunca se
# modifican) e `intermediate` (CSV partidos por mes). Rutas por año/mes las pone la ETL.

resource "azurerm_storage_account" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location

  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = var.replication_type
  access_tier              = "Hot" # la ETL lee los intermedios en cada carga

  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false # ningún contenedor puede ser anónimo
  shared_access_key_enabled       = false # sin claves ni SAS: solo identidades + RBAC
  default_to_oauth_authentication = true

  # Solo la subred de la VM (service endpoint) y las IP del grupo. Sin excepción para
  # "servicios de Azure de confianza". El pipeline no toca los datos: crea los
  # contenedores por la API de gestión (ARM), que no pasa por este firewall.
  network_rules {
    default_action             = "Deny"
    bypass                     = ["None"]
    ip_rules                   = [for ip in var.allowed_ips : trimsuffix(ip, "/32")]
    virtual_network_subnet_ids = var.allowed_subnet_ids
  }

  blob_properties {
    versioning_enabled = true # si alguien sobrescribe un original, la versión anterior sigue ahí

    delete_retention_policy {
      days = var.soft_delete_days
    }

    container_delete_retention_policy {
      days = var.soft_delete_days
    }
  }

  tags = var.tags
}

resource "azurerm_storage_container" "this" {
  for_each = toset(["raw", "intermediate"])

  name                  = each.key
  storage_account_id    = azurerm_storage_account.this.id
  container_access_type = "private"
}

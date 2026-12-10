data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

locals {
  tags = {
    project    = var.project
    managed_by = "terraform-bootstrap"
  }
}

# ---------------------------------------------------------------------------
# Estado remoto: grupo y cuenta propios, separados del grupo del proyecto para
# que un `terraform destroy` del proyecto nunca pueda borrar su propio estado.
# ---------------------------------------------------------------------------

resource "azurerm_resource_group" "tfstate" {
  name     = "rg-${var.project}-tfstate"
  location = var.location
  tags     = local.tags
}

resource "random_string" "tfstate_suffix" {
  length  = 5
  upper   = false
  special = false
}

resource "azurerm_storage_account" "tfstate" {
  name                = "st${var.project}tfstate${random_string.tfstate_suffix.result}"
  resource_group_name = azurerm_resource_group.tfstate.name
  location            = azurerm_resource_group.tfstate.location

  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = "LRS" # el estado es pequeño y se puede reconstruir importando; ZRS no compensa aquí
  access_tier              = "Hot"

  min_tls_version                 = "TLS1_2"
  https_traffic_only_enabled      = true
  allow_nested_items_to_be_public = false # ningún contenedor puede hacerse anónimo
  shared_access_key_enabled       = false # sin claves ni SAS: solo Entra ID + RBAC
  default_to_oauth_authentication = true

  # Acceso público de red habilitado porque los runners de GitHub no tienen IP fija;
  # la protección es la autenticación (sin claves, sin anónimo) y RBAC sobre el contenedor.
  public_network_access_enabled = true

  blob_properties {
    versioning_enabled = true # cada escritura del estado deja versión anterior recuperable

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  tags = local.tags
}

resource "azurerm_storage_container" "tfstate" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.tfstate.id
  container_access_type = "private"
}

# Quien aplica el bootstrap y los demás miembros del grupo pueden leer/escribir el estado
# (lo necesitan para `terraform plan` en local y para recuperarlo si algo va mal).
resource "azurerm_role_assignment" "tfstate_group" {
  for_each = toset(concat([data.azurerm_client_config.current.object_id], var.group_member_object_ids))

  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = each.value
}

# ---------------------------------------------------------------------------
# Grupo de recursos del proyecto. Lo crea el bootstrap para poder dar a las
# identidades del pipeline permisos solo sobre él, y no sobre la suscripción.
# ---------------------------------------------------------------------------

resource "azurerm_resource_group" "project" {
  name     = "rg-${var.project}"
  location = var.location
  tags     = local.tags
}

# Los demás miembros ven los recursos del proyecto en el portal (solo lectura).
# Se asigna aquí porque la identidad deploy del pipeline no puede asignar Reader.
resource "azurerm_role_assignment" "project_reader_group" {
  for_each = toset(var.group_member_object_ids)

  scope                = azurerm_resource_group.project.id
  role_definition_name = "Reader"
  principal_id         = each.value
  principal_type       = "User"
}

# Los demás miembros pueden encender y apagar la VM y PostgreSQL para no gastar crédito
# cuando nadie los usa. Rol propio porque "Virtual Machine Contributor" incluye runCommand
# (ejecutar como root en la VM y usar su identidad) y no hay un rol integrado para
# arrancar y parar PostgreSQL. No permite modificar, crear ni borrar nada.
# Se define aquí porque la identidad deploy no puede crear definiciones de rol.
resource "azurerm_role_definition" "operator" {
  name        = "Operador ${var.project}"
  scope       = azurerm_resource_group.project.id
  description = "Encender y apagar la VM y el servidor PostgreSQL de rg-${var.project}."

  permissions {
    actions = [
      "Microsoft.Compute/virtualMachines/read",
      "Microsoft.Compute/virtualMachines/start/action",
      "Microsoft.Compute/virtualMachines/deallocate/action",
      "Microsoft.DBforPostgreSQL/flexibleServers/read",
      "Microsoft.DBforPostgreSQL/flexibleServers/start/action",
      "Microsoft.DBforPostgreSQL/flexibleServers/stop/action",
    ]
    not_actions = []
  }

  assignable_scopes = [azurerm_resource_group.project.id]
}

resource "azurerm_role_assignment" "project_operator_group" {
  for_each = toset(var.group_member_object_ids)

  scope              = azurerm_resource_group.project.id
  role_definition_id = azurerm_role_definition.operator.role_definition_resource_id
  principal_id       = each.value
  principal_type     = "User"
}

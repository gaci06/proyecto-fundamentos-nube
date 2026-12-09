# Bootstrap: se aplica en local, por el propietario de la suscripción.
#
# La primera vez no hay dónde guardar el estado en remoto (la cuenta la crea este
# módulo), así que se aplica sin el bloque backend y el estado queda en local. Después
# se migra a la cuenta creada (`terraform init -migrate-state`), con su propia clave,
# para que esté versionado y no dependa del portátil de nadie.

terraform {
  required_version = ">= 1.11"

  backend "azurerm" {
    resource_group_name  = "rg-bixi-tfstate"
    storage_account_name = "stbixitfstatej6soz"
    container_name       = "tfstate"
    key                  = "bootstrap.tfstate"
    use_azuread_auth     = true
  }

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "azurerm" {
  features {}

  subscription_id = var.subscription_id

  # La cuenta del estado no admite claves compartidas: todo el acceso a datos va con Entra ID.
  storage_use_azuread = true

  # El pipeline solo tiene permisos sobre el grupo del proyecto y no puede registrar
  # proveedores de recursos (es una acción de suscripción). Los registra aquí el
  # propietario, una vez, para todo lo que va a crear el Terraform del proyecto.
  resource_provider_registrations = "core"
  resource_providers_to_register = [
    "Microsoft.ContainerRegistry",
    "Microsoft.DBforPostgreSQL",
    "Microsoft.KeyVault",
    "Microsoft.Consumption",
  ]
}

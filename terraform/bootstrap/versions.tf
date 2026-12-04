# Bootstrap: se aplica UNA sola vez, en local, por el propietario de la suscripción.
# Su propio estado es local (terraform.tfstate en esta carpeta, ignorado por git):
# no hay dónde guardarlo en remoto hasta que exista la cuenta que crea este módulo.

terraform {
  required_version = ">= 1.11"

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

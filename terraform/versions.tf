terraform {
  required_version = ">= 1.11" # atributos write-only (contraseñas fuera del estado)

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }

  # Estado remoto en la cuenta que crea terraform/bootstrap. Acceso con Entra ID
  # (OIDC en el pipeline, `az login` en local): la cuenta no admite claves.
  backend "azurerm" {
    resource_group_name  = "rg-bixi-tfstate"
    storage_account_name = "stbixitfstatej6soz"
    container_name       = "tfstate"
    key                  = "bixi.tfstate"
    use_azuread_auth     = true
  }
}

provider "azurerm" {
  # En el pipeline: ARM_SUBSCRIPTION_ID, ARM_TENANT_ID, ARM_CLIENT_ID y ARM_USE_OIDC=true.
  # En local: la sesión de `az login`.
  subscription_id = var.subscription_id

  storage_use_azuread = true

  # El pipeline no tiene permisos de suscripción: los proveedores los registró el bootstrap.
  resource_provider_registrations = "none"

  features {
    key_vault {
      # Purgar exige permisos de suscripción; el nombre lleva sufijo aleatorio y no hace falta.
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = false
    }

    storage {
      # Terraform no toca el plano de datos de Blob (el firewall de la cuenta no deja
      # pasar a los runners de GitHub): los contenedores se gestionan por ARM.
      data_plane_available = false
    }

    resource_group {
      prevent_deletion_if_contains_resources = true
    }
  }
}

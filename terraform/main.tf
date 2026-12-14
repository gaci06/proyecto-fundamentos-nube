# Infraestructura del proyecto. El grupo de recursos y las identidades del pipeline
# los crea terraform/bootstrap; aquí solo se usan.

data "azurerm_resource_group" "project" {
  name = var.resource_group_name
}

locals {
  location = data.azurerm_resource_group.project.location
  name     = var.project
  suffix   = random_string.suffix.result

  tags = {
    project    = var.project
    managed_by = "terraform"
  }

  secret_names = {
    admin = "pg-admin-password"
    etl   = "pg-etl-password"
  }
}

# Sufijo para los nombres que tienen que ser únicos en todo Azure.
resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

# Contraseñas efímeras: se generan en cada ejecución pero solo se escriben cuando
# cambia `password_version`. No aparecen ni en el estado ni en el plan.
ephemeral "random_password" "pg_admin" {
  length      = 32
  special     = false # evita problemas de escapado en cadenas de conexión
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
}

ephemeral "random_password" "pg_etl" {
  length      = 32
  special     = false
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
}

module "network" {
  source = "./modules/network"

  name                = local.name
  resource_group_name = data.azurerm_resource_group.project.name
  location            = local.location
  allowed_ips         = distinct(values(var.allowed_ips)) # una IP compartida (p. ej. la wifi de la UAX) solo una vez
  tags                = local.tags
}

module "storage" {
  source = "./modules/storage"

  name                = "st${local.name}data${local.suffix}"
  resource_group_name = data.azurerm_resource_group.project.name
  location            = local.location
  allowed_ips         = distinct(values(var.allowed_ips)) # una IP compartida (p. ej. la wifi de la UAX) solo una vez
  allowed_subnet_ids  = [module.network.vm_subnet_id]
  tags                = local.tags
}

module "registry" {
  source = "./modules/registry"

  name                = "acr${local.name}${local.suffix}"
  resource_group_name = data.azurerm_resource_group.project.name
  location            = local.location
  tags                = local.tags
}

module "keyvault" {
  source = "./modules/keyvault"

  name                = "kv-${local.name}-${local.suffix}"
  resource_group_name = data.azurerm_resource_group.project.name
  location            = local.location
  secret_names        = local.secret_names
  secret_values = {
    admin = ephemeral.random_password.pg_admin.result
    etl   = ephemeral.random_password.pg_etl.result
  }
  secret_version = var.password_version
  tags           = local.tags
}

module "compute" {
  source = "./modules/compute"

  name                = "vm-${local.name}-etl"
  resource_group_name = data.azurerm_resource_group.project.name
  location            = local.location
  subnet_id           = module.network.vm_subnet_id
  size                = var.vm_size
  ssh_public_keys     = var.ssh_public_keys
  tags                = local.tags
}

module "database" {
  source = "./modules/database"

  name                   = "psql-${local.name}-${local.suffix}"
  resource_group_name    = data.azurerm_resource_group.project.name
  location               = local.location
  sku_name               = var.postgres_sku
  admin_password         = ephemeral.random_password.pg_admin.result
  admin_password_version = var.password_version

  # Solo la VM y las IP del grupo.
  firewall_ips = merge(
    { for who, ip in var.allowed_ips : "grupo-${who}" => ip },
    { vm-etl = module.compute.public_ip },
  )

  tags = local.tags
}

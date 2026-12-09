# VM Linux que ejecuta la ETL en un contenedor. Identidad gestionada del sistema
# (sin contraseñas): con ella descarga la imagen de ACR, lee/escribe Blob y lee su
# secreto de Key Vault. SSH solo con clave; el NSG de la subred limita el origen.
#
# IP pública estática: el firewall de PostgreSQL necesita una IP fija de la VM.

resource "azurerm_public_ip" "vm" {
  name                = "pip-${var.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_network_interface" "vm" {
  name                = "nic-${var.name}"
  resource_group_name = var.resource_group_name
  location            = var.location

  ip_configuration {
    name                          = "ipconfig"
    subnet_id                     = var.subnet_id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.vm.id
  }

  tags = var.tags
}

resource "azurerm_linux_virtual_machine" "this" {
  name                  = var.name
  resource_group_name   = var.resource_group_name
  location              = var.location
  size                  = var.size
  network_interface_ids = [azurerm_network_interface.vm.id]

  admin_username                  = var.admin_username
  disable_password_authentication = true

  dynamic "admin_ssh_key" {
    for_each = toset(var.ssh_public_keys)
    content {
      username   = var.admin_username
      public_key = admin_ssh_key.value
    }
  }

  identity {
    type = "SystemAssigned"
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
    disk_size_gb         = var.os_disk_size_gb
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  # Solo instala Docker y Azure CLI. Sin secretos: el contenedor obtiene la contraseña
  # de Key Vault en tiempo de ejecución con la identidad de la VM.
  custom_data = base64encode(templatefile("${path.module}/cloud-init.yaml", { admin_username = var.admin_username }))

  tags = var.tags

  # Cambiar admin_ssh_key obliga a Azure a recrear la VM (identidad nueva, disco nuevo
  # y roles reasignados). Las claves de la lista se aplican al crear la VM; para añadir
  # una clave a la VM ya creada se usa `az vm user update` (ver terraform/README.md).
  lifecycle {
    ignore_changes = [admin_ssh_key]
  }
}

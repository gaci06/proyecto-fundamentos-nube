# Container Registry sin usuario administrador: el pipeline publica con su identidad
# (AcrPush) y la VM descarga con la suya (AcrPull). Basic basta para una sola imagen.

resource "azurerm_container_registry" "this" {
  name                = var.name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.sku
  admin_enabled       = false

  # Sin acceso anónimo a las imágenes.
  anonymous_pull_enabled = false

  tags = var.tags
}

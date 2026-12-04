variable "name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "postgres_version" {
  type    = string
  default = "17"
}

variable "sku_name" {
  description = "B_Standard_B1ms (1 vCPU, 2 GB): carga mes a mes y consultas del EDA de un grupo de 3."
  type        = string
  default     = "B_Standard_B1ms"
}

variable "storage_mb" {
  description = "32 GB: ~25 M de viajes (18 meses) ocupan unos 5-8 GB con índices; el resto es margen."
  type        = number
  default     = 32768
}

variable "backup_retention_days" {
  type    = number
  default = 7
}

variable "admin_login" {
  type    = string
  default = "pgadmin"
}

variable "admin_password" {
  type      = string
  sensitive = true
  ephemeral = true
}

variable "admin_password_version" {
  type = number
}

variable "database_name" {
  type    = string
  default = "bixi"
}

variable "firewall_ips" {
  description = "Nombre de la regla => IP pública permitida."
  type        = map(string)

  validation {
    condition     = alltrue([for ip in values(var.firewall_ips) : !startswith(ip, "0.0.0.0")])
    error_message = "No se permite 0.0.0.0 (equivale a permitir todos los servicios de Azure) ni rangos abiertos."
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}

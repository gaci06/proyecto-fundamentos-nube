variable "name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "subnet_id" {
  type = string
}

variable "size" {
  description = "Standard_D2s_v4 (2 vCPU, 8 GB): la serie B está restringida en spaincentral para Azure for Students; 8 GB dan margen para partir el CSV anual (2,8 GB) por bloques."
  type        = string
  default     = "Standard_D2s_v4"
}

variable "os_disk_size_gb" {
  description = "ZIP (~300 MB) + CSV descomprimido (~2,8 GB) + intermedios + imagen Docker."
  type        = number
  default     = 64
}

variable "admin_username" {
  type    = string
  default = "azureuser"
}

variable "ssh_public_keys" {
  description = "Claves públicas SSH del grupo (no son secretas)."
  type        = list(string)

  validation {
    condition     = length(var.ssh_public_keys) > 0
    error_message = "Hace falta al menos una clave pública SSH."
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}

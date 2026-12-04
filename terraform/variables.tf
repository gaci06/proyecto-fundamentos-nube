variable "subscription_id" {
  type = string
}

variable "resource_group_name" {
  description = "Grupo creado por el bootstrap."
  type        = string
  default     = "rg-bixi"
}

variable "project" {
  type    = string
  default = "bixi"
}

variable "allowed_ips" {
  description = "Miembro del grupo => su IP pública. Se añaden por pull request."
  type        = map(string)
}

variable "group_member_object_ids" {
  description = "Object ID en Entra ID de los miembros del grupo."
  type        = list(string)
}

variable "ssh_public_keys" {
  description = "Claves públicas SSH del grupo para entrar en la VM."
  type        = list(string)
}

variable "vm_size" {
  type    = string
  default = "Standard_D2s_v4"
}

variable "postgres_sku" {
  type    = string
  default = "B_Standard_B1ms"
}

variable "password_version" {
  description = "Subirlo en 1 genera y escribe contraseñas nuevas en PostgreSQL y Key Vault."
  type        = number
  default     = 1
}

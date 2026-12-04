variable "name" {
  description = "Nombre global del almacén (3-24 caracteres)."
  type        = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "secret_names" {
  description = "Clave lógica => nombre del secreto en Key Vault."
  type        = map(string)
}

variable "secret_values" {
  description = "Clave lógica => valor. Efímero: no queda en el estado ni en el plan."
  type        = map(string)
  sensitive   = true
  ephemeral   = true
}

variable "secret_version" {
  description = "Subirlo en 1 vuelve a escribir los secretos (rotación)."
  type        = number
}

variable "tags" {
  type    = map(string)
  default = {}
}

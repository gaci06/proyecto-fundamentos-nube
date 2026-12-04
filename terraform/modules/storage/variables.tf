variable "name" {
  description = "Nombre global de la cuenta (3-24 minúsculas y números)."
  type        = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "replication_type" {
  description = "LRS: los originales se pueden volver a descargar de BIXI y la BBDD se reconstruye desde Blob; no compensa pagar ZRS/GRS."
  type        = string
  default     = "LRS"
}

variable "soft_delete_days" {
  type    = number
  default = 14
}

variable "allowed_ips" {
  type = list(string)
}

variable "allowed_subnet_ids" {
  type = list(string)
}

variable "tags" {
  type    = map(string)
  default = {}
}

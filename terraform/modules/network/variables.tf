variable "name" {
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "address_space" {
  description = "Rango de la red virtual. La subred de la VM es el /24 número 1 dentro de él."
  type        = string
  default     = "10.20.0.0/16"
}

variable "allowed_ips" {
  description = "IP públicas del grupo (una por miembro), sin máscara o con /32."
  type        = list(string)

  validation {
    condition     = length(var.allowed_ips) > 0 && alltrue([for ip in var.allowed_ips : !contains(["0.0.0.0", "0.0.0.0/0", "*", "Internet", "Any"], ip)])
    error_message = "allowed_ips no puede estar vacía ni contener 0.0.0.0/0, * o Internet."
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}

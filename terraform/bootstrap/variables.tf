variable "subscription_id" {
  description = "Suscripción Azure for Students donde vive el proyecto."
  type        = string
}

variable "location" {
  description = "Región. La política de la suscripción solo permite spaincentral, italynorth, belgiumcentral, denmarkeast y austriaeast."
  type        = string
  default     = "spaincentral"
}

variable "project" {
  description = "Prefijo corto para los nombres de los recursos."
  type        = string
  default     = "bixi"
}

variable "github" {
  description = <<-EOT
    Repositorio que podrá autenticarse por OIDC. Los ID numéricos son necesarios porque el repo
    usa el formato inmutable del claim sub: repo:<owner>@<owner_id>/<repo>@<repo_id>:<contexto>.
  EOT
  type = object({
    owner       = string
    owner_id    = number
    repo        = string
    repo_id     = number
    environment = string
  })
  default = {
    owner       = "gaci06"
    owner_id    = 151931655
    repo        = "proyecto-fundamentos-nube"
    repo_id     = 1480733375
    environment = "production"
  }
}

variable "group_member_object_ids" {
  description = "Object ID en Entra ID de los demás miembros del grupo que pueden leer/escribir el estado. Quien aplica el bootstrap se añade solo."
  type        = list(string)
  default     = []
}

variable "budget_amount" {
  description = "Importe mensual de la alerta de presupuesto, en la moneda de la suscripción."
  type        = number
  default     = 50
}

variable "budget_start_date" {
  description = "Primer día del mes desde el que cuenta el presupuesto (formato RFC 3339, día 1)."
  type        = string
  default     = "2026-12-01T00:00:00Z"
}

variable "budget_contact_emails" {
  description = "Correos que reciben los avisos de presupuesto. Se pasan en terraform.tfvars (ignorado por git)."
  type        = list(string)

  validation {
    condition     = length(var.budget_contact_emails) > 0
    error_message = "Hace falta al menos un correo para los avisos de presupuesto."
  }
}

# ---------------------------------------------------------------------------
# Identidades del pipeline (GitHub Actions → Azure por OIDC, sin secretos).
#
# Viven en el grupo del estado, no en el del proyecto: así el pipeline no puede
# borrarlas ni cambiar sus propios permisos.
#
#  - plan:   pull requests (y push a main). Solo lectura del proyecto + estado.
#  - deploy: solo el job que corre en el entorno de GitHub con aprobación.
# ---------------------------------------------------------------------------

locals {
  # Formato inmutable del claim sub (el repo lo tiene activado).
  gh_sub_prefix = "repo:${var.github.owner}@${var.github.owner_id}/${var.github.repo}@${var.github.repo_id}"
  gh_issuer     = "https://token.actions.githubusercontent.com"
  gh_audience   = ["api://AzureADTokenExchange"]

  # Roles que la identidad deploy puede asignar (a la VM) y nada más.
  # IDs de roles integrados de Azure, iguales en todos los tenants.
  assignable_role_ids = [
    "7f951dda-4ed3-4680-a7ca-43fe172d538d", # AcrPull
    "8311e382-0749-4cb8-b61a-304f252e45ec", # AcrPush
    "ba92f5b4-2d11-453d-a403-e96b0029c9fe", # Storage Blob Data Contributor
    "4633458b-17de-408a-b874-0445c86b69e6", # Key Vault Secrets User
    "b86a8fe4-44ce-4948-aee5-eccb2c155cd7", # Key Vault Secrets Officer
  ]
  assignable_role_list = join(", ", local.assignable_role_ids)
}

resource "azurerm_user_assigned_identity" "plan" {
  name                = "id-${var.project}-github-plan"
  resource_group_name = azurerm_resource_group.tfstate.name
  location            = azurerm_resource_group.tfstate.location
  tags                = local.tags
}

resource "azurerm_user_assigned_identity" "deploy" {
  name                = "id-${var.project}-github-deploy"
  resource_group_name = azurerm_resource_group.tfstate.name
  location            = azurerm_resource_group.tfstate.location
  tags                = local.tags
}

# --- Credenciales federadas ------------------------------------------------

resource "azurerm_federated_identity_credential" "plan_pr" {
  name                = "github-pull-request"
  resource_group_name = azurerm_resource_group.tfstate.name
  parent_id           = azurerm_user_assigned_identity.plan.id
  issuer              = local.gh_issuer
  audience            = local.gh_audience
  subject             = "${local.gh_sub_prefix}:pull_request"
}

resource "azurerm_federated_identity_credential" "plan_main" {
  name                = "github-main"
  resource_group_name = azurerm_resource_group.tfstate.name
  parent_id           = azurerm_user_assigned_identity.plan.id
  issuer              = local.gh_issuer
  audience            = local.gh_audience
  subject             = "${local.gh_sub_prefix}:ref:refs/heads/main"
}

resource "azurerm_federated_identity_credential" "deploy_env" {
  name                = "github-env-${var.github.environment}"
  resource_group_name = azurerm_resource_group.tfstate.name
  parent_id           = azurerm_user_assigned_identity.deploy.id
  issuer              = local.gh_issuer
  audience            = local.gh_audience
  subject             = "${local.gh_sub_prefix}:environment:${var.github.environment}"
}

# --- Roles de plan ----------------------------------------------------------
# Terraform plan refresca el estado: necesita leer la configuración de los recursos
# (Reader), los metadatos de los secretos que gestiona (Key Vault Secrets User) y las
# propiedades de datos de la cuenta de Blob (Storage Blob Data Reader). Escribe solo
# en el contenedor del estado, para tomar el bloqueo.

resource "azurerm_role_assignment" "plan_reader" {
  scope                = azurerm_resource_group.project.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.plan.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "plan_kv" {
  scope                = azurerm_resource_group.project.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.plan.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "plan_blob" {
  scope                = azurerm_resource_group.project.id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.plan.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "plan_tfstate" {
  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.plan.principal_id
  principal_type       = "ServicePrincipal"
}

# --- Roles de deploy --------------------------------------------------------

resource "azurerm_role_assignment" "deploy_contributor" {
  scope                = azurerm_resource_group.project.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.deploy.principal_id
  principal_type       = "ServicePrincipal"
}

# Puede crear asignaciones de rol (las de la VM) solo dentro del grupo del proyecto
# y solo de los roles de la lista: no puede darse Owner ni ampliar sus permisos.
resource "azurerm_role_assignment" "deploy_rbac_admin" {
  scope                = azurerm_resource_group.project.id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.deploy.principal_id
  principal_type       = "ServicePrincipal"

  condition_version = "2.0"
  condition         = <<-EOT
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/write'})
     )
     OR
     (
      @Request[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.assignable_role_list}}
     )
    )
    AND
    (
     (
      !(ActionMatches{'Microsoft.Authorization/roleAssignments/delete'})
     )
     OR
     (
      @Resource[Microsoft.Authorization/roleAssignments:RoleDefinitionId] ForAnyOfAnyValues:GuidEquals {${local.assignable_role_list}}
     )
    )
  EOT
}

# Terraform escribe las contraseñas generadas en Key Vault (plano de datos).
resource "azurerm_role_assignment" "deploy_kv" {
  scope                = azurerm_resource_group.project.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = azurerm_user_assigned_identity.deploy.principal_id
  principal_type       = "ServicePrincipal"
}

# El job de deploy publica la imagen en el ACR del proyecto.
resource "azurerm_role_assignment" "deploy_acr" {
  scope                = azurerm_resource_group.project.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.deploy.principal_id
  principal_type       = "ServicePrincipal"
}

resource "azurerm_role_assignment" "deploy_tfstate" {
  scope                = azurerm_storage_container.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.deploy.principal_id
  principal_type       = "ServicePrincipal"
}

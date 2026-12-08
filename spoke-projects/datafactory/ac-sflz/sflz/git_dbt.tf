locals {
  git_org = jsondecode(file("${path.module}/../../../../catalog/org.json"))
  # CURRENT_REGION() is CLOUD_REGION or PUBLIC.CLOUD_REGION.
  # apps-api keeps Azure regions concatenated (WESTEUROPE → westeurope) and hyphenates AWS (EU_CENTRAL_1 → eu-central-1).
  git_region_token       = reverse(split(".", data.snowflake_current_account.this.region))[0]
  git_region_parts       = split("_", local.git_region_token)
  git_oauth_cloud        = lower(local.git_region_parts[0])
  git_region_rest        = join("_", slice(local.git_region_parts, 1, length(local.git_region_parts)))
  git_region_slug        = local.git_oauth_cloud == "azure" ? lower(local.git_region_rest) : lower(replace(local.git_region_rest, "_", "-"))
  git_oauth_redirect_uri = "https://apps-api.c1.${local.git_region_slug}.${local.git_oauth_cloud}.app.snowflake.com/oauth/complete-secret"
  # Private-link Snowsight sends its own host, from `snowsight-privatelink-url` in SYSTEM$GET_PRIVATELINK_CONFIG.
  git_oauth_privatelink_hosts = distinct(compact([
    for key in ["snowsight-privatelink-url", "regionless-snowsight-privatelink-url"] :
    trimsuffix(replace(replace(trim(try(var.account.privatelink[key], ""), "\""), "https://", ""), "http://", ""), ".")
  ]))
  git_oauth_redirect_uris = concat(
    [local.git_oauth_redirect_uri],
    [for host in local.git_oauth_privatelink_hosts : "https://${host}/oauth/complete-secret"],
  )
  # Entra permission names on the Azure DevOps app. Bare names on the v2 token endpoint resolve to Microsoft Graph.
  git_oauth_permission_scopes = ["vso.code_write", "vso.packaging_write"]
  git_azdo_resource_uri       = "https://app.vssps.visualstudio.com"
  git_oauth_token_scopes      = [for scope in local.git_oauth_permission_scopes : "${local.git_azdo_resource_uri}/${scope}"]
  git_dbt_origins = [
    for dataset_key in sort(keys(local.account_datasets)) :
    "https://dev.azure.com/${local.git_org.suppliers.msft.devops.org_name}/${local.project.devops.project.name}/_git/${dataset_key}.dbt"
  ]
}
data "snowflake_current_account" "this" {
  provider = snowflake.accountadmin
}
# Azure DevOps first-party app `499b84ac-1321-427f-aa17-267ca6975798`; delegated scopes `vso.code_write` and `vso.packaging_write` live on it
data "azuread_service_principal" "azuredevops" {
  client_id = "499b84ac-1321-427f-aa17-267ca6975798"
}
# Register the `Snowflake <account identifier> Git Azure DevOps` app and its Snowsight redirect URI
resource "azuread_application" "git_azdo" {
  display_name     = "Snowflake ${lower(var.account.identifier)} Git Azure DevOps"
  description      = "OAuth client for Snowsight Git workspaces on this Snowflake account."
  owners           = toset(local.config.projects.azhubs.owner_object_ids)
  sign_in_audience = "AzureADMyOrg"
  web {
    redirect_uris = local.git_oauth_redirect_uris
  }
  required_resource_access {
    resource_app_id = data.azuread_service_principal.azuredevops.client_id
    dynamic "resource_access" {
      for_each = toset(local.git_oauth_permission_scopes)
      content {
        id   = one([for scope in data.azuread_service_principal.azuredevops.oauth2_permission_scopes : scope.id if scope.value == resource_access.value])
        type = "Scope"
      }
    }
  }
  lifecycle {
    precondition {
      condition     = contains(["azure", "aws"], local.git_oauth_cloud)
      error_message = "Snowflake Git OAuth redirect host only supports azure and aws. CURRENT_REGION() is ${data.snowflake_current_account.this.region}."
    }
  }
}
resource "azuread_service_principal" "git_azdo" {
  client_id = azuread_application.git_azdo.client_id
  owners    = toset(local.config.projects.azhubs.owner_object_ids)
}
# Grant admin consent for `vso.code_write` and `vso.packaging_write` so Snowsight users can authorize Azure DevOps
resource "azuread_service_principal_delegated_permission_grant" "git_azdo" {
  service_principal_object_id          = azuread_service_principal.git_azdo.object_id
  resource_service_principal_object_id = data.azuread_service_principal.azuredevops.object_id
  claim_values                         = local.git_oauth_permission_scopes
}
resource "azuread_application_password" "git_azdo" {
  application_id = azuread_application.git_azdo.id
  display_name   = "snowflake-git-azdo"
}
# Store the Git OAuth client secret in `kv-xyz9-datafactory` as `<account>-git-azdo-client-secret`
resource "azurerm_key_vault_secret" "git_azdo" {
  name         = "${var.account.name}-git-azdo-client-secret"
  value        = azuread_application_password.git_azdo.value
  key_vault_id = local.config.roots["ab-sfbootstrap"].project_vault_id
}
# Create the `INT_API_GIT_DBT` API integration so Snowsight users sign in to this account's `.dbt` repos.
# snowflakedb/snowflake 2.24.0 rejects OAuth scopes other than read_api, read_repository, and write_repository, so the Azure DevOps scopes are set in this statement.
resource "snowflake_execute" "git_dbt_api_integration" {
  execute  = <<-EOT
    CREATE OR REPLACE API INTEGRATION ${local.resource_names.snowflake.git_dbt_api_integration}
      API_PROVIDER = git_https_api
      API_ALLOWED_PREFIXES = (${join(", ", [for origin in local.git_dbt_origins : "'${origin}'"])})
      API_USER_AUTHENTICATION = (
        TYPE = OAUTH2
        OAUTH_AUTHORIZATION_ENDPOINT = 'https://login.microsoftonline.com/${var.tenant_id}/oauth2/v2.0/authorize'
        OAUTH_TOKEN_ENDPOINT = 'https://login.microsoftonline.com/${var.tenant_id}/oauth2/v2.0/token'
        OAUTH_CLIENT_ID = '${azuread_application.git_azdo.client_id}'
        OAUTH_CLIENT_SECRET = '${replace(azuread_application_password.git_azdo.value, "'", "''")}'
        OAUTH_ACCESS_TOKEN_VALIDITY = 3600
        OAUTH_REFRESH_TOKEN_VALIDITY = 7776000
        OAUTH_ALLOWED_SCOPES = (${join(", ", [for scope in local.git_oauth_token_scopes : "'${scope}'"])})
        OAUTH_USERNAME = 'oauth2'
      )
      ENABLED = TRUE
      COMMENT = 'Snowsight Git OAuth for this account''s .dbt repos in Azure DevOps.'
  EOT
  revert   = "DROP API INTEGRATION IF EXISTS ${local.resource_names.snowflake.git_dbt_api_integration}"
  query    = <<-EOT
    SHOW API INTEGRATIONS LIKE '${local.resource_names.snowflake.git_dbt_api_integration}'
    ->> SELECT "name" AS "name" FROM $1
  EOT
  provider = snowflake.accountadmin
}
# Grant `USAGE` on `INT_API_GIT_DBT` to this account's project roles so the role selected in Snowsight can use the integration
resource "snowflake_grant_privileges_to_account_role" "git_dbt_usage" {
  for_each          = snowflake_account_role.project_roles
  account_role_name = each.value.name
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "INTEGRATION"
    object_name = local.resource_names.snowflake.git_dbt_api_integration
  }
  depends_on = [snowflake_execute.git_dbt_api_integration]
  lifecycle {
    replace_triggered_by = [snowflake_execute.git_dbt_api_integration]
  }
  provider = snowflake.securityadmin
}

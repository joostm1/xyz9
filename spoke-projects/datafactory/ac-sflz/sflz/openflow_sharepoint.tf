# Microsoft Graph application id. `Sites.Selected` is an application role on this service principal.
data "azuread_service_principal" "msgraph" {
  count     = length(local.openflow_teams) > 0 ? 1 : 0
  client_id = "00000003-0000-0000-c000-000000000000"
}
# Create the Entra app `Snowflake <account> Openflow <dataset>` and consent `Sites.Selected`. Grant that app read only on the sites in the dataset's `sharepoint` map with `az rest --method post --url https://graph.microsoft.com/v1.0/sites/{hostname}:/sites/{name}:/permissions` and body `{"roles":["read"],"grantedToIdentities":[{"application":{"id":"<client-id>","displayName":"<app-display-name>"}}]}`.
resource "azuread_application" "openflow_sharepoint" {
  for_each     = local.openflow_teams
  display_name = "Snowflake ${lower(var.account.identifier)} Openflow ${each.key}"
  description  = "Microsoft Graph app for Openflow SharePoint on dataset ${each.key}. Grant read only on the sites in that dataset's sharepoint map."
  owners       = toset([local.config.projects.azhubs.owner_user.object_id, local.config.projects.azhubs.client.service_principal.object_id])
  required_resource_access {
    resource_app_id = data.azuread_service_principal.msgraph[0].client_id
    resource_access {
      id   = one([for role in data.azuread_service_principal.msgraph[0].app_roles : role.id if role.value == "Sites.Selected"])
      type = "Role"
    }
  }
}
resource "azuread_service_principal" "openflow_sharepoint" {
  for_each  = local.openflow_teams
  client_id = azuread_application.openflow_sharepoint[each.key].client_id
  owners    = toset([local.config.projects.azhubs.owner_user.object_id, local.config.projects.azhubs.client.service_principal.object_id])
}
resource "azuread_app_role_assignment" "openflow_sharepoint_sites_selected" {
  for_each            = local.openflow_teams
  app_role_id         = one([for role in data.azuread_service_principal.msgraph[0].app_roles : role.id if role.value == "Sites.Selected"])
  principal_object_id = azuread_service_principal.openflow_sharepoint[each.key].object_id
  resource_object_id  = data.azuread_service_principal.msgraph[0].object_id
}
resource "azuread_application_password" "openflow_sharepoint" {
  for_each       = local.openflow_teams
  application_id = azuread_application.openflow_sharepoint[each.key].id
  display_name   = "openflow-${each.key}"
}
# Store the dataset Openflow client secret in `kv-xyz9-datafactory`
resource "azurerm_key_vault_secret" "openflow_sharepoint" {
  for_each     = local.openflow_teams
  name         = "${var.account.name}-openflow-${each.key}-client-secret"
  value        = azuread_application_password.openflow_sharepoint[each.key].value
  key_vault_id = local.config.roots["ab-sfbootstrap"].project_vault_id
}
# Create Snowflake secret `OPENFLOW_<DATASET>_CLIENT_SECRET` for that dataset's Entra app
resource "snowflake_secret_with_generic_string" "sharepoint" {
  for_each      = local.openflow_teams
  name          = "OPENFLOW_${upper(each.key)}_CLIENT_SECRET"
  database      = snowflake_database.openflow[0].name
  schema        = snowflake_schema.openflow_control[0].name
  secret_string = azurerm_key_vault_secret.openflow_sharepoint[each.key].value
  comment       = "Entra client secret for the Openflow SharePoint app of dataset ${each.key}."
  provider      = snowflake.accountadmin
}
# Egress for every dataset runtime. HOST_PORT requires a port; the allow list omits it for login.microsoftonline.com and *.svc.ms.
resource "snowflake_network_rule" "sharepoint" {
  count    = length(local.openflow_teams) > 0 ? 1 : 0
  name     = local.resource_names.snowflake.openflow.network_rule
  database = snowflake_database.openflow[0].name
  schema   = snowflake_schema.openflow_control[0].name
  mode     = "EGRESS"
  type     = "HOST_PORT"
  value_list = toset(concat(
    [for host in local.sharepoint_hosts : "${host}:443"],
    [
      "graph.microsoft.com:443",
      "graph.microsoft.com:80",
      "login.microsoftonline.com:443",
      "*.svc.ms:443",
    ],
  ))
  comment  = "Egress hosts for the Openflow SharePoint runtimes."
  provider = snowflake.accountadmin
}
# Create external access integration `OPENFLOW_<DATASET>_EAI`, allowed to use only that dataset's secret
resource "snowflake_external_access_integration" "sharepoint" {
  for_each              = local.openflow_teams
  name                  = "OPENFLOW_${upper(each.key)}_EAI"
  enabled               = true
  allowed_network_rules = [snowflake_network_rule.sharepoint[0].fully_qualified_name]
  allowed_authentication_secrets {
    secrets = [snowflake_secret_with_generic_string.sharepoint[each.key].fully_qualified_name]
  }
  comment  = "External access integration for Openflow runtime ${upper(each.key)}."
  provider = snowflake.accountadmin
}
resource "snowflake_grant_privileges_to_account_role" "sharepoint_execute_as_eai" {
  for_each          = local.openflow_teams
  account_role_name = snowflake_account_role.openflow_execute_as[each.key].name
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "INTEGRATION"
    object_name = snowflake_external_access_integration.sharepoint[each.key].name
  }
  provider = snowflake.accountadmin
}
resource "snowflake_grant_privileges_to_account_role" "sharepoint_execute_as_secret" {
  for_each          = local.openflow_teams
  account_role_name = snowflake_account_role.openflow_execute_as[each.key].name
  privileges        = ["USAGE"]
  on_schema_object {
    object_type = "SECRET"
    object_name = snowflake_secret_with_generic_string.sharepoint[each.key].fully_qualified_name
  }
  provider = snowflake.accountadmin
}

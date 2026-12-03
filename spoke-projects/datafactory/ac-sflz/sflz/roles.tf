# Terraform-owned Snowflake roles linked under Entra/SCIM-provisioned parent role names
# entra's scim client provisiones roles like 'sg-datafactory-platform-admin', i.e., the display name of the ad group connected to the app role
# this was ugly at first sight and a good idea later on; a clear demarcation between scim and terraform as provisioner
resource "snowflake_account_role" "project_roles" {
  for_each = module.project_roles.by_key
  name     = upper(replace(each.key, "-", "_"))
  comment  = "Project role for ${each.key}"
  provider = snowflake.securityadmin
}
# role connection/demarcation point; GRANT ROLE <child> TO ROLE <parent>
resource "snowflake_grant_account_role" "project_roles" {
  for_each         = module.project_roles.by_key
  parent_role_name = upper(var.entra_groups[each.key].display_name)
  role_name        = snowflake_account_role.project_roles[each.key].name
  provider         = snowflake.securityadmin
  depends_on       = [azuread_synchronization_job.snowflake_entraid_scim]
}
# Grant `ACCOUNTADMIN` to `PLATFORM_ADMIN` and `SYSADMIN` to `PLATFORM_ENGINEER` so the Entra platform roles inherit them
resource "snowflake_grant_account_role" "account_roles" {
  for_each         = local.config.snowflake.account_roles
  role_name        = each.key
  parent_role_name = snowflake_account_role.project_roles[each.value.parent_role_key].name
  provider         = snowflake.accountadmin
}
# dataset roles for this account may read this account's identifier secret
resource "azurerm_role_assignment" "dataset_roles_account_identifier" {
  for_each = {
    for key, group in var.entra_groups : key => group
    if startswith(key, "dataset-") && contains(keys(module.project_roles.by_key), key)
  }
  scope                = var.account.provisioner.secret_resource_ids.account_identifier
  role_definition_name = "Key Vault Secrets User"
  principal_id         = each.value.object_id
  principal_type       = "Group"
}

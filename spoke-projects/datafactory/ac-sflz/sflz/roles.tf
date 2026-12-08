# Role name matches the Entra group, for example `DATASET_KNMI_ENGINEER`.
# `AAD_PROVISIONER` must own the role. SCIM only matches roles it can see, and it can see roles it owns.
resource "snowflake_account_role" "project_roles" {
  for_each = module.project_roles.by_key
  name     = upper(replace(each.key, "-", "_"))
  comment  = "Project role for ${each.key}"
  provider = snowflake.securityadmin
}
resource "snowflake_grant_ownership" "project_roles" {
  for_each            = module.project_roles.by_key
  account_role_name   = local.resource_names.snowflake.scim_provisioner_role
  outbound_privileges = "COPY"
  on {
    object_type = "ROLE"
    object_name = snowflake_account_role.project_roles[each.key].name
  }
  # Destroy grants ownership back to the provider role. SECURITYADMIN drops project_roles, so it must receive that ownership.
  provider = snowflake.securityadmin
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

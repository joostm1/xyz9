# Create `OPENFLOW_ADMIN` so a platform admin can open the Openflow UI without using `ACCOUNTADMIN`
resource "snowflake_account_role" "openflow_admin" {
  count    = local.openflow_enabled ? 1 : 0
  name     = local.resource_names.snowflake.openflow.admin_role
  comment  = "Openflow administration for account ${var.account.name}."
  provider = snowflake.securityadmin
}
resource "snowflake_grant_privileges_to_account_role" "openflow_admin_account" {
  count             = local.openflow_enabled ? 1 : 0
  account_role_name = snowflake_account_role.openflow_admin[0].name
  privileges        = ["CREATE OPENFLOW DEPLOYMENT", "CREATE DATABASE", "CREATE INTEGRATION", "CREATE COMPUTE POOL", "CREATE WAREHOUSE"]
  on_account        = true
  provider          = snowflake.accountadmin
}
# Grant `OPENFLOW_ADMIN` to `sg-datafactory-platform-admin` so that Entra role can open the deployment
resource "snowflake_grant_account_role" "openflow_admin_platform_admin" {
  count            = local.openflow_enabled ? 1 : 0
  role_name        = snowflake_account_role.openflow_admin[0].name
  parent_role_name = upper(var.entra_groups["platform-admin"].display_name)
  provider         = snowflake.securityadmin
}
# Grant `OPENFLOW_ADMIN` to the account admin and set it as `DEFAULT_ROLE`; Openflow OAuth blocks `ACCOUNTADMIN`
resource "snowflake_execute" "openflow_admin_default_role" {
  count    = local.openflow_enabled ? 1 : 0
  execute  = <<-EOT
    EXECUTE IMMEDIATE $$
    DECLARE
      user_name STRING;
    BEGIN
      SHOW USERS;
      SELECT "name" INTO :user_name FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
        WHERE "login_name" = '${replace(upper(var.account.username), "'", "''")}';
      GRANT ROLE ${snowflake_account_role.openflow_admin[0].name} TO USER IDENTIFIER(:user_name);
      ALTER USER IDENTIFIER(:user_name) SET DEFAULT_ROLE = ${snowflake_account_role.openflow_admin[0].name};
    END;
    $$
  EOT
  revert   = <<-EOT
    EXECUTE IMMEDIATE $$
    DECLARE
      user_name STRING;
    BEGIN
      SHOW USERS;
      SELECT "name" INTO :user_name FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
        WHERE "login_name" = '${replace(upper(var.account.username), "'", "''")}';
      ALTER USER IDENTIFIER(:user_name) SET DEFAULT_ROLE = ACCOUNTADMIN;
      REVOKE ROLE ${snowflake_account_role.openflow_admin[0].name} FROM USER IDENTIFIER(:user_name);
    END;
    $$
  EOT
  query    = "SELECT 1"
  provider = snowflake.accountadmin
}
# Create `OPENFLOW_<DATASET>_EXECUTE_AS_RL` before that dataset's runtime; the runtime does not create this role
resource "snowflake_account_role" "openflow_execute_as" {
  for_each = local.openflow_teams
  name     = "OPENFLOW_${upper(each.key)}_EXECUTE_AS_RL"
  comment  = "Execute-as role for Openflow runtime ${upper(each.key)}."
  provider = snowflake.securityadmin
}
# Grant each execute-as role to `ACCOUNTADMIN` so the provisioner can create the runtime
resource "snowflake_grant_account_role" "openflow_execute_as_accountadmin" {
  for_each         = local.openflow_teams
  role_name        = snowflake_account_role.openflow_execute_as[each.key].name
  parent_role_name = "ACCOUNTADMIN"
  provider         = snowflake.securityadmin
}
# Limit each execute-as role to its own dataset database
resource "snowflake_grant_privileges_to_account_role" "openflow_execute_as_dataset" {
  for_each          = local.openflow_teams
  account_role_name = snowflake_account_role.openflow_execute_as[each.key].name
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "DATABASE"
    object_name = snowflake_database.dataset[each.key].name
  }
  provider = snowflake.sysadmin
}
# Create control database `OPENFLOW` for the runtimes, network rule, and secrets
resource "snowflake_database" "openflow" {
  count    = local.openflow_enabled ? 1 : 0
  name     = local.resource_names.snowflake.openflow.database
  comment  = "Openflow control-plane objects for the account runtimes."
  provider = snowflake.sysadmin
}
resource "snowflake_schema" "openflow_control" {
  count    = local.openflow_enabled ? 1 : 0
  name     = local.resource_names.snowflake.openflow.schema
  database = snowflake_database.openflow[0].name
  comment  = "Openflow runtimes, network rule, and secrets."
  provider = snowflake.sysadmin
}
resource "snowflake_grant_privileges_to_account_role" "openflow_admin_database" {
  count             = local.openflow_enabled ? 1 : 0
  account_role_name = snowflake_account_role.openflow_admin[0].name
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "DATABASE"
    object_name = snowflake_database.openflow[0].name
  }
  provider = snowflake.sysadmin
}
resource "snowflake_grant_privileges_to_account_role" "openflow_admin_schema" {
  count             = local.openflow_enabled ? 1 : 0
  account_role_name = snowflake_account_role.openflow_admin[0].name
  privileges        = ["USAGE"]
  on_schema {
    schema_name = snowflake_schema.openflow_control[0].fully_qualified_name
  }
  provider = snowflake.sysadmin
}
# Create Snowflake-managed deployment `OPENFLOW` on account `az1`
resource "snowflake_openflow_deployment_snowflake_managed" "openflow" {
  count            = local.openflow_enabled ? 1 : 0
  name             = local.resource_names.snowflake.openflow.deployment
  comment          = "Snowflake-managed Openflow deployment for account ${var.account.name}."
  use_private_link = "true"
  provider         = snowflake.accountadmin
  timeouts {
    create = "60m"
    update = "60m"
    delete = "60m"
  }
}
resource "snowflake_grant_privileges_to_account_role" "openflow_admin_deployment" {
  count             = local.openflow_enabled ? 1 : 0
  account_role_name = snowflake_account_role.openflow_admin[0].name
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "OPENFLOW DEPLOYMENT"
    object_name = snowflake_openflow_deployment_snowflake_managed.openflow[0].name
  }
  provider = snowflake.accountadmin
}
# Create runtime `NYT` or `KNMI` in `OPENFLOW.CONTROL`; one runtime per dataset that has a SharePoint connection
resource "snowflake_openflow_runtime" "sharepoint" {
  for_each                     = local.openflow_teams
  database                     = snowflake_database.openflow[0].name
  schema                       = snowflake_schema.openflow_control[0].name
  name                         = upper(each.key)
  deployment                   = snowflake_openflow_deployment_snowflake_managed.openflow[0].name
  node_type                    = "SMALL"
  min_nodes                    = 1
  max_nodes                    = 1
  execute_as_role              = snowflake_account_role.openflow_execute_as[each.key].name
  external_access_integrations = toset([snowflake_external_access_integration.sharepoint[each.key].name])
  comment                      = "Openflow runtime for dataset ${each.key}."
  provider                     = snowflake.accountadmin
  depends_on                   = [snowflake_grant_account_role.openflow_execute_as_accountadmin]
  timeouts {
    create = "60m"
    update = "60m"
    delete = "60m"
  }
}

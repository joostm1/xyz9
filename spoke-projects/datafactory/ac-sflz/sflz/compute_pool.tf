# Every dataset engineer may create compute pools. The pool itself is that team's configuration.
resource "snowflake_grant_privileges_to_account_role" "dataset_engineer_create_compute_pool" {
  for_each = {
    for key, role in module.dataset_roles_enumerated.by_key : key => role
    if role.role == "engineer"
  }
  account_role_name = snowflake_account_role.project_roles["dataset-${each.key}"].name
  privileges        = ["CREATE COMPUTE POOL"]
  on_account        = true
  provider          = snowflake.accountadmin
}

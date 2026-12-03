module "ext_stage" {
  source          = "../ext_stage"
  config          = var.config
  project         = var.project
  tenant_id       = var.tenant_id
  entra_groups    = var.entra_groups
  resource_names  = var.resource_names
  use_privatelink = false
  providers = {
    snowflake.accountadmin = snowflake.accountadmin
  }
}

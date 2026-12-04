module "project_roles" {
  source          = "../../../../catalog/terraform/modules/scope_enumerator"
  tree            = try(local.project.scopes, {})
  enum_key        = "roles"
  enum_value_name = "role"
  segment_translations = {
    datasets = "dataset"
  }
}
# Azure accounts use private link. AWS accounts use the public blob and queue endpoints.
module "ext_stage" {
  source            = "./ext_stage"
  account           = var.account
  config            = local.config
  project           = local.project
  tenant_id         = var.tenant_id
  private_dns_rg_id = var.private_dns_rg_id
  entra_groups      = var.entra_groups
  client_p12        = var.client_p12
  resource_names    = local.resource_names
  use_privatelink   = var.account.cloud_platform == "azure"
  providers = {
    snowflake.accountadmin = snowflake.accountadmin
  }
}

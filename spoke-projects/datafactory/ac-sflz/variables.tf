# module inputs; same-project config from ab-sfbootstrap remote_state
variable "state_key" {
  type = string
}
variable "project_name" {
  type = string
}
variable "corp_vault_id" {
  type = string
}
variable "tenant_id" {
  type = string
}
variable "storage_account_name" {
  type = string
}
variable "resource_group_name" {
  type = string
}
locals {
  org     = jsondecode(file("../../../catalog/org.json"))
  project = jsondecode(file("../../../catalog/projects/${var.project_name}.json"))
  config  = data.terraform_remote_state.am_sfbootstrap.outputs.config

  private_dns_rg_id  = local.config.projects.azhubs.hub.rg.id
  snowflake_accounts = local.config.snowflake.accounts

  entra_groups = {
    for key, group in azuread_group.project_roles : key => {
      object_id    = group.object_id
      display_name = group.display_name
    }
  }
  sflz_landing_zones = {
    az1 = module.sflz_az1.landing_zone
    aw1 = module.sflz_aw1.landing_zone
  }
}

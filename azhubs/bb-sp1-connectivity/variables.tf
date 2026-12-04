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
  org_folder = "../../catalog"
  org        = jsondecode(file("${local.org_folder}/org.json"))
  project    = jsondecode(file("${local.org_folder}/projects/${var.project_name}.json"))
  config     = data.terraform_remote_state.ba_hubs.outputs.config
  # rg, vault, and groups are roots["am-foundation"], carried by ba-hubs
  project_view = merge(local.config, local.config.roots["am-foundation"])
  # office sites are owned by the datacenter project seed
  offices      = try(local.project.offices, {})
  hub_dns_ipv4 = local.config.roots["ba-hubs"].dns_servers.ipv4
  hub_dns_ipv6 = local.config.roots["ba-hubs"].dns_servers.ipv6
}

# module inputs; same-project config from ad-devops remote_state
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
variable "cloudflare_api_token" {
  type      = string
  sensitive = true
  default   = ""
}

locals {
  org     = jsondecode(file("../../../catalog/org.json"))
  project = jsondecode(file("../../../catalog/projects/${var.project_name}.json"))
  # our predecessor
  config = data.terraform_remote_state.au_devops.outputs.config
  datasets = {
    for key, dataset in local.config.scopes.datasets : key => dataset
    if dataset.snowflake_account == local.azure_snowflake.name
  }
  azure_snowflake = local.config.snowflake.accounts["az1"]
  azure_sflz      = local.config.roots["ac-sflz"].accounts["az1"]
  # private DNS zones are in the same resource group as kv-xyz9-azhubs
  private_dns_rg_id = regex("^/subscriptions/[^/]+/resourceGroups/[^/]+", local.config.projects.azhubs.vault.id)
  resource_names = {
    az = {
      shir_host_adf = "adf-${local.org.name}-${local.project.name}"
      shir_ir       = "shir"
      shir_vm       = "shir"
      shir_nic      = "shir-nic"
      shir_osdisk   = "shir-osdisk"
      adf = {
        for dataset_key in keys(local.datasets) : dataset_key => "adf-${dataset_key}"
      }
      adf_rg = {
        for dataset_key in keys(local.datasets) : dataset_key => "rg-${local.project.name}-${dataset_key}"
      }
      dataset_vault = {
        for dataset_key in keys(local.datasets) : dataset_key => "kv-${local.org.name}-${dataset_key}"
      }
      adf_pe = {
        for dataset_key in keys(local.datasets) : dataset_key => "pe-adf-${dataset_key}"
      }
      adf_deploy = {
        for dataset_key in keys(local.datasets) : dataset_key => "id-adf-deploy-${dataset_key}"
      }
      adf_deploy_platform = "id-adf-deploy-platform"
      shir_vm_container   = "shir-vm"
      util                = "sa${local.project.name}util"
      util_pe_blob        = "pe-sa${local.project.name}util-blob"
    }
  }
}

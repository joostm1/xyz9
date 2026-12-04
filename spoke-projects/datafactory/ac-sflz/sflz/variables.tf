variable "account" {
  type = any
}
variable "config" {
  type = any
}
variable "project" {
  type = any
}
variable "tenant_id" {
  type = string
}
variable "private_dns_rg_id" {
  type = string
}
variable "entra_groups" {
  type = any
}
variable "client_p12" {
  type      = string
  sensitive = true
}
variable "scim_pat" {
  type      = string
  sensitive = true
}
locals {
  # Account names are not secret. The living config object is sensitive because other fields are.
  snowflake_account_names  = nonsensitive(toset(keys(var.config.snowflake.accounts)))
  project_dataset_accounts = [for dataset in values(try(var.project.scopes.datasets, {})) : try(dataset.snowflake_account, "")]
  config_dataset_accounts  = nonsensitive([for dataset in values(try(var.config.scopes.datasets, {})) : try(dataset.snowflake_account, "")])
  # This account's datasets only. `snowflake_account` on the dataset selects az1 or aw1.
  account_datasets = {
    for key, dataset in try(var.project.scopes.datasets, {}) : key => dataset
    if try(dataset.snowflake_account, null) == var.account.name
  }
  project = merge(var.project, {
    scopes = merge(try(var.project.scopes, {}), {
      datasets = local.account_datasets
    })
  })
  config = merge(var.config, {
    scopes = merge(try(var.config.scopes, {}), {
      datasets = {
        for key, dataset in try(var.config.scopes.datasets, {}) : key => dataset
        if try(dataset.snowflake_account, null) == var.account.name
      }
    })
  })
  resource_names = {
    az = {
      ext_stage            = "sa${local.project.name}${var.account.name}stage"
      int_stage_pe_blob    = "pe-int-stage-blob-${var.account.name}"
      resource_group       = "rg-${local.project.name}"
      sf_pvlinksvc_pe      = "pe-snowflake-service-${var.account.name}"
      storage_queue        = "notifications"
      storage_system_topic = "st-sa-${var.account.name}"
      subnet               = "sn1"
      vnet                 = "vn1"
    }
    snowflake = {
      location_id = {
        west-europe = "amszqu"
      }
      storage_integration         = upper("INT_STORAGE_sa${local.project.name}")
      notification_integration    = upper("INT_NOTIFICATION_sa${local.project.name}")
      sso_integration             = "INT_SECURITY_SAML_SSO"
      sso_integration_privatelink = "INT_SECURITY_SAML_SSO_PRIVATELINK"
      dbt_cloud_external_oauth    = "INT_SECURITY_EXTERNAL_OAUTH_DBT_CLOUD"
      scim_external_oauth         = "EXTERNAL_OAUTH_FOR_SCIM"
      scim_integration            = "INT_SECURITY_SCIM"
      git_dbt_api_integration     = "INT_API_GIT_DBT"
      scim_provisioner_role       = var.account.scim.provisioner_role
      scim_service_user           = var.account.scim.service_user
      openflow = {
        admin_role   = "OPENFLOW_ADMIN"
        database     = "OPENFLOW"
        schema       = "CONTROL"
        deployment   = "OPENFLOW"
        network_rule = "OPENFLOW_SHAREPOINT_NETWORK_RULE"
      }
    }
  }
  # `privatelink-account-url` host from ab-sfbootstrap, scheme stripped, so it matches a `<name>.<zone>` entry of `privatelink_config`.
  privatelink_account_host = trimsuffix(replace(replace(var.account.privatelink["privatelink-account-url"], "https://", ""), "http://", ""), ".")
  # Zone key of `privatelink_config` that owns that host. Public account URLs drop the `privatelink.` prefix.
  privatelink_account_zone = one([
    for zone in keys(var.account.privatelink_config) : zone
    if endswith(local.privatelink_account_host, ".${zone}")
  ])
  snowflake_account_public_zone = trimprefix(local.privatelink_account_zone, "privatelink.")
  openflow_enabled              = var.account.name == "az1"
  # One entry per dataset sharepoint connection, keyed `nyt.policies`
  sharepoint_connections = local.openflow_enabled ? {
    for connection in flatten([
      for dataset_key, dataset in try(local.project.scopes.datasets, {}) : [
        for connection_key, connection in try(dataset.sharepoint, {}) : {
          dataset_key      = dataset_key
          connection_key   = connection_key
          site_url         = connection.site_url
          document_library = connection.document_library
          source_folder    = connection.source_folder
          host             = regex("^https://([^/]+)", connection.site_url)[0]
        }
      ]
    ]) : "${connection.dataset_key}.${connection.connection_key}" => connection
  } : {}
  openflow_teams   = toset(distinct([for connection in local.sharepoint_connections : connection.dataset_key]))
  sharepoint_hosts = toset([for connection in local.sharepoint_connections : connection.host])
  scim_endpoint_id = try(snowflake_execute.snowflake_entraid_scim_endpoint[0].query_results[0].scim_endpoint_id, null)
  landing_zone     = one(concat(module.ext_stage_privatelink, module.ext_stage_public))
}
# Reject a dataset whose `snowflake_account` is missing or not a key of `snowflake.accounts`
resource "terraform_data" "dataset_snowflake_account" {
  lifecycle {
    precondition {
      condition = alltrue([
        for account_name in concat(local.project_dataset_accounts, local.config_dataset_accounts) :
        contains(local.snowflake_account_names, account_name)
      ])
      error_message = "Each dataset needs snowflake_account set to a key of snowflake.accounts (${join(", ", sort(local.snowflake_account_names))}). Apply ab-sfbootstrap before ac-sflz so the living config carries the field."
    }
  }
}

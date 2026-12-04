variable "config" {
  type = any
}
variable "project" {
  type = any
}
variable "tenant_id" {
  type = string
}
variable "entra_groups" {
  type = any
}
variable "resource_names" {
  type = any
}
variable "use_privatelink" {
  type = bool
}
variable "account" {
  type = any
}
variable "private_dns_rg_id" {
  type = string
}
variable "client_p12" {
  type      = string
  sensitive = true
}
locals {
  config                          = var.config
  project                         = var.project
  resource_names                  = var.resource_names
  private_dns_rg_id               = var.private_dns_rg_id
  privatelink                     = try(var.account.privatelink, {})
  privatelink_config              = try(var.account.privatelink_config, {})
  privatelink_account_host        = try(var.account.privatelink_account_host, "")
  privatelink_account_zone        = try(var.account.privatelink_account_zone, "")
  privatelink_account_record_name = local.privatelink_account_zone == "" ? "" : trimsuffix(local.privatelink_account_host, ".${local.privatelink_account_zone}")
  privatelink_cname_records = {
    for item in flatten([
      for zone, names in local.privatelink_config : [
        for name in names : {
          key  = "${zone}/${name}"
          zone = zone
          name = name
        }
        if var.use_privatelink && (zone != local.privatelink_account_zone || name != local.privatelink_account_record_name)
      ]
      ]) : item.key => {
      zone = item.zone
      name = item.name
    }
  }
  ext_stage_blob_pe_connection = try(one([
    for c in try(data.azapi_resource_list.get_sf_end_ext_stage_blob[0].output.connections, []) : c.name
    if lower(try(c.private_endpoint_id, "")) == lower(snowflake_execute.external_stage_private_endpoint[0].query_results[0].snowflake_resource_id)
  ]), null)
  ext_stage_queue_pe_connection = try(one([
    for c in try(data.azapi_resource_list.get_sf_end_ext_stage_queue[0].output.connections, []) : c.name
    if lower(try(c.private_endpoint_id, "")) == lower(snowflake_execute.external_stage_queue_private_endpoint[0].query_results[0].snowflake_resource_id)
  ]), null)
  storage_integration_client_id      = try(regex("client_id=([^&]+)", one(snowflake_storage_integration_azure.sflz).describe_output[0].consent_url)[0], null)
  notification_integration_client_id = try(snowflake_execute.notification_integration_azure[0].query_results[0].client_id, null)
  notification_privatelink_clause    = var.use_privatelink ? "\nUSE_PRIVATELINK_ENDPOINT = ${local.ext_stage_queue_pe_connection != null ? "TRUE" : "FALSE"}" : ""
  sflz_storage_role_assignments = merge(
    length(azuread_service_principal.sflz_storage_mta) == 0 ? {} : {
      storage_mta_principal_blob_contributor = {
        principal_id = azuread_service_principal.sflz_storage_mta[0].object_id
        role_name    = "Storage Blob Data Contributor"
        description  = "Grant blob access to the storage integration service principal on the external stage storage account"
      }
    },
    {
      deployment_principal_storage_blob_contributor = {
        principal_id = local.config.projects.azhubs.client.service_principal.object_id
        role_name    = "Storage Blob Data Contributor"
        description  = "Grant blob data to deployment principal on the external stage storage account"
      }
      external_stage_system_topic = {
        principal_id = azurerm_eventgrid_system_topic.sflz_external_stage_topic.identity[0].principal_id
        role_name    = "Storage Queue Data Message Sender"
        description  = "Grant send messages permission to Event Grid System Topic to send messages to the notification queue"
      }
      notification_mta_principal_queue_contributor = {
        principal_id = azuread_service_principal.sflz_notification_mta[0].object_id
        role_name    = "Storage Queue Data Contributor"
        description  = "Grant queue access to the notification integration service principal on the external stage storage account"
      }
    }
  )
}

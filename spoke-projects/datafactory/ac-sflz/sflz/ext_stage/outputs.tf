output "resource_ids" {
  value = {
    ext_stage            = azurerm_storage_account.sflz_external_stage.id
    int_stage            = var.use_privatelink ? try(local.privatelink["privatelink-internal-stage"], null) : null
    resource_group       = local.config.projects.azhubs.spoke.rg.id
    resource_group_name  = local.config.projects.azhubs.spoke.rg.name
    storage_queue        = azurerm_storage_queue.sflz_notification_queue.id
    storage_system_topic = azurerm_eventgrid_system_topic.sflz_external_stage_topic.id
  }
}
output "integrations" {
  value = {
    storage_name      = local.resource_names.snowflake.storage_integration
    notification_name = local.resource_names.snowflake.notification_integration
    storage = try(one([
      for sp in azuread_service_principal.sflz_storage_mta : {
        client_id = sp.client_id
        object_id = sp.object_id
        name      = sp.display_name
      }
    ]), null)
    notification = try({
      client_id = azuread_service_principal.sflz_notification_mta[0].client_id
      object_id = azuread_service_principal.sflz_notification_mta[0].object_id
      name      = azuread_service_principal.sflz_notification_mta[0].display_name
    }, null)
    workload_identity = {
      client_id = azuread_service_principal.sflz_workload_identity_mta.client_id
      object_id = azuread_service_principal.sflz_workload_identity_mta.object_id
      name      = azuread_service_principal.sflz_workload_identity_mta.display_name
    }
  }
}
output "resource_group" {
  value = {
    name     = local.config.projects.azhubs.spoke.rg.name
    location = local.config.projects.azhubs.spoke.rg.location
    id       = local.config.projects.azhubs.spoke.rg.id
  }
}
output "containers" {
  value = {
    for dataset_key in keys(local.config.scopes.datasets) : dataset_key => {
      for key, row in module.dataset_x_layer_azure.by_key : row.container => {
        name = azurerm_storage_container.layer[key].name
        id   = azurerm_storage_container.layer[key].id
      } if row.dataset_key == dataset_key
    }
  }
}

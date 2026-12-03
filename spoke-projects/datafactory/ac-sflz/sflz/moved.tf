# Keep az1 addresses when the external stage moves out of module.azure into ext_stage_privatelink.ext_stage
moved {
  from = module.azure[0].azurerm_storage_account.sflz_external_stage
  to   = module.ext_stage_privatelink[0].module.ext_stage.azurerm_storage_account.sflz_external_stage
}
moved {
  from = module.azure[0].azurerm_storage_management_policy.sflz_external_stage_retention
  to   = module.ext_stage_privatelink[0].module.ext_stage.azurerm_storage_management_policy.sflz_external_stage_retention
}
moved {
  from = module.azure[0].azurerm_storage_queue.sflz_notification_queue
  to   = module.ext_stage_privatelink[0].module.ext_stage.azurerm_storage_queue.sflz_notification_queue
}
moved {
  from = module.azure[0].snowflake_storage_integration_azure.sflz
  to   = module.ext_stage_privatelink[0].module.ext_stage.snowflake_storage_integration_azure.sflz
}
moved {
  from = module.azure[0].azuread_service_principal.sflz_storage_mta
  to   = module.ext_stage_privatelink[0].module.ext_stage.azuread_service_principal.sflz_storage_mta
}
moved {
  from = module.azure[0].snowflake_execute.external_stage_private_endpoint
  to   = module.ext_stage_privatelink[0].module.ext_stage.snowflake_execute.external_stage_private_endpoint[0]
}
moved {
  from = module.azure[0].time_sleep.wait_for_ext_stage_blob_pe
  to   = module.ext_stage_privatelink[0].module.ext_stage.time_sleep.wait_for_ext_stage_blob_pe[0]
}
moved {
  from = module.azure[0].data.azapi_resource_list.get_sf_end_ext_stage_blob
  to   = module.ext_stage_privatelink[0].module.ext_stage.data.azapi_resource_list.get_sf_end_ext_stage_blob[0]
}
moved {
  from = module.azure[0].terraform_data.approve_sf_end_ext_stage_blob
  to   = module.ext_stage_privatelink[0].module.ext_stage.terraform_data.approve_sf_end_ext_stage_blob[0]
}
moved {
  from = module.azure[0].snowflake_execute.external_stage_queue_private_endpoint
  to   = module.ext_stage_privatelink[0].module.ext_stage.snowflake_execute.external_stage_queue_private_endpoint[0]
}
moved {
  from = module.azure[0].time_sleep.wait_for_ext_stage_queue_pe
  to   = module.ext_stage_privatelink[0].module.ext_stage.time_sleep.wait_for_ext_stage_queue_pe[0]
}
moved {
  from = module.azure[0].data.azapi_resource_list.get_sf_end_ext_stage_queue
  to   = module.ext_stage_privatelink[0].module.ext_stage.data.azapi_resource_list.get_sf_end_ext_stage_queue[0]
}
moved {
  from = module.azure[0].terraform_data.approve_sf_end_ext_stage_queue
  to   = module.ext_stage_privatelink[0].module.ext_stage.terraform_data.approve_sf_end_ext_stage_queue[0]
}
moved {
  from = module.azure[0].azurerm_eventgrid_system_topic.sflz_external_stage_topic
  to   = module.ext_stage_privatelink[0].module.ext_stage.azurerm_eventgrid_system_topic.sflz_external_stage_topic
}
moved {
  from = module.azure[0].snowflake_execute.notification_integration_azure[0]
  to   = module.ext_stage_privatelink[0].module.ext_stage.snowflake_execute.notification_integration_azure[0]
}
moved {
  from = module.azure[0].azuread_service_principal.sflz_notification_mta[0]
  to   = module.ext_stage_privatelink[0].module.ext_stage.azuread_service_principal.sflz_notification_mta[0]
}
moved {
  from = module.azure[0].azurerm_role_assignment.sflz_storage_role_assignments
  to   = module.ext_stage_privatelink[0].module.ext_stage.azurerm_role_assignment.sflz_storage_role_assignments
}
moved {
  from = module.azure[0].azurerm_eventgrid_system_topic_event_subscription.sflz_external_stage_blob_events
  to   = module.ext_stage_privatelink[0].module.ext_stage.azurerm_eventgrid_system_topic_event_subscription.sflz_external_stage_blob_events
}
moved {
  from = module.azure[0].azuread_service_principal.sflz_workload_identity_mta
  to   = module.ext_stage_privatelink[0].module.ext_stage.azuread_service_principal.sflz_workload_identity_mta
}
moved {
  from = module.azure[0].module.dataset_x_layer
  to   = module.ext_stage_privatelink[0].module.ext_stage.module.dataset_x_layer
}
moved {
  from = module.azure[0].module.dataset_x_layer_azure
  to   = module.ext_stage_privatelink[0].module.ext_stage.module.dataset_x_layer_azure
}
moved {
  from = module.azure[0].module.layer_azure_x_dataset_role
  to   = module.ext_stage_privatelink[0].module.ext_stage.module.layer_azure_x_dataset_role
}
moved {
  from = module.azure[0].azurerm_storage_container.layer
  to   = module.ext_stage_privatelink[0].module.ext_stage.azurerm_storage_container.layer
}
moved {
  from = module.azure[0].azurerm_role_assignment.layer_container_dataset_role
  to   = module.ext_stage_privatelink[0].module.ext_stage.azurerm_role_assignment.layer_container_dataset_role
}
moved {
  from = module.azure[0].snowflake_grant_privileges_to_account_role.sysadmin_storage_integration_usage
  to   = module.ext_stage_privatelink[0].module.ext_stage.snowflake_grant_privileges_to_account_role.sysadmin_storage_integration_usage
}
moved {
  from = module.azure[0].snowflake_grant_privileges_to_account_role.sysadmin_notification_integration_usage[0]
  to   = module.ext_stage_privatelink[0].module.ext_stage.snowflake_grant_privileges_to_account_role.sysadmin_notification_integration_usage[0]
}
moved {
  from = module.azure[0].snowflake_execute.disable_internal_stage_public_access
  to   = module.ext_stage_privatelink[0].snowflake_execute.disable_internal_stage_public_access
}
moved {
  from = module.azure[0].module.pe_internal_stage_blob
  to   = module.ext_stage_privatelink[0].module.pe_internal_stage_blob
}
moved {
  from = module.azure[0].snowflake_execute.sflz_internal_stage_approve_private_link
  to   = module.ext_stage_privatelink[0].snowflake_execute.sflz_internal_stage_approve_private_link
}
moved {
  from = module.azure[0].azurerm_private_endpoint.pe_sflz_pvlinksvc
  to   = module.ext_stage_privatelink[0].azurerm_private_endpoint.pe_sflz_pvlinksvc
}
moved {
  from = module.azure[0].module.sflz_azure_access_token
  to   = module.ext_stage_privatelink[0].module.sflz_azure_access_token
}
moved {
  from = module.azure[0].snowflake_execute.pe_sflz_snowflake_service_approve_private_link
  to   = module.ext_stage_privatelink[0].snowflake_execute.pe_sflz_snowflake_service_approve_private_link
}
moved {
  from = module.azure[0].azurerm_private_dns_a_record.pe_sflz_snowflake_service_dns_a_record
  to   = module.ext_stage_privatelink[0].azurerm_private_dns_a_record.pe_sflz_snowflake_service_dns_a_record
}
moved {
  from = module.azure[0].azurerm_private_dns_cname_record.privatelink_snowflake_svc
  to   = module.ext_stage_privatelink[0].azurerm_private_dns_cname_record.privatelink_snowflake_svc
}
moved {
  from = module.azure[0].azurerm_private_dns_cname_record.privatelink_snowflake_app
  to   = module.ext_stage_privatelink[0].azurerm_private_dns_cname_record.privatelink_snowflake_app
}
moved {
  from = azuread_application.snowflake_entraid_sso_app_privatelink
  to   = azuread_application.snowflake_entraid_sso_app_privatelink[0]
}
moved {
  from = azuread_service_principal.snowflake_entraid_sso_principal_privatelink
  to   = azuread_service_principal.snowflake_entraid_sso_principal_privatelink[0]
}
moved {
  from = azuread_service_principal_token_signing_certificate.snowflake_entraid_sso_cert_privatelink
  to   = azuread_service_principal_token_signing_certificate.snowflake_entraid_sso_cert_privatelink[0]
}
moved {
  from = azuread_app_role_assignment.snowflake_entraid_sso_owner_privatelink
  to   = azuread_app_role_assignment.snowflake_entraid_sso_owner_privatelink[0]
}
moved {
  from = azuread_service_principal_claims_mapping_policy_assignment.snowflake_entraid_sso_issuer_privatelink
  to   = azuread_service_principal_claims_mapping_policy_assignment.snowflake_entraid_sso_issuer_privatelink[0]
}
moved {
  from = snowflake_saml2_integration.snowflake_entraid_sso_integration_privatelink
  to   = snowflake_saml2_integration.snowflake_entraid_sso_integration_privatelink[0]
}

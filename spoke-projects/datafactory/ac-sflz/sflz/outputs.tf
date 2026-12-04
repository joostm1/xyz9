output "landing_zone" {
  sensitive = true
  value = {
    name              = var.account.name
    identifier        = var.account.identifier
    cloud_platform    = var.account.cloud_platform
    organization_name = var.account.organization_name
    account_name      = var.account.account_name
    resource_names    = local.resource_names
    resource_ids      = local.landing_zone.resource_ids
    datasets = {
      for key, rg in azurerm_resource_group.dataset : key => {
        resource_group = {
          id       = rg.id
          name     = rg.name
          location = rg.location
        }
      }
    }
    platform = {
      database   = snowflake_database.platform_db.name
      warehouse  = snowflake_warehouse.platform.name
      adf_role   = snowflake_account_role.platform_adf.name
      subnet_ids = var.account.cloud_platform == "azure" ? data.snowflake_system_get_snowflake_platform_info.platform_info.azure_vnet_subnet_ids : data.snowflake_system_get_snowflake_platform_info.platform_info.aws_vpc_ids
    }
    integrations = local.landing_zone.integrations
    sso = {
      saml_app_id                    = azuread_application.snowflake_entraid_sso_app.client_id
      saml_app_name                  = azuread_application.snowflake_entraid_sso_app.display_name
      saml_app_object_id             = azuread_application.snowflake_entraid_sso_app.object_id
      saml_principal_id              = azuread_service_principal.snowflake_entraid_sso_principal.object_id
      saml_privatelink_app_id        = try(azuread_application.snowflake_entraid_sso_app_privatelink[0].client_id, null)
      saml_privatelink_app_name      = try(azuread_application.snowflake_entraid_sso_app_privatelink[0].display_name, null)
      saml_privatelink_app_object_id = try(azuread_application.snowflake_entraid_sso_app_privatelink[0].object_id, null)
      saml_privatelink_principal_id  = try(azuread_service_principal.snowflake_entraid_sso_principal_privatelink[0].object_id, null)
    }
    scim = {
      scim_integration_name       = snowflake_scim_integration.snowflake_entraid_scim.name
      scim_integration_properties = snowflake_scim_integration.snowflake_entraid_scim.describe_output
      scim_endpoint_id            = local.scim_endpoint_id
      scim_job_id                 = try(azuread_synchronization_job.snowflake_entraid_scim[0].id, null)
      service_user                = local.resource_names.snowflake.scim_service_user
      service_user_login_name     = local.resource_names.snowflake.scim_service_user
      provisioner_role            = local.resource_names.snowflake.scim_provisioner_role
    }
    containers = local.landing_zone.containers
    git_dbt = {
      api_integration = snowflake_execute.git_dbt_api_integration.query_results[0].name
      entra_client_id = azuread_application.git_azdo.client_id
    }
    openflow = length(snowflake_openflow_runtime.sharepoint) == 0 ? null : {
      admin_role = one(snowflake_account_role.openflow_admin[*].name)
      deployment = one(snowflake_openflow_deployment_snowflake_managed.openflow[*].name)
      runtimes = {
        for key, runtime in snowflake_openflow_runtime.sharepoint : key => {
          name            = runtime.name
          runtime_url     = try(runtime.describe_output[0].server_url, null)
          execute_as_role = snowflake_account_role.openflow_execute_as[key].name
          client_id       = azuread_application.openflow_sharepoint[key].client_id
        }
      }
    }
  }
}

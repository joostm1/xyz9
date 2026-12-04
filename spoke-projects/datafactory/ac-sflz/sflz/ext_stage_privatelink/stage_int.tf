# private connectivity into Snowflake: internal stage + Snowflake service PE and DNS
# hosts and ids are SYSTEM$GET_PRIVATELINK_CONFIG from ab-sfbootstrap `snowflake_execute.privatelink_config`
# disable public access on internal stage storage account, might collide with dbt [cloud] at some point
resource "snowflake_execute" "disable_internal_stage_public_access" {
  execute  = <<-EOT
    SELECT SYSTEM$BLOCK_INTERNAL_STAGES_PUBLIC_ACCESS()
  EOT
  revert   = <<-EOT
    SELECT SYSTEM$UNBLOCK_INTERNAL_STAGES_PUBLIC_ACCESS()
  EOT
  provider = snowflake.accountadmin
}
# --- internal stage PE in our VNet (approve at snowflake's end) ---
module "pe_internal_stage_blob" {
  source                      = "../../../../../catalog/terraform/modules/az/private_endpoint"
  private_connection_resource = local.privatelink["privatelink-internal-stage"]
  location                    = module.ext_stage.resource_group.location
  name                        = local.resource_names.az.int_stage_pe_blob
  resource_group_name         = module.ext_stage.resource_group.name
  sub_resources               = ["blob"]
  subnet_id                   = local.config.projects.azhubs.spoke.vnet.vn1.subnets.sn1.id
  dnszoneresourcegroup_id     = local.private_dns_rg_id
  is_manual_connection        = true
}
resource "snowflake_execute" "sflz_internal_stage_approve_private_link" {
  execute  = "SELECT SYSTEM$AUTHORIZE_STAGE_PRIVATELINK_ACCESS('${module.pe_internal_stage_blob.id}');"
  revert   = "SELECT SYSTEM$REVOKE_STAGE_PRIVATELINK_ACCESS('${module.pe_internal_stage_blob.id}');"
  provider = snowflake.accountadmin
}
# --- Snowflake service PE in our VNet (approve at snowflake's end) ---
resource "azurerm_private_endpoint" "pe_sflz_pvlinksvc" {
  name                          = local.resource_names.az.sf_pvlinksvc_pe
  location                      = module.ext_stage.resource_group.location
  resource_group_name           = module.ext_stage.resource_group.name
  subnet_id                     = local.config.projects.azhubs.spoke.vnet.vn1.subnets.sn1.id
  custom_network_interface_name = "${local.resource_names.az.sf_pvlinksvc_pe}-nic"
  private_service_connection {
    name                              = "${local.resource_names.az.sf_pvlinksvc_pe}-psc"
    private_connection_resource_alias = local.privatelink["privatelink-pls-id"]
    is_manual_connection              = true
    request_message                   = "Please approve this private link connection."
  }
  private_dns_zone_group {
    name                 = "${local.resource_names.az.sf_pvlinksvc_pe}-pdnszg"
    private_dns_zone_ids = ["${local.private_dns_rg_id}/providers/Microsoft.Network/privateDnsZones/privatelink.snowflakecomputing.com"]
  }
}
# get an access token for the snowflake private link approval call
module "sflz_azure_access_token" {
  source     = "../../../../../catalog/terraform/modules/entra/acquire_token_for_client"
  tenant_id  = var.tenant_id
  client_id  = local.config.projects.azhubs.client.application.client_id
  p12_bundle = var.client_p12
  scopes     = ["https://management.azure.com/.default"]
}
resource "snowflake_execute" "pe_sflz_snowflake_service_approve_private_link" {
  execute  = "SELECT SYSTEM$AUTHORIZE_PRIVATELINK('${azurerm_private_endpoint.pe_sflz_pvlinksvc.id}','${module.sflz_azure_access_token.access_token}');"
  revert   = "SELECT 1" # accessToken expires and is not refreshed at "revert" time
  provider = snowflake.accountadmin
  lifecycle {
    ignore_changes = [execute] # token is ephemeral; don't trigger updates when it expires
  }
}


# private connectivity into Snowflake: internal stage + Snowflake service PE and DNS
# hosts and ids are SYSTEM$GET_PRIVATELINK_CONFIG from ab-sfbootstrap `snowflake_execute.privatelink_config`
# disable public access on internal stage storage account, might collide with dbt [cloud] at some point
resource "snowflake_execute" "disable_internal_stage_public_access" {
  count    = var.use_privatelink ? 1 : 0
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
  count                       = var.use_privatelink ? 1 : 0
  source                      = "../../../../../catalog/terraform/modules/az/private_endpoint"
  private_connection_resource = try(local.privatelink["privatelink-internal-stage"], "unused")
  location                    = local.config.projects.azhubs.spoke.rg.location
  name                        = local.resource_names.az.int_stage_pe_blob
  resource_group_name         = local.config.projects.azhubs.spoke.rg.name
  sub_resources               = ["blob"]
  subnet_id                   = local.config.projects.azhubs.spoke.vnet.vn1.subnets.sn1.id
  dnszoneresourcegroup_id     = local.private_dns_rg_id
  is_manual_connection        = true
}
resource "snowflake_execute" "sflz_internal_stage_approve_private_link" {
  count    = var.use_privatelink ? 1 : 0
  execute  = "SELECT SYSTEM$AUTHORIZE_STAGE_PRIVATELINK_ACCESS('${coalesce(one(module.pe_internal_stage_blob[*].id), "unused")}');"
  revert   = "SELECT SYSTEM$REVOKE_STAGE_PRIVATELINK_ACCESS('${coalesce(one(module.pe_internal_stage_blob[*].id), "unused")}');"
  provider = snowflake.accountadmin
}
# --- Snowflake service PE in our VNet (approve at snowflake's end) ---
resource "azurerm_private_endpoint" "pe_sflz_pvlinksvc" {
  count                         = var.use_privatelink ? 1 : 0
  name                          = local.resource_names.az.sf_pvlinksvc_pe
  location                      = local.config.projects.azhubs.spoke.rg.location
  resource_group_name           = local.config.projects.azhubs.spoke.rg.name
  subnet_id                     = local.config.projects.azhubs.spoke.vnet.vn1.subnets.sn1.id
  custom_network_interface_name = "${local.resource_names.az.sf_pvlinksvc_pe}-nic"
  private_service_connection {
    name                              = "${local.resource_names.az.sf_pvlinksvc_pe}-psc"
    private_connection_resource_alias = try(local.privatelink["privatelink-pls-id"], "unused")
    is_manual_connection              = true
    request_message                   = "Please approve this private link connection."
  }
  private_dns_zone_group {
    name                 = "${local.resource_names.az.sf_pvlinksvc_pe}-pdnszg"
    private_dns_zone_ids = ["${local.private_dns_rg_id}/providers/Microsoft.Network/privateDnsZones/${local.privatelink_account_zone}"]
  }
}
# get an access token for the snowflake private link approval call
module "sflz_azure_access_token" {
  count      = var.use_privatelink ? 1 : 0
  source     = "../../../../../catalog/terraform/modules/entra/acquire_token_for_client"
  tenant_id  = var.tenant_id
  client_id  = local.config.projects.azhubs.client.application.client_id
  p12_bundle = var.client_p12
  scopes     = ["https://management.azure.com/.default"]
}
resource "snowflake_execute" "pe_sflz_snowflake_service_approve_private_link" {
  count    = var.use_privatelink ? 1 : 0
  execute  = "SELECT SYSTEM$AUTHORIZE_PRIVATELINK('${coalesce(one(azurerm_private_endpoint.pe_sflz_pvlinksvc[*].id), "unused")}','${coalesce(one(module.sflz_azure_access_token[*].access_token), "unused")}');"
  revert   = "SELECT 1" # accessToken expires and is not refreshed at "revert" time
  provider = snowflake.accountadmin
  lifecycle {
    ignore_changes = [execute] # token is ephemeral; don't trigger updates when it expires
  }
}
# A record for `privatelink-account-url`, for example `tiuxnzv-jq19023.privatelink.snowflakecomputing.com`, at the Snowflake service private endpoint
resource "azurerm_private_dns_a_record" "pe_sflz_snowflake_service_dns_a_record" {
  count               = var.use_privatelink ? 1 : 0
  name                = local.privatelink_account_record_name
  private_dns_zone_id = "${local.private_dns_rg_id}/providers/Microsoft.Network/privateDnsZones/${local.privatelink_account_zone}"
  ttl                 = 300
  records             = azurerm_private_endpoint.pe_sflz_pvlinksvc[*].private_service_connection[0].private_ip_address
}
# CNAME every `privatelink_config` name except the account A record to `pe_sflz_snowflake_service_dns_a_record`
resource "azurerm_private_dns_cname_record" "privatelink_dns" {
  for_each            = local.privatelink_cname_records
  name                = each.value.name
  private_dns_zone_id = "${local.private_dns_rg_id}/providers/Microsoft.Network/privateDnsZones/${each.value.zone}"
  ttl                 = 300
  record              = coalesce(one(azurerm_private_dns_a_record.pe_sflz_snowflake_service_dns_a_record[*].fqdn), "unused")
}
# Spoke private endpoint `pe-ext-stage-blob-<account>` for the external stage account, so `privatelink.blob.core.windows.net` resolves it inside the hub DNS zone
module "pe_ext_stage_blob" {
  count                       = var.use_privatelink ? 1 : 0
  source                      = "../../../../../catalog/terraform/modules/az/private_endpoint"
  name                        = local.resource_names.az.ext_stage_pe_blob
  location                    = local.config.projects.azhubs.spoke.rg.location
  resource_group_name         = local.config.projects.azhubs.spoke.rg.name
  subnet_id                   = local.config.projects.azhubs.spoke.vnet.vn1.subnets.sn1.id
  sub_resources               = ["blob"]
  private_connection_resource = azurerm_storage_account.sflz_external_stage.id
  dnszoneresourcegroup_id     = local.private_dns_rg_id
}

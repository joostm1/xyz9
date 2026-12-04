module "ext_stage" {
  source          = "../ext_stage"
  config          = var.config
  project         = var.project
  tenant_id       = var.tenant_id
  entra_groups    = var.entra_groups
  resource_names  = var.resource_names
  use_privatelink = true
  providers = {
    snowflake.accountadmin = snowflake.accountadmin
  }
}
# A record for `privatelink-account-url`, for example `tiuxnzv-jq19023.privatelink.snowflakecomputing.com`, at the Snowflake service private endpoint
resource "azurerm_private_dns_a_record" "pe_sflz_snowflake_service_dns_a_record" {
  name                = replace(local.privatelink["privatelink-account-url"], ".${local.resource_names.snowflake.service_urls.private.svc}", "")
  private_dns_zone_id = "${local.private_dns_rg_id}/providers/Microsoft.Network/privateDnsZones/${local.resource_names.snowflake.service_urls.private.svc}"
  ttl                 = 300
  records             = [azurerm_private_endpoint.pe_sflz_pvlinksvc.private_service_connection[0].private_ip_address]
}
# CNAME every `privatelink_config` name except the account A record to `pe_sflz_snowflake_service_dns_a_record`
resource "azurerm_private_dns_cname_record" "privatelink_dns" {
  for_each = merge([
    for zone, names in local.privatelink_config : {
      for name in names : "${zone}/${name}" => {
        zone = zone
        name = name
      }
      if zone != local.resource_names.snowflake.service_urls.private.svc || name != azurerm_private_dns_a_record.pe_sflz_snowflake_service_dns_a_record.name
    }
  ]...)
  name                = each.value.name
  private_dns_zone_id = "${local.private_dns_rg_id}/providers/Microsoft.Network/privateDnsZones/${each.value.zone}"
  ttl                 = 300
  record              = azurerm_private_dns_a_record.pe_sflz_snowflake_service_dns_a_record.fqdn
}

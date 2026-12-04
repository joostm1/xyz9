# Keep existing external-stage state when the privatelink and public wrappers fold into `module.ext_stage`.
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].module.ext_stage
  to   = module.sflz_az1.module.ext_stage
}
moved {
  from = module.sflz_aw1.module.ext_stage_public[0].module.ext_stage
  to   = module.sflz_aw1.module.ext_stage
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].azurerm_private_dns_a_record.pe_sflz_snowflake_service_dns_a_record
  to   = module.sflz_az1.module.ext_stage.azurerm_private_dns_a_record.pe_sflz_snowflake_service_dns_a_record[0]
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].azurerm_private_dns_cname_record.privatelink_dns
  to   = module.sflz_az1.module.ext_stage.azurerm_private_dns_cname_record.privatelink_dns
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].azurerm_private_endpoint.pe_sflz_pvlinksvc
  to   = module.sflz_az1.module.ext_stage.azurerm_private_endpoint.pe_sflz_pvlinksvc[0]
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].snowflake_execute.disable_internal_stage_public_access
  to   = module.sflz_az1.module.ext_stage.snowflake_execute.disable_internal_stage_public_access[0]
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].snowflake_execute.sflz_internal_stage_approve_private_link
  to   = module.sflz_az1.module.ext_stage.snowflake_execute.sflz_internal_stage_approve_private_link[0]
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].snowflake_execute.pe_sflz_snowflake_service_approve_private_link
  to   = module.sflz_az1.module.ext_stage.snowflake_execute.pe_sflz_snowflake_service_approve_private_link[0]
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].module.pe_ext_stage_blob
  to   = module.sflz_az1.module.ext_stage.module.pe_ext_stage_blob[0]
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].module.pe_internal_stage_blob
  to   = module.sflz_az1.module.ext_stage.module.pe_internal_stage_blob[0]
}
moved {
  from = module.sflz_az1.module.ext_stage_privatelink[0].module.sflz_azure_access_token
  to   = module.sflz_az1.module.ext_stage.module.sflz_azure_access_token[0]
}

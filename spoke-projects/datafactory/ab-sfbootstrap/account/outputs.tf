output "provisioner_user" {
  value = snowflake_service_user.provisioner.name
}
output "scim_user" {
  value = snowflake_service_user.scim.name
}
output "scim_role" {
  value = snowflake_account_role.scim_provisioner.name
}
output "scim_token" {
  value     = snowflake_user_programmatic_access_token.scim.token
  sensitive = true
}
locals {
  # SYSTEM$GET_PRIVATELINK_CONFIG keys, including ids that are not DNS names.
  privatelink = {
    for row in snowflake_execute.privatelink_config.query_results : row.key => trimspace(row.value)
  }
  # Drop the scheme so `https://<name>.privatelink.snowflake…` splits the same way as a bare host.
  privatelink_hosts = [
    for host in values(local.privatelink) : trimsuffix(replace(replace(host, "https://", ""), "http://", ""), ".")
    if strcontains(host, ".privatelink.snowflake")
  ]
  # "<name>.privatelink.snowflake…" → zone `privatelink.snowflake…`, record name `<name>`.
  privatelink_dns_records = [
    for host in local.privatelink_hosts : {
      name = split(".privatelink.snowflake", host)[0]
      zone = "privatelink.snowflake${split(".privatelink.snowflake", host)[1]}"
    }
  ]
}
output "privatelink" {
  value = local.privatelink
  precondition {
    condition     = length(snowflake_execute.privatelink_config.query_results) > 0
    error_message = "SYSTEM$GET_PRIVATELINK_CONFIG returned no rows. A failed snowflake_execute query leaves query_results empty."
  }
}
output "privatelink_config" {
  value = {
    for zone in distinct([for record in local.privatelink_dns_records : record.zone]) :
    zone => sort(tolist(toset([for record in local.privatelink_dns_records : record.name if record.zone == zone])))
  }
}

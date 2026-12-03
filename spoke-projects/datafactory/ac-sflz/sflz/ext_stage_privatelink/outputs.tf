output "resource_ids" {
  value = merge(module.ext_stage.resource_ids, {
    int_stage = local.privatelink["privatelink-internal-stage"]
  })
}
output "integrations" {
  value = module.ext_stage.integrations
}
output "containers" {
  value = module.ext_stage.containers
}

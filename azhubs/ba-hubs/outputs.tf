output "config" {
  value = merge(local.config, {
    roots = merge(try(local.config.roots, {}), {
      (var.state_key) = {
        hubs = {
          for loc in keys(local.config.hubs) :
          loc => module.datacenter_hub[loc].config
        }
        # Private addresses of every hub NVA, for office DNS
        dns_servers = {
          ipv4 = [for loc in sort(keys(local.config.hubs)) : module.datacenter_hub[loc].config.nva.addresses.private.ipv4]
          ipv6 = [for loc in sort(keys(local.config.hubs)) : module.datacenter_hub[loc].config.nva.addresses.private.ipv6]
        }
        mesh_members = module.mesh_members.members
      }
    })
  })
}

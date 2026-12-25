resource "azapi_data_plane_resource" "this" {
  name      = var.name
  parent_id = local.vault_host
  type      = var.resource_types.keyvault_vaults_keys
  body = merge(
    {
      kty = var.type
    },
    var.curve == null ? {} : { crv = var.curve },
    var.size == null ? {} : { key_size = var.size },
    length(var.opts) == 0 ? {} : { key_ops = var.opts },
    length(local.attributes) == 0 ? {} : { attributes = local.attributes },
    var.tags == null ? {} : { tags = var.tags },
    var.release_policy == null ? {} : {
      release_policy = {
        data      = local.release_policy_data
        immutable = var.release_policy.immutable
      }
    }
  )
  # Azure cannot change these on an existing key.
  replace_triggers_external_values = {
    curve                    = var.curve
    release_policy_data      = local.release_policy_data
    release_policy_immutable = try(var.release_policy.immutable, null)
    size                     = var.size
    type                     = var.type
  }
  response_export_values = ["key"]
  retry                  = var.retry

  dynamic "timeouts" {
    for_each = var.timeouts == null ? [] : [var.timeouts]

    content {
      create = timeouts.value.create
      delete = timeouts.value.delete
      read   = timeouts.value.read
      update = timeouts.value.update
    }
  }
}

# `azapi_data_plane_resource` cannot take over the state of the AzureRM resource (Azure/terraform-provider-azapi#1267).
# The old resource is dropped from the state without being deleted. Import the existing key before applying.
removed {
  from = azurerm_key_vault_key.this

  lifecycle {
    destroy = false
  }
}

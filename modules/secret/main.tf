resource "azapi_data_plane_resource" "this" {
  name      = var.name
  parent_id = local.vault_host
  type      = var.resource_types.keyvault_vaults_secrets
  body = merge(
    local.settings,
    var.value == null ? {} : { value = var.value }
  )
  response_export_values = ["id"]
  retry                  = var.retry
  sensitive_body         = var.value_wo == null ? null : { value = var.value_wo }
  # Every update is a PUT that needs the value. The version therefore also follows the other settings, so
  # that a change to them sends the write-only value again.
  sensitive_body_version = var.value_wo_version == null ? null : {
    value = "${var.value_wo_version}-${sha256(jsonencode(local.settings))}"
  }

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
# The old resource is dropped from the state without being deleted. Import the existing secret before applying.
removed {
  from = azurerm_key_vault_secret.this

  lifecycle {
    destroy = false
  }
}

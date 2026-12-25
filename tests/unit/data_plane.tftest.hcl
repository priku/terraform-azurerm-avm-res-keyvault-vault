mock_provider "azapi" {
  mock_resource "azapi_data_plane_resource" {
    defaults = {
      output = {
        id  = "https://test.vault.azure.net/secrets/app/22222222222222222222222222222222"
        key = { kid = "https://test.vault.azure.net/keys/app/11111111111111111111111111111111" }
      }
    }
  }
}
mock_provider "random" {}
mock_provider "time" {}

variables {
  enable_telemetry      = false
  key_vault_resource_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test/providers/Microsoft.KeyVault/vaults/test"
  location              = "eastus"
  name                  = "app"
}

run "secret_body" {
  command = plan

  module {
    source = "./modules/secret"
  }

  variables {
    content_type    = "text/plain"
    expiration_date = "2030-01-01T00:00:00Z"
    tags            = { env = "test" }
    value           = "value"
  }

  assert {
    condition     = azapi_data_plane_resource.this.parent_id == "test.vault.azure.net"
    error_message = "The host must come from the vault's name, so that it is known while the vault changes."
  }
  assert {
    condition     = azapi_data_plane_resource.this.body.value == "value" && azapi_data_plane_resource.this.body.contentType == "text/plain" && azapi_data_plane_resource.this.body.attributes.exp == 1893456000
    error_message = "The value, content type and expiry must reach the body."
  }
}

run "secret_write_only" {
  command = apply

  module {
    source = "./modules/secret"
  }

  variables {
    value_wo         = "write-only"
    value_wo_version = 1
  }

  assert {
    condition     = !can(azapi_data_plane_resource.this.body.value)
    error_message = "A write-only value must not be in the body, because the state stores the body."
  }
  assert {
    condition     = azapi_data_plane_resource.this.sensitive_body_version.value == "1-${sha256(jsonencode({}))}"
    error_message = "The version of the write-only value must be tracked."
  }
  assert {
    condition     = output.resource_id == "${var.key_vault_resource_id}/secrets/app/versions/22222222222222222222222222222222" && output.versionless_id == "https://test.vault.azure.net/secrets/app"
    error_message = "The IDs must keep the form that the AzureRM resource returned."
  }
}

run "secret_write_only_resent_when_settings_change" {
  command = plan

  module {
    source = "./modules/secret"
  }

  variables {
    tags             = { env = "test" }
    value_wo         = "write-only"
    value_wo_version = 1
  }

  assert {
    condition     = azapi_data_plane_resource.this.sensitive_body_version.value != "1-${sha256(jsonencode({}))}"
    error_message = "Every update is a PUT that needs the value, so a tag change must send it again."
  }
}

run "key_body" {
  command = plan

  module {
    source = "./modules/key"
  }

  variables {
    not_before_date = "2030-01-01T00:00:00Z"
    opts            = ["wrapKey", "unwrapKey"]
    size            = 3072
    type            = "RSA"
  }

  assert {
    condition     = azapi_data_plane_resource.this.parent_id == "test.vault.azure.net"
    error_message = "The host must come from the vault's name. An unknown host would plan the replacement of the key."
  }
  assert {
    condition     = azapi_data_plane_resource.this.body.kty == "RSA" && azapi_data_plane_resource.this.body.key_size == 3072 && length(azapi_data_plane_resource.this.body.key_ops) == 2 && azapi_data_plane_resource.this.body.attributes.nbf == 1893456000
    error_message = "The key settings must reach the body."
  }
}

run "key_rotation_policy_rejected" {
  command = plan

  variables {
    keys = {
      rotated = {
        name            = "rotated"
        key_type        = "RSA"
        key_size        = 2048
        rotation_policy = { expire_after = "P90D" }
      }
    }
    parent_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/test"
    tenant_id = "00000000-0000-0000-0000-000000000000"
  }

  expect_failures = [var.keys]
}

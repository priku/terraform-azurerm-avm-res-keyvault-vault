locals {
  attributes = merge(
    var.expiration_date == null ? {} : { exp = provider::time::rfc3339_parse(var.expiration_date).unix },
    var.not_before_date == null ? {} : { nbf = provider::time::rfc3339_parse(var.not_before_date).unix },
    # Azure accepts a release policy only on an exportable key.
    var.release_policy == null ? {} : { exportable = true }
  )
  key_vault               = provider::azapi::parse_resource_id("Microsoft.KeyVault/vaults", var.key_vault_resource_id)
  resource_versionless_id = "${var.key_vault_resource_id}/keys/${var.name}"
  # Role names are matched case-insensitively, as the AzureRM provider matched them.
  role_definition_ids_by_name = length(var.role_assignments) > 0 ? {
    for definition in data.azapi_resource_list.role_definitions[0].output.results : lower(definition.role_name) => definition.id...
  } : {}
  role_definition_resource_substring = "/providers/microsoft.authorization/roledefinitions/"
  role_assignments = {
    for key, assignment in var.role_assignments : key => merge(assignment, {
      # The AzureRM provider sent this principal type when the flag was set, which skips the Entra ID
      # existence check that fails for newly created service principals.
      principal_type = assignment.principal_type == null && assignment.skip_service_principal_aad_check ? "ServicePrincipal" : assignment.principal_type
      # Names resolve to IDs. Tenant-level IDs are qualified with the subscription, which is the form
      # Azure returns, so that the configuration and the deployed assignment compare equal.
      role_definition_id_or_name = (
        !strcontains(lower(assignment.role_definition_id_or_name), local.role_definition_resource_substring) ? try(local.role_definition_ids_by_name[lower(assignment.role_definition_id_or_name)][0], assignment.role_definition_id_or_name) :
        startswith(lower(assignment.role_definition_id_or_name), "/providers/") ? "/subscriptions/${local.key_vault.subscription_id}${assignment.role_definition_id_or_name}" :
        assignment.role_definition_id_or_name
      )
    })
  }
  # The API takes the policy as base64url without padding.
  release_policy_data = var.release_policy == null ? null : replace(replace(replace(base64encode(var.release_policy.json), "+", "-"), "/", "_"), "=", "")
  # The data plane host is built from the vault's name. The URI that Azure returns is unknown while the vault
  # has a planned change, and an unknown parent would plan the replacement of the key.
  vault_host = "${local.key_vault.name}.${var.key_vault_dns_suffix}"
  version    = element(split("/", azapi_data_plane_resource.this.output.key.kid), -1)
}

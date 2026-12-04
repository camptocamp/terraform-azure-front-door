# endpoints / origin groups / origins / routes

# Single shared edge hostname for the whole profile.
resource "azurerm_cdn_frontdoor_endpoint" "this" {
  name                     = "default"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
}

resource "azurerm_cdn_frontdoor_origin_group" "this" {
  for_each = var.sites

  name                     = each.key
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
  session_affinity_enabled = each.value.session_affinity_enabled

  load_balancing {
    sample_size                        = each.value.load_balancing.sample_size
    successful_samples_required        = each.value.load_balancing.successful_samples_required
    additional_latency_in_milliseconds = each.value.load_balancing.additional_latency_in_milliseconds
  }

  health_probe {
    interval_in_seconds = each.value.health_probe.interval_in_seconds
    path                = each.value.health_probe.path
    protocol            = each.value.health_probe.protocol
    request_type        = each.value.health_probe.request_type
  }
}

resource "azurerm_cdn_frontdoor_origin" "this" {
  for_each = local.origins

  name                          = "${each.value.site}-${each.value.key}"
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.this[each.value.site].id

  enabled                        = each.value.origin.enabled
  host_name                      = each.value.origin.host
  http_port                      = each.value.origin.http_port
  https_port                     = each.value.origin.https_port
  origin_host_header             = each.value.origin.host_header == "" ? null : each.value.origin.host_header
  priority                       = each.value.origin.priority
  weight                         = each.value.origin.weight
  certificate_name_check_enabled = each.value.origin.certificate_name_check_enabled
}

resource "azurerm_cdn_frontdoor_route" "this" {
  for_each = var.sites

  name                            = each.key
  cdn_frontdoor_endpoint_id       = azurerm_cdn_frontdoor_endpoint.this.id
  cdn_frontdoor_origin_group_id   = azurerm_cdn_frontdoor_origin_group.this[each.key].id
  cdn_frontdoor_origin_ids        = [for k, o in local.origins : azurerm_cdn_frontdoor_origin.this[k].id if o.site == each.key]
  cdn_frontdoor_custom_domain_ids = [for d in each.value.domains : azurerm_cdn_frontdoor_custom_domain.this[d].id]
  cdn_frontdoor_rule_set_ids = compact([
    try(azurerm_cdn_frontdoor_rule_set.cors[each.key].id, null),
    try(azurerm_cdn_frontdoor_rule_set.redirect[each.key].id, null),
  ])

  supported_protocols    = each.value.supported_protocols
  patterns_to_match      = each.value.patterns_to_match
  forwarding_protocol    = each.value.forwarding_protocol
  https_redirect_enabled = each.value.https_redirect_enabled
}
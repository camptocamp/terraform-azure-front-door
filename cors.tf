# CORS: one rule set per site that declares a `cors` block, scoped to that site's route.

resource "azurerm_cdn_frontdoor_rule_set" "cors" {
  for_each = local.cors_sites

  name                     = "${each.key}-cors"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
}

resource "azurerm_cdn_frontdoor_rule" "cors" {
  for_each = local.cors_rules

  name                      = "cors-${each.value.index}"
  cdn_frontdoor_rule_set_id = azurerm_cdn_frontdoor_rule_set.cors[each.value.site].id
  order                     = 100 + each.value.index * 10
  behavior_on_match         = "Continue"

  conditions {
    request_header_condition {
      header_name  = "Origin"
      operator     = "Equal"
      match_values = [each.value.origin]
    }
  }

  actions {
    response_header_action {
      header_name   = "Access-Control-Allow-Origin"
      header_action = "Overwrite"
      value         = each.value.origin
    }
  }
}
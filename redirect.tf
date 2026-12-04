# URL redirection: one rule set per site that declares `redirects`, scoped to that site's route.

resource "azurerm_cdn_frontdoor_rule_set" "redirect" {
  for_each = local.redirect_sites

  name                     = "${each.key}-redirects"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
}

resource "azurerm_cdn_frontdoor_rule" "redirect" {
  for_each = local.redirect_rules

  name                      = each.value.key
  cdn_frontdoor_rule_set_id = azurerm_cdn_frontdoor_rule_set.redirect[each.value.site].id
  order                     = each.value.index + 1
  behavior_on_match         = "Continue"

  conditions {
    host_name_condition {
      operator     = "Equal"
      match_values = [each.value.rule.source_host]
    }
  }

  actions {
    url_redirect_action {
      redirect_type        = each.value.rule.redirect_type
      destination_hostname = each.value.rule.destination_host
      redirect_protocol    = "Https"
      destination_path     = each.value.rule.preserve_path ? "" : "/"
      query_string         = each.value.rule.preserve_query ? "" : ""
      destination_fragment = ""
    }
  }
}
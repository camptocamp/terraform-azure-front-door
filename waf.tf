# WAF: per site that declares a `waf` block. Supports either an external (BYO)
# policy via `waf.policy_name`, or a module-managed policy (inline config).

# external (bring-your-own) firewall policies
data "azurerm_cdn_frontdoor_firewall_policy" "external" {
  for_each = local.external_waf_sites

  name                = each.value.waf.policy_name
  resource_group_name = azurerm_resource_group.this.name
}

# module-managed firewall policies
resource "azurerm_cdn_frontdoor_firewall_policy" "this" {
  for_each = local.inline_waf_sites

  name                = each.key
  resource_group_name = azurerm_resource_group.this.name
  sku_name            = azurerm_cdn_frontdoor_profile.this.sku_name
  mode                = each.value.waf.mode

  # Geo-filtering: block countries not in allowed_countries
  dynamic "custom_rule" {
    for_each = length(each.value.waf.allowed_countries) > 0 ? [1] : []
    content {
      name     = "AllowedCountries"
      priority = 100
      type     = "MatchRule"
      action   = "Block"

      match_condition {
        match_variable     = "RemoteAddr"
        operator           = "GeoMatch"
        negation_condition = true
        match_values       = each.value.waf.allowed_countries
      }
    }
  }

  dynamic "custom_rule" {
    for_each = each.value.waf.custom_rules
    content {
      name     = custom_rule.key
      priority = custom_rule.value.priority
      type     = "MatchRule"
      action   = custom_rule.value.action

      match_condition {
        match_variable = custom_rule.value.match_variable
        operator       = custom_rule.value.operator
        match_values   = custom_rule.value.match_values
      }
    }
  }

  dynamic "managed_rule" {
    for_each = each.value.waf.managed_rules
    content {
      type    = managed_rule.value.type
      version = managed_rule.value.version
      action  = managed_rule.value.action
    }
  }
}

# security policies attaching each site's WAF policy to its domains
resource "azurerm_cdn_frontdoor_security_policy" "this" {
  for_each = local.waf_sites

  name                     = "${each.key}-security-policy"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id

  security_policies {
    firewall {
      cdn_frontdoor_firewall_policy_id = each.value.waf.policy_name == null ? azurerm_cdn_frontdoor_firewall_policy.this[each.key].id : data.azurerm_cdn_frontdoor_firewall_policy.external[each.key].id

      association {
        patterns_to_match = ["/*"]

        dynamic "domain" {
          for_each = each.value.domains
          content {
            cdn_frontdoor_domain_id = azurerm_cdn_frontdoor_custom_domain.this[domain.value].id
          }
        }
      }
    }
  }
}
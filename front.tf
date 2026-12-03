# afd

resource "azurerm_resource_group" "this" {
  name     = var.resource_group_name
  location = var.resource_group_location
}

resource "azurerm_cdn_frontdoor_profile" "this" {
  name                = var.front_door_profile_name
  resource_group_name = azurerm_resource_group.this.name
  sku_name            = var.front_door_sku_name
}

# domains (certificate config only; routing lives in var.sites)
resource "azurerm_cdn_frontdoor_custom_domain" "this" {
  for_each = var.domains

  name                     = replace(each.key, ".", "-")
  host_name                = each.key
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id

  tls {
    certificate_type = each.value.cert_type
  }
}
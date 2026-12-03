output "front_door_endpoint_host_name" {
  description = "The host name of the Front Door endpoint (shared by all sites)."
  value       = azurerm_cdn_frontdoor_endpoint.this.host_name
}

output "customer_txt_token_for_domain_validation" {
  description = "TXT token values for domain validation, keyed by domain."
  value       = { for k in local.camptocamp_cloud_cannonical_names : k => azurerm_cdn_frontdoor_custom_domain.this[k].validation_token }
}

output "customer_txt_token_expiration_date_domain_validation" {
  description = "Expiration dates for domain validation tokens, keyed by domain."
  value       = { for k in local.camptocamp_cloud_cannonical_names : k => azurerm_cdn_frontdoor_custom_domain.this[k].expiration_date }
}

output "frontdoor_profile_id" {
  description = "The ID of the Front Door profile."
  value       = azurerm_cdn_frontdoor_profile.this.id
}

output "frontdoor_resource_group_name" {
  description = "The name of the resource group containing the Front Door profile."
  value       = azurerm_resource_group.this.name
}

output "waf_policy_ids" {
  description = "IDs of the module-managed WAF policies, keyed by site."
  value       = { for k, v in azurerm_cdn_frontdoor_firewall_policy.this : k => v.id }
}

output "waf_security_policy_ids" {
  description = "IDs of the security policies attaching WAF policies to domains, keyed by site."
  value       = { for k, v in azurerm_cdn_frontdoor_security_policy.this : k => v.id }
}
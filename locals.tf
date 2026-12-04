locals {
  # Domains actually referenced by at least one site (i.e. "assigned").
  routed_domains = toset(flatten([for s in var.sites : s.domains]))

  # Canonical domains to create CNAME/TXT records for: routed AND under dns_zone_name.
  camptocamp_cloud_cannonical_names = {
    for k in var.domains : k => k
    if contains(local.routed_domains, k)
    && var.dns_zone_name != null
    && endswith(k, var.dns_zone_name)
  }

  # Sites that have CORS / redirect / WAF configured.
  cors_sites = {
    for k, v in var.sites : k => v
    if v.cors != null && length(v.cors.allowed_origins) > 0
  }

  redirect_sites = {
    for k, v in var.sites : k => v
    if v.redirects != null && length(v.redirects) > 0
  }

  waf_sites = {
    for k, v in var.sites : k => v if v.waf != null
  }

  inline_waf_sites = {
    for k, v in local.waf_sites : k => v if v.waf.policy_name == null
  }

  external_waf_sites = {
    for k, v in local.waf_sites : k => v if v.waf.policy_name != null
  }

  # Flattened origins: "<site>/<origin>" => { site, key, origin }
  origins = merge([
    for site_key, site in var.sites : {
      for origin_key, origin in site.origins :
      "${site_key}/${origin_key}" => {
        site   = site_key
        key    = origin_key
        origin = origin
      }
    }
  ]...)

  # Flattened CORS rules: "<site>/<index>" => { site, index, origin }
  cors_rules = merge([
    for site_key, site in local.cors_sites : {
      for i, origin in site.cors.allowed_origins :
      "${site_key}/${i}" => {
        site   = site_key
        index  = i
        origin = origin
      }
    }
  ]...)

  # Flattened redirect rules: "<site>/<rule_key>" => { site, key, index, rule }
  redirect_rules = merge([
    for site_key, site in local.redirect_sites : {
      for i, rule_key in keys(site.redirects) :
      "${site_key}/${rule_key}" => {
        site  = site_key
        key   = rule_key
        index = i
        rule  = site.redirects[rule_key]
      }
    }
  ]...)
}
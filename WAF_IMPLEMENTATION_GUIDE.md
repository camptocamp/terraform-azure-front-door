# WAF Implementation Guide

WAF is configured **per site** via the `waf` block. A site's WAF policy is attached only to that site's domains.

```hcl
sites = {
  shop = {
    domains = ["shop.example.com"]

    origins = {
      primary = { host = "backend.internal.example.com" }
    }

    waf = {
      mode              = "Prevention"                 # default: Detection
      allowed_countries = ["FR", "CH", "DE", "ZZ"]     # blocks all other countries (ZZ = unknown)

      # optional
      custom_rules = {
        BlockAdmin = {
          priority       = 200                         # geo rule uses 100
          action         = "Block"
          match_variable = "RequestUri"
          operator       = "Contains"
          match_values   = ["/admin"]
        }
      }

      # optional, Premium SKU only
      managed_rules = [
        { type = "Microsoft_DefaultRuleSet", version = "2.1", action = "Block" },
      ]
    }
  }
}
```

## Two ways to provide a WAF policy

Each site's `waf` block is **either** external (bring-your-own) **or** inline — never both.

### Inline (module-managed)

Omit `policy_name`. The module creates an `azurerm_cdn_frontdoor_firewall_policy`
named after the site key, containing the geo-filter rule, your `custom_rules`, and
your `managed_rules`.

### External (bring-your-own)

Set `policy_name` to the name of an existing firewall policy (in the module's
resource group). The module looks it up via a `data` source and attaches it, but
does not manage it:

```hcl
waf = {
  policy_name = "shopinvaderWAFPolicy"
}
```

## Rules

- **Site keys must be letters and digits only** (the policy resource name derives
  from the site key).
- A domain belongs to exactly one site, and therefore one WAF policy.
- `managed_rules` are **Premium SKU only**.
- The auto geo-filter rule always uses priority 100; start your custom rules at 200.
- Start with `mode = "Detection"`, check the WAF logs for false positives, then
  switch to `Prevention`.
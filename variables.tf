variable "resource_group_name" {
  description = "The name of the resource group."
  type        = string
  default     = "frontdoor-rg"
}

variable "resource_group_location" {
  description = "The location of the resource group."
  type        = string
  default     = "France Central"
}

variable "front_door_sku_name" {
  description = "The SKU name of the Front Door."
  type        = string
  default     = "Premium_AzureFrontDoor"
}

variable "front_door_profile_name" {
  description = "The name of the front door profile."
  type        = string
  default     = "exampledev-afd"
}

variable "dns_zone_name" {
  description = "The name of the DNS zone where canonical CNAMEs are created when domain validation is needed. Set to null to disable DNS zone management."
  type        = string
  default     = null
}

variable "dns_zone_rg_name" {
  description = "The resource group of the DNS zone. Required only if dns_zone_name is set."
  type        = string
  default     = null
}

variable "domains" {
  description = "Custom domains and their certificate configuration. Referenced by name from var.sites."
  type = map(object({
    cert_type = optional(string, "ManagedCertificate") # ManagedCertificate or CustomerCertificate
  }))
  default = {}
}

variable "sites" {
  description = "Routing groups. One entry is one 'site': an AFD route + origin group + its domains, plus optional CORS/redirect/WAF. Site keys must be letters and digits only."
  type = map(object({
    domains                = list(string) # keys of var.domains
    patterns_to_match      = optional(list(string), ["/*"])
    supported_protocols    = optional(list(string), ["Https"])
    forwarding_protocol    = optional(string, "MatchRequest") # MatchRequest | HttpsOnly | HttpOnly
    https_redirect_enabled = optional(bool, false)

    origins = map(object({
      host                           = string
      host_header                    = optional(string) # empty/null => inherit incoming request host
      enabled                        = optional(bool, true)
      http_port                      = optional(number, 80)
      https_port                     = optional(number, 443)
      priority                       = optional(number, 1)
      weight                         = optional(number, 1000)
      certificate_name_check_enabled = optional(bool, false)
    }))

    session_affinity_enabled = optional(bool, false)

    load_balancing = optional(object({
      sample_size                        = optional(number, 4)
      successful_samples_required        = optional(number, 3)
      additional_latency_in_milliseconds = optional(number, 0)
      }), {
      sample_size                        = 4
      successful_samples_required        = 3
      additional_latency_in_milliseconds = 0
    })

    health_probe = optional(object({
      interval_in_seconds = optional(number, 100)
      path                = optional(string, "/")
      protocol            = optional(string, "Http")
      request_type        = optional(string, "HEAD")
      }), {
      interval_in_seconds = 100
      path                = "/"
      protocol            = "Http"
      request_type        = "HEAD"
    })

    cors = optional(object({
      allowed_origins = list(string) # scheme-prefixed caller origins, e.g. ["https://cdn.example.com"]
    }))

    redirects = optional(map(object({
      source_host      = string
      destination_host = string
      redirect_type    = string # Moved, Found, TemporaryRedirect or PermanentRedirect
      preserve_path    = optional(bool, false)
      preserve_query   = optional(bool, false)
    })))

    waf = optional(object({
      policy_name       = optional(string)              # external firewall policy name (BYO); mutually exclusive with inline rules
      mode              = optional(string, "Detection") # Detection or Prevention
      allowed_countries = optional(list(string), [])
      custom_rules = optional(map(object({
        priority       = number
        action         = string # Allow, Block or Log
        match_variable = string # e.g. RequestUri, RemoteAddr
        operator       = string # e.g. Contains, IPMatch
        match_values   = list(string)
      })), {})
      managed_rules = optional(list(object({ # Premium SKU only
        type    = string
        version = string
        action  = string
      })), [])
    }))
  }))

  default = {}

  validation {
    condition = alltrue([
      for s in var.sites :
      alltrue([for d in s.domains : contains(keys(var.domains), d)])
    ])
    error_message = "Every entry in a site's `domains` must be a key of `var.domains`."
  }

  validation {
    condition = alltrue([
      for s in var.sites : contains(["MatchRequest", "HttpsOnly", "HttpOnly"], s.forwarding_protocol)
    ])
    error_message = "`forwarding_protocol` must be one of: MatchRequest, HttpsOnly, HttpOnly."
  }

  validation {
    condition = alltrue([
      for s in var.sites : s.waf == null || contains(["Detection", "Prevention"], s.waf.mode)
    ])
    error_message = "`waf.mode` must be either Detection or Prevention."
  }

  validation {
    condition = alltrue([
      for s in var.sites :
      s.waf == null || s.waf.policy_name == null ||
      (length(s.waf.custom_rules) == 0 && length(s.waf.managed_rules) == 0 && length(s.waf.allowed_countries) == 0)
    ])
    error_message = "`waf.policy_name` (external) cannot be combined with inline WAF rules."
  }
}
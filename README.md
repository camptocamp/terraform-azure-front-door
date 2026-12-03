# Architecture

This document and repository is ongoing work for proposing a solution for Azure Front Door (AFD) and origin services mainly focus -but not only- on AKS services.

The module models a Front Door as a set of **sites**. One site is one AFD route + its origin group (N origins) + its custom domains, plus optional per-site CORS / redirect / WAF.

```bash

# aks examples
┌─────────┐      ┌─────────┐      ┌─────────┐
│         │  1   │         │   2  │         │
│  AFD    ├─────►│   LB    ┼─────►│  SVC    │
│         ◄──────┤         ◄──────┤         │
└─────────┘  4   └─────────┘   3  └─────────┘


# any web app
┌─────────┐      ┌───────────┐
│         │  1   │ container │
│  AFD    ├─────►│   app     │
│         ◄──────┤           │
└─────────┘  2   └───────────┘

```

## HOST_HEADER behavior matters

The different analyzed alternatives for AKS integration are based on different `domain`, `origin` and origin's `host_header` parametrization.
A few concepts which are important to understand this document:

  a. Using incoming request host name as origin_host_header

  If the origin's `host_header` is left empty (`null` or `""`), then the module omits
  `origin_host_header`, so AFD uses the incoming request host name from the URL. See [Microsoft documentation](https://learn.microsoft.com/en-us/azure/frontdoor/origin?pivots=front-door-standard-premium#origin-host-header).

  ```hcl
  origins = {
    aks = {
      host                           = "4.3.2.1"       # AKS ip
      host_header                    = null            # HOST injected from incoming request
      certificate_name_check_enabled = false
    }
  }
  ```

  Note: No TLS validation between AFD and the origin in this example.

  b. Setting host header explicitly

  You can set `host_header` explicitly, route this origin from a specific domain, and
  implement end-to-end TLS. Here AFD and AKS work with different HOST and certificates.

  ```hcl
  origins = {
    aks = {
      host                           = "4.3.2.1"       # AKS ip
      host_header                    = "test-berlin-int.apps.blue.shelter-fr-dev.example.com"
      certificate_name_check_enabled = true
    }
  }
  ```

  c. Wildcard domain and certificates + load balancing done at AKS LB

  This is the recommended approach, yet this is only documented under a Bring Your Own Certificate (BYOC).
  In this solution certificates need to be synchronized between a KV towards AFD and AKS.
  Certificate synchronization significantly adds too many complexities to the solution.

## Performance Notes

- If AFD origin uses https, then the latency lowers around 100ms compared to http.
- If AFD origin uses https, then the latency is around +100ms from what we had with other http/WAF architecture.

## Terraform module Usage

### Custom domains

`var.domains` maps a domain name to its certificate configuration. Referenced by
name from `var.sites`.

```hcl
domains = {
  "www.example.com" = {
    cert_type = "ManagedCertificate"   # ManagedCertificate or CustomerCertificate
  }
  "my-non-assigned-domain.example.com" = {
    cert_type = "ManagedCertificate"
  }
}
```

A domain that is listed in `domains` but not referenced by any site is still created
(and validated via DNS) but carries no routing — the "non-assigned domain" case.

### Sites

`var.sites` is where routing, backends, and edge policies live. One entry is one
"site": an AFD route + origin group + its domains.

```hcl
sites = {
  shop = {
    domains                = ["www.example.com"]
    patterns_to_match      = ["/*"]
    supported_protocols    = ["Https", "Http"]
    forwarding_protocol    = "MatchRequest"   # MatchRequest | HttpsOnly | HttpOnly
    https_redirect_enabled = true

    # backends — N origins, load-balanced by priority/weight
    origins = {
      blue = {
        host                           = "lb.apps.blue.shop.internal.example.com"
        host_header                    = null     # inherit incoming request host
        certificate_name_check_enabled = true
      }
      green = {
        host                           = "lb.apps.green.shop.internal.example.com"
        host_header                    = null
        certificate_name_check_enabled = true
      }
    }

    # optional: CORS — caller origins, MUST be scheme-prefixed
    cors = {
      allowed_origins = ["https://cdn.example.com"]
    }

    # optional: URL redirection
    redirects = {
      apex-to-www = {
        source_host      = "shop.example.com"
        destination_host = "www.example.com"
        redirect_type    = "Found"    # Moved | Found | TemporaryRedirect | PermanentRedirect
        preserve_path    = true
        preserve_query   = true
      }
    }

    # optional: WAF (inline) — see WAF_IMPLEMENTATION_GUIDE.md
    waf = {
      mode              = "Detection"                 # Detection | Prevention
      allowed_countries = ["FR", "CH", "ZZ"]
      custom_rules = {
        BlockAdmin = {
          priority       = 200
          action         = "Block"
          match_variable = "RequestUri"
          operator       = "Contains"
          match_values   = ["/admin"]
        }
      }
      managed_rules = [
        { type = "Microsoft_DefaultRuleSet", version = "2.1", action = "Block" },
      ]
    }
  }
}
```

To bring your own (externally-managed) WAF policy instead of an inline one:

```hcl
waf = { policy_name = "shopinvaderWAFPolicy" }
```

### Complete example

```hcl
module "frontdoor" {
  source = "git::https://github.com/camptocamp/terraform-azure-front-door.git?ref=main"

  front_door_profile_name = "camptocampdev-afd"
  dns_zone_name           = local.base_domain
  dns_zone_rg_name        = local.default_resource_group_name

  domains = {
    "www.example.camp"  = { cert_type = "ManagedCertificate" }
    "cdn.example.camp"  = { cert_type = "ManagedCertificate" }
    "test.example.camp" = { cert_type = "ManagedCertificate" }
  }

  sites = {
    shop = {
      domains                = ["www.example.camp"]
      supported_protocols    = ["Https", "Http"]
      https_redirect_enabled = true
      origins = {
        blue  = { host = "lb.apps.blue.odoo.internal.example.com", host_header = null, certificate_name_check_enabled = true }
        green = { host = "lb.apps.green.odoo.internal.example.com", host_header = null, certificate_name_check_enabled = true }
      }
      cors = { allowed_origins = ["https://cdn.example.camp"] }
      waf  = { mode = "Detection", allowed_countries = ["FR", "CH", "ZZ"] }
    }
    cdn = {
      domains             = ["cdn.example.camp"]
      supported_protocols = ["Https"]
      forwarding_protocol = "MatchRequest"
      origins = {
        s3 = {
          host                          = "bucket.s3.eu-west-3.amazonaws.com"
          host_header                   = "bucket.s3.eu-west-3.amazonaws.com"
          certificate_name_check_enabled = true
        }
      }
    }
  }
}

output "frontDoorEndpointHostName" {
  value = module.frontdoor.front_door_endpoint_host_name
}

output "customer_info_txt_tokens" {
  value = module.frontdoor.customer_txt_token_for_domain_validation
}

output "customer_info_token_expiration_date" {
  value = module.frontdoor.customer_txt_token_expiration_date_domain_validation
}
```

### Known issues

Origins cannot use self-signed certificates, these are not accepted by AFD
[see this post](https://learn.microsoft.com/en-us/answers/questions/5527327/frontdoor-to-origin-self-signed-certificate-for-pr)
and [this other post too](https://learn.microsoft.com/en-us/azure/frontdoor/end-to-end-tls?pivots=front-door-standard-premium#backend-tls-connection-azure-front-door-to-origin)


#### end-to-end TLS w/ Traefik

TLS subjects and Host headers do not need to match:

host: whoami.dev.shelter.camptocamp.cloud
tls config: `subject: CN=*.apps.blue.shelter-fr-dev.camptocamp.com`

for debugging it is useful to do port-forwards to traefik service
and then test with curl:

```bash 
curl -k --connect-to whoami.dev.shelter.camptocamp.cloud:443:127.0.0.1:8443 https://whoami.dev.shelter.camptocamp.cloud/ -v
* Connecting to hostname: 127.0.0.1
* Connecting to port: 8443
*   Trying 127.0.0.1:8443...
* Connected to (nil) (127.0.0.1) port 8443 (#0)
* ALPN, offering h2
* ALPN, offering http/1.1
* TLSv1.0 (OUT), TLS header, Certificate Status (22):
* TLSv1.3 (OUT), TLS handshake, Client hello (1):
* TLSv1.2 (IN), TLS header, Certificate Status (22):
* TLSv1.3 (IN), TLS handshake, Server hello (2):
* TLSv1.2 (IN), TLS header, Supplemental data (23):
* TLSv1.3 (IN), TLS handshake, Encrypted Extensions (8):
* TLSv1.3 (IN), TLS handshake, Certificate (11):
* TLSv1.2 (IN), TLS header, Supplemental data (23):
* TLSv1.3 (IN), TLS handshake, CERT verify (15):
* TLSv1.2 (OUT), TLS header, Finished (20):
* SSL connection using TLSv1.3 / TLS_AES_128_GCM_SHA256
* ALPN, server accepted to use h2
* Server certificate:
*  subject: CN=*.apps.blue.shelter-fr-dev.camptocamp.com
*  start date: Jan 27 12:37:48 2026 GMT
*  expire date: Apr 27 12:37:47 2026 GMT
*  issuer: C=US; O=Let's Encrypt; CN=R13
*  SSL certificate verify result: unable to get local issuer certificate (20), continuing anyway.
* Using HTTP2, server supports multiplexing
* Connection state changed (HTTP/2 confirmed)
* Copying HTTP/2 data in stream buffer to connection buffer after upgrade: len=0
* TLSv1.2 (OUT), TLS header, Supplemental data (23):
* TLSv1.2 (OUT), TLS header, Supplemental data (23):
* TLSv1.2 (OUT), TLS header, Supplemental data (23):
* Using Stream ID: 1 (easy handle 0x5906a0bad9f0)
* TLSv1.2 (OUT), TLS header, Supplemental data (23):
> GET / HTTP/2
> Host: whoami.dev.shelter.camptocamp.cloud
> user-agent: curl/7.81.0
> accept: */*
> 
* TLSv1.2 (IN), TLS header, Supplemental data (23):
* TLSv1.3 (IN), TLS handshake, Newsession Ticket (4):
* TLSv1.2 (IN), TLS header, Supplemental data (23):
* Connection state changed (MAX_CONCURRENT_STREAMS == 250)!
* TLSv1.2 (OUT), TLS header, Supplemental data (23):
* TLSv1.2 (IN), TLS header, Supplemental data (23):
* TLSv1.2 (IN), TLS header, Supplemental data (23):
* TLSv1.2 (IN), TLS header, Supplemental data (23):
< HTTP/2 200 
< content-type: text/plain; charset=utf-8
< date: Thu, 19 Mar 2026 09:22:37 GMT
< content-length: 444
< 
* TLSv1.2 (OUT), TLS header, Supplemental data (23):
Hostname: whoami-867db88df-7w9dj
IP: 127.0.0.1
IP: ::1
IP: 10.10.33.106
IP: fe80::2c79:fbff:fe98:9e13
RemoteAddr: 10.10.32.103:34170
GET / HTTP/1.1
Host: whoami.dev.shelter.camptocamp.cloud
User-Agent: curl/7.81.0
Accept: */*
Accept-Encoding: gzip
X-Forwarded-For: 127.0.0.1
X-Forwarded-Host: whoami.dev.shelter.camptocamp.cloud
X-Forwarded-Port: 443
X-Forwarded-Proto: https
X-Forwarded-Server: traefik-gvzvk
X-Real-Ip: 127.0.0.1

* Connection #0 to host (nil) left intact
```
# AGENTS.md

Terraform **module** for Azure Front Door (Standard/Premium). Not a deployable root; consumed via `source = "git::https://github.com/camptocamp/terraform-azure-front-door.git?ref=main"`.

## Model

The unit of configuration is a **site**: `var.sites` is a map, one entry = one AFD **route** + its **origin group** (N origins) + its **domains**, plus optional per-site CORS / redirect / WAF. `var.domains` holds certificate config (name → `cert_type`) only.

## Files (semantic, not conventional names)

- `front.tf` — resource group, profile, custom domains.
- `sites.tf` — single shared endpoint, origin groups, origins, routes.
- `cors.tf` — per-site CORS rule set (routes attach their own).
- `redirect.tf` — per-site URL redirection rule set.
- `waf.tf` — per-site firewall policy (inline or external) + security policy.
- `dns.tf` — canonical CNAME/TXT DNS records against the shared endpoint.
- `locals.tf` — flattening helpers (`origins`, `cors_rules`, `redirect_rules`, site subsets).
- `variables.tf` / `outputs.tf` — module interface.
- `README.md` is the authoritative usage/architecture doc. `WAF_IMPLEMENTATION_GUIDE.md` covers WAF.

## Key gotchas

- **Site keys must be letters and digits only** (WAF policy name derives from the site key; other resource names allow hyphens).
- Every domain must be a key of `var.domains`, and belong to exactly one site's `domains`.
- **One shared endpoint** (`"default"`) for the whole profile; all canonical CNAMEs point to its `host_name`.
- `origin.host_header`: `null`/`""` → `origin_host_header` omitted → AFD inherits the **incoming request host**; any other value is sent verbatim. This is the documented README intent (the old `""` → "use `host`" quirk is gone).
- A site supports **N origins** (load balancing / failover via `priority`/`weight`); the old 1 origin : 1 group : 1 route : 1 endpoint constraint is removed.
- Origin names are derived as `<site>-<originkey>`; they must be unique across the profile.
- **WAF**: `site.waf.policy_name` (external `data` source) and inline rules are mutually exclusive. Policy/rule names letters+digits only; a domain belongs to one policy; `managed_rules` are Premium SKU only.
- **CORS**: `site.cors.allowed_origins` are the *caller* origins and **must be scheme-prefixed** (`https://...`); the rule does an `Equal` match on the `Origin` header.
- **Provider schema**: the rule-engine blocks use the pre-refactor azurerm 4.x naming — `behavior_on_match`, conditions `request_header_condition`/`host_name_condition`, actions `response_header_action`/`url_redirect_action`, `match_values` (not `behaviour_on_match`, `values`, or the unprefixed `request_header`/`host_name`/`modify_response_header`/`url_redirect` blocks). `versions.tf` pins `>= 4.0.0, < 5.0.0` to stay within this schema.
- Origins cannot use self-signed certificates (AFD rejects them).

## Verification

- CI runs only `terraform-lint` (actionshub/terraform-lint) on push/PR. No `validate`, `plan`, or tests.
- Locally: `terraform fmt -check` and matching the linter expectations are the meaningful checks. There is no provider/lockfile in this repo to `init` against.

## Releasing

- Release is automated via release-please on merges to `main` (release-type `simple`, `bump-minor-pre-major`). Commit messages drive the changelog — use Conventional Commits; a breaking refactor uses `feat!:`.
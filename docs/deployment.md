# Deploying ixway

Capacity calculations below were sized against the defaults in `config/` and
`rel/`; re-check both before trusting a specific number. This page exists
because a gateway whose own configuration admits 10,000 in-flight requests was
shipping with nothing to stop a distro's default 1024-fd ulimit from capping it
at a few hundred — failing as `:emfile` errors that read like a mysterious
network problem, hit first by the homelab tier.

The theme throughout: **capacity is a budget with several independent caps, and
the lowest one wins.** Each section names a cap, gives the math, and says what
hitting it looks like so you can tell them apart at 3am.

For a first always-on installation serving a few people, start with the
[small-team self-hosting runbook](team-self-hosting.md). It joins installation,
HTTPS, database TLS, recovery, contributor custody and deployment qualification;
this page is the detailed operating reference.

## Building and starting an image

Most installations should run the
[published release image](#pulling-and-starting-a-promoted-image) and skip this
section, which is the alternative: building the image from source. The default
Docker target builds Elixir from its pinned source and uses the same Wolfi OTP and library versions for native
compilation and the non-root runtime. The Compose migration and server use
that same local image.

Application dependencies, Lemieux included, come from Hex or public GitHub over
HTTPS. From
the repository root, the equivalent direct build is `docker build -t ixway:local .`.
For a verified build with native/runtime checks and a vulnerability report,
use `bash scripts/build-container.sh ixway:local`; the prerequisites and retained
evidence are described in [verified builds](#versions-and-verified-builds).

Prepare `.env` and `ixway.env` with the first two blocks under
[Pulling and starting a published image](#pulling-and-starting-a-promoted-image).
Then, in `deploy/`, select the source build and start it:

```sh
sed -i.bak \
  -e "s|^COMPOSE_FILE=compose.yaml|COMPOSE_FILE=compose.yaml:compose.build.yaml|" \
  -e "s|^IXWAY_BUILD_REVISION=.*|IXWAY_BUILD_REVISION=$(git rev-parse HEAD)|" \
  .env
rm -f .env.bak
docker compose config --quiet
docker compose up --build -d
docker compose logs --follow ixway
```

With both files in `COMPOSE_FILE`, every `docker compose` command in `deploy/`
uses the source-build override. Passing `-f compose.yaml -f compose.build.yaml`
to each command is equivalent. The build makes `config/runtime.exs` and `priv/` readable inside
the image, so a checkout made under `umask 077` also works.

The build defaults to the CPU XLA target and the checked-in Mix release version
with a `-local` suffix. Set `XLA_TARGET` or `IXWAY_BUILD_VERSION` in `deploy/.env` to
override them. `IXWAY_BUILD_VERSION` must be valid SemVer because it becomes
the OTP application version; `IXWAY_LOCAL_TAG` only names the local OCI image
and may be any valid image tag.
`IXWAY_BUILD_REVISION` is the commit being built (`git rev-parse HEAD`), so
the image records it: the build passes it as the `REVISION` argument, which
becomes the `org.opencontainers.image.revision` label and the runtime variable
`IXWAY_SOURCE_REVISION`. The AI bill of materials reads that variable when a
bill is assembled and names it as Ixway's source revision. Only a hexadecimal
commit hash is accepted; the default `unknown`, or anything else, leaves the
revision unknown in the bill. Official images set it from the release commit.

### Where the gateway topology lives

The backends, model aliases, routing profiles and counterfactual baseline form
one document, the gateway topology. Its primary home is the running instance:
**Gateway › Providers & Models**, **Gateway › Routing** and the baseline
editor under **Settings › Model Pricing** edit parts of it, and **Settings ›
Instance › Topology & Activity** holds the whole document. Every edit is
validated as a whole and audited, and it survives restarts in Postgres.

`config :ixway, Ixway.Gateway` in `config/*.exs` is a **bootstrap only**. It is
read while nothing has been saved in the instance, so a fresh install starts
from it. The first save in the UI (or through
`PUT /api/admin/settings/gateway.topology`) copies the configured topology into
the instance and takes over; from then on, edits to the config files are not
read, even after a restart. Gateway › Providers & Models states which of
the two is in effect. To go back to the config files, use **Discard saved
topology and use config files** from the topology row's ⋯ menu on
Settings › Instance › Topology & Activity; it discards every connection, model
declaration, routing profile, savings baseline and Codex backend saved in the
instance (stored credentials and imported Codex accounts are kept, and the
discarded document stays in the topology's History).

API topology edits read the current `revision` from `GET /api/admin/settings`
and submit it with `value` in the PUT body. Reset sends that revision in a JSON
DELETE body. Responses describe the accepted value/source and newly advanced
revision, including a reset tombstone; catalogue diagnostics preview the accepted
topology. Gateway caches, registry reloads and notifications publish only after
the enclosing checked transaction commits. A rollback discards publication, and
a missing/stale settings revision returns `stale_revision` (409).

`config/prod.exs` and `config/runtime.exs` declare no backends, so a release
with no saved topology serves nothing until one is added in the UI or a
bootstrap is declared before building. If you declare one, keep provider secrets
out of the file by using environment references such as
`auth: {:api_key, {:env, "ANTHROPIC_API_KEY"}}`, then put the real value in the
untracked `deploy/ixway.env`. The worked homelab topology in `config/dev.exs`
shows Anthropic, Codex subscription passthrough, and Ollama configurations;
remember that `localhost` inside the container is the ixway container, not the
Docker host.

### Health, discovery, and harness bootstrap

The running release publishes `GET /.well-known/ixway`, `GET /openapi.json`,
and `GET /conformance/v1` without authentication. `GET /healthz` is a pure
process-liveness check. `GET /readyz` checks current managed inference authority,
node-local credential-authority freshness and routable backend presence, returning 503 when any is unavailable
and 503 `draining` while a stopping node finishes its requests
([graceful shutdown](#graceful-shutdown-and-rolling-deploys));
it never probes a provider or queries Postgres. Database-backed login, queries
and observation can fail independently. Configure liveness and readiness separately
so transient provider overload does not create a gateway restart loop.

`GET /readyz?surface=application` is for application setup and recovery: it checks
drain and fresh managed identity authority but requires no inference grant or
backend. A restarted managed node stays unavailable until its own fresh authority
arrives. Use the default inference surface for gateway traffic. Neither readiness
answer certifies a particular user's key or a model provider.

After a permitted operator account signs in, the API reference is at
`/api-docs`, and **Connect a harness** (`/me/keys/connect`, linked from Keys &
connections) atomically mints a model key and a project telemetry credential
and shows both only once. Automation can call
`POST /api/admin/harness-bundles` with the same fields. See the
[API and harness guide](api.md) for the split-authority and failure contract.
The [application execution guide](execution-observability.md#lemieux-three-deliberately-separate-modes)
separates gateway-only `lmx`, directly embedded Lemieux, and orchestrator-hosted
Lemieux recipes; model routing alone never activates OpenTelemetry.

### Accounts and project access

An OSS deployment serves **one organization**, including all its replicas.
The runtime refuses an explicit shared topology at boot. A composed release
must require compatible capabilities from authenticated installed discovery
before selecting a shared placement. The v1 installation and node lifecycle
capabilities describe an isolated installation.
Projects divide access within it. The proprietary hosted product supplies its own
multi-org tenancy; no tenant selector or organization provisioning ships here.
[ADR-0149](adr/architecture-decisions.md#adr-0149) owns the
permission contract. Its implementation was qualified with source and local
checks; that is not production qualification of a particular deployment.

Configure an independent encryption keyring before enrolling authenticators or
writing durable secrets. Then install the initial owner from the trusted
deployment shell against the running container:

```sh
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.bootstrap_owner("owner@example.com")'
```

Bootstrap is one use and returns sanitized account metadata. It closes even if
that owner later loses access. Migration makes previous accounts pending;
bootstrap an existing account deliberately, then invite/readmit other people.
Public registration requires a valid recipient-bound invitation and never
grants administrator status by registration order.
Migration `20260929000101` revokes preauthorization session/login/email-change
tokens. Even a bootstrapped existing owner must authenticate again; activating
the account cannot revive an old browser cookie or email capability.
Bootstrap and owner recovery also revoke every currently stored authentication
token in their activation transaction, including links issued after migration.
The existing password and enrolled authenticator remain intact.

The initial bootstrap explicitly grants people/content reporting and aggregate/
content exports to that first owner under
[ADR-0153](adr/architecture-decisions.md#adr-0153).
Those are separate grants, not consequences of every owner role assignment.
Recovery preserves the account's existing disclosure grants; later owners need
explicit disclosure grants if complete reporting/export access is intended.

A local mailbox can deliver a valid email link for a pending account. That link
proves email possession and does not admit the account to the organization.
Its preview shows admission guidance and offers no login form until a current
invitation is bound. For a new or upgraded deployment with no owner, deliberately
bootstrap the initial owner first, then request a **new** login link. Either
remember-me choice works for admitted accounts; the choice does not grant access.

If a pending recipient's invitation expired or was revoked, issue a replacement
from `/access` and have them open that new invitation and submit their existing
email. This reuses their account and password, revokes old tokens, and sends a
fresh verification link. Migrated pending accounts with a confirmed password
use the same readmission path. An unconfirmed account with a preexisting
password stays pending and requires trusted credential recovery before admission.
Acceptance rechecks the inviter's current project/delegation authority;
replacement does not reactivate suspended or closed accounts. Keep the first
owner bootstrap and lost-factor recovery under deployment custody.

In test and production builds, the initial owner uses `/users/log-in` to request
a verification/login email, then sets a password at `/users/settings` while that
sign-in is recent. Sign in
with that password. Open **Account settings** to enroll an authenticator when the organization requires one for protected changes. Privileged
commands require a password or eligible passkey sign-in during the current two-hour session. Accounts with an enrolled authenticator also verify that factor. A magic-link sign-in
plus TOTP does not provide that assurance. Step-up and proof exchange recheck the persisted source session under
the authority lock; logout removes its outstanding MFA proofs. Fresh password
authentication cannot create a session from a password/factor/access snapshot
changed by recovery or reset. Factor enrollment/replacement revokes previous
sessions. Migration `20260929000700` clears old unbound short-lived MFA proofs,
preserving sessions and pending enrollments; apply all 17 new authorization/
encryption migrations. Use `/access` for invitations, roles, project grants and
disclosure; keep a second active owner.

Development builds have a narrow owner exception under
[ADR-0152](adr/architecture-decisions.md#adr-0152).
An active, confirmed owner with no enrolled authenticator can administer the
instance after a password or email-link sign-in within the organization window.
The sign-in must be a current persisted session; expired, revoked or forged
assurance is refused. Authenticator enrollment is optional for that development
owner. Once enrolled, login still requires the factor and privileged actions
require recent password/TOTP assurance. Other roles require recent password
authentication in every build, plus TOTP when enrolled. The build environment pins this exception; runtime
configuration or environment variables cannot enable it in a production build.
Current roles, project boundaries and separate disclosure/export grants still
apply. Open **Account settings** from the top-right account menu for the current
security policy, password settings and fresh sign-in.

A current owner or project access manager can open **Settings › Access** from
the sidebar. Reading that page does not require fresh sensitive-write
assurance; project managers see only their managed scope. Changes still require
fresh authorization under the authority lock. The [browser session limits](configure/access.md#reauthentication)
set when users must sign in again. The login page starts a new session.

When first deploying browser inactivity enforcement, upgrade every node serving
the web app before reopening browser ingress. An older node can accept a session
past its idle deadline. If you return to an older release, retire sessions issued
under the inactivity policy before reopening browser ingress.

A rejected component save, including routing profiles and System One judges,
now surfaces a page-level **Changes were not saved** prompt with **Sign in again**.
The editor stays open until the user chooses authentication; the login/enrollment
flow retains its allowed originating page or Settings area. After signing in,
retry the changes; rejected submissions are never automatically replayed.
Withdrawn permissions and revoked sessions retain their separate access refusal.
[ADR-0181](adr/architecture-decisions.md#adr-0181).

Connect a harness still requires recent credential-issuance assurance to open.
Current role, disclosure, project and session checks apply to every page.

You cannot deactivate your own account through Manage access or its checked
account-update command. Your status stays Active, and your own Suspend action
is omitted. Another authorized owner or trusted deployment recovery must
perform offboarding; the last active owner remains protected. Keep a second
active owner for independent account management. See
[ADR-0154](adr/architecture-decisions.md#adr-0154).

Account settings stays readable with a current active session. Email and password
changes check persisted primary authentication within the organization window;
expired LiveView submissions remain on the page with sign-in guidance. Email
confirmation also requires a recent sign-in and leaves its token unconsumed
when assurance expires. Inline sign-in links preserve an allowed settings
destination through password or email-link confirmation and optional remembrance.
See [ADR-0155](adr/architecture-decisions.md#adr-0155).
Login and email-change delivery share quotas: five per fifteen minutes for each
account and recipient, and sixty per five minutes for each source. New issuance
requires fewer than five unexpired login/change tokens, including in-flight
delivery. Expired tokens are removed; valid legacy excess blocks further
issuance until expiry or consumption. Failed deliveries consume
reservations, so repeated attempts may need to wait fifteen minutes. A failed resend retains
the earlier delivered link; a successfully delivered replacement invalidates
older links for the same purpose. Sessions and enrollment proofs are separate.

Roles cover owner, operator, project administrator, analyst and member. People,
content, aggregate export and content export are independent grants. Operators
cannot admit organization accounts through their organization role. An explicit
project-administrator grant also permits project-scoped invitations. Project
administrators can delegate only inside their projects and within their own disclosure/expiry ceilings. Workspace
provides scoped project activity and administration; Explore and Ask execute
with the current viewer's access. Legacy global dashboards require complete
owner/operator people/content disclosure across every project. Disabling any
project closes those global pages until an authorized administrator recovers the
project through Workspace.

Personal credentials have immutable owners and project bindings. Shared services
need approved active custodians; a service may survive its issuer's departure,
but orphaned custody denies. The project policy defaults to a 30-day maximum
lifetime, 60 RPM and 100,000 TPM. Configure a budget/window explicitly if a
per-key financial ceiling is needed. Allowed intents bound routing intents,
not every concrete provider/model choice. Transfers revoke and replace keys.
Offboarding revokes personal authority, closes browser sessions and prevents new
queued dispatch. Already accepted provider work retains its financial settlement.

#### Authentication behind a reverse proxy {: #authentication-behind-a-reverse-proxy}

Set `IXWAY_AUTH_TRUSTED_PROXIES` to comma-separated IPv4/IPv6 proxy addresses or
CIDRs, for example `10.0.1.5/32,2001:db8::5/128`. The default trusts no forwarding
headers. Use the proxy's actual socket address as seen by the application,
including container networking. Trust only proxy hosts, never a client network;
zero-length prefixes are refused at boot.

Have the proxy overwrite inbound `X-Forwarded-For` with the actual client address,
or append that address to the chain it received. Authentication walks backwards
from the trusted peer to the first untrusted address. HTTP and LiveView then
budget each client independently. Spoofed headers from an untrusted peer,
duplicate headers, malformed addresses, more than sixteen hops or more than
2,048 bytes fall back to that peer. Test two distinct clients through the actual
production proxy, plus forged headers, before opening admission.

If a peer outside this list keeps sending `X-Forwarded-For`, Ixway ignores the
header and logs a warning (at most hourly) that per-source sign-in protection
is degraded: behind a proxy that is not listed, every client shares the proxy's
address. IPv6 clients are budgeted by /64.

This setting affects only authentication/mail budget subjects. Internal gateway
credentials and metrics retain their existing actual-socket-peer trust policy;
forwarding does not grant authority. TLS, cookies and WebSocket Origin checks
remain part of the deployment qualification.

Password attempts and sign-in-link requests are budgeted per account (ten
attempts and five links per window) no matter how many addresses take part, so
a stranger can exhaust them but cannot guess faster. After a successful sign-in
the browser keeps a signed, HttpOnly `_ixway_web_device` cookie naming the
account and a random device id; requests carrying a valid cookie for that
account are budgeted per device instead, so the owner's usual browser still
signs in while a stranger has exhausted the account budget. The cookie only
selects a budget and never authenticates. A new device or a cleared cookie is
budgeted as anonymous. IPv6 clients are budgeted by /64. A new sign-in link no
longer revokes earlier unexpired ones (the newest nine are kept), and using one
ends all others.

#### Owner and lost-factor recovery

For an existing active local account with a lost authenticator, verify the person
through your deployment’s recovery process. Reset their factor from the trusted
shell. Their role and grants stay in place. Their browser sessions and personal
MCP tokens are revoked. They can sign in again and enroll a replacement.

```sh
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.reset_account_authenticator("member@example.com", "Identity verified after device replacement")'
```

Company-managed accounts recover through their identity provider. A designated
standalone recovery owner follows the company sign-in recovery procedure.

Restoring **owner authority** is a separate operation that requires a recorded reason. Ordinary recovery
preserves the factor; explicit lost-factor recovery resets it and revokes every
session/proof, requiring new enrollment:

```sh
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.recover_owner("owner@example.com", "Owner lost account access")'
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.recover_owner("owner@example.com", "Lost authenticator during device replacement", reset_mfa: true)'
```

These are deployment recovery operations. Restrict shell, distribution cookie,
database and `IXWAY_ADMIN_TOKEN` custody. The assembled release contains no Mix
installation; its helpers use `rpc` on the existing VM, while migration uses
`eval` before boot. Do not start an extra development Mix consumer against a live
database just to perform maintenance.

#### Named automation {: #named-automation}

Give each integration explicit actions, project IDs and a future UTC expiry.
For example, replace the project ID and choose the expiry before running:

```sh
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.provision_automation("reporting", ["query_read", "aggregate_read"], ["00000000-0000-0000-0000-000000000001"], "<future UTC time>")'
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.revoke_automation("00000000-0000-0000-0000-000000000002", 1)'
```

Provisioning returns ID/revision metadata and the bearer once. Protect terminal
output and store the bearer in the integration's secret custody. Revocation
requires the displayed revision. `global: true` explicitly authorizes the
selected deployment-wide actions; use it only for an integration that needs that
scope. A named service identity does not grant a browser session. Keep the shared
deployment bearer for recovery, rather than distributing it to employees.

### Encryption custody, rotation and restore

`IXWAY_ENCRYPTION_KEYS` is a JSON map of named base64-encoded 32-byte keys;
`IXWAY_ENCRYPTION_CURRENT_KEY` selects new writes. Generate material with
`openssl rand -base64 32`, keep the map outside source control, and configure
identical reading keys/current ID on every replica. `SECRET_KEY_BASE` remains
the browser signing root. Missing independent key material refuses new durable
secret writes and MFA enrollment; gateway readiness alone does not verify it.
Development's generated local key file is not production key custody.

Inventory and rotation cover operator secrets, encrypted batch credential/config/
payload/result fields, managed Codex credentials, TOTP factors and pending
enrollment secrets. They never print plaintext or key material:

```sh
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.encryption_inventory()'
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.rotate_encryption()'
```

Add the new key while retaining old reading keys, deploy that complete ring to
all replicas, select the new current ID, then rotate. Rotation commits bounded
100-row batches under row locks and refuses unreadable ciphertext. Earlier
committed batches remain readable; correct key custody and rerun. Never remove
an old reading key while another node still writes it.

Legacy ciphertext initially depends on the original `SECRET_KEY_BASE`. If the
browser root changes before all old ciphertext is rotated, keep the old root in
`IXWAY_ENCRYPTION_LEGACY_ROOTS`, a read-only JSON map of named historical roots.
Disable `IXWAY_ENCRYPTION_ALLOW_LEGACY_READS` only after legacy live inventory is
empty and retained-backup recovery has been qualified. New ciphertext carries
its key ID and does not depend on the browser root.

Back up the database and the keyring separately under deployment custody. Live
inventory does not inspect offline backups. Restore into an isolated database
with the retained keys and verify provider secrets, batch data, Codex credentials
and factors before retiring material. Define retention, RPO and RTO for the
actual deployment; a successful database restore without decryptable values is
not a successful application recovery. The bundled Compose database account is
not proof of a least-privilege production role design. Reconcile current account,
grant, session and credential authority before reopening a standalone restore.
Managed storage restores use the separate
[offline authority-fence procedure](management.md#managed-storage-restore);
installation identity alone does not detect a rollback within the same database.

Reporting aggregates preserve the stored project of each occurrence. Global
reports combine project directories without merging equal client claims across
projects or source keys. Migration `20260929000205` versions reporting identity
buckets; a legacy bucket receives a known project only when retained occurrences
completely match its request count and all name that project. Incomplete or mixed
custody remains unknown/unattributed. This updates derived reporting identity
metadata while preserving financial counters, amounts, ledger rows and hashes.

For this authorization migration, take a premigration database/key backup and
use a coordinated maintenance rollout. Existing-account admission and immutable
historical project proofs change the contract; running older universal-admin
code against admitted restricted users is unsafe. The historical snapshot
migration and every new authorization/encryption migration refuse downgrade
before changing the schema. Repair forward, or restore the premigration database
and keys while traffic/admission is stopped; do not assume `ecto.rollback` or a
mixed-release rolling deployment preserves restricted access.

Drain accepted extraction calls and stop old job consumers before migration.
The first authorization migration refuses invalid legacy organization
relationships before authorization schema changes commit; repair the attribution
relationships deliberately and rerun. Migration `20260929000800` cancels
outstanding extraction jobs with unknown initiating authority. New automatic
work explicitly records deployment authority, and manually requested descendants
retain the requester/session through every new model call. Requeue cancelled
work through configured automatic schedulers or a currently authorized operator.

The maintainers' populated upgrade drill runs in CI and from a source checkout
([testing guide](testing.md#populated-authorization-upgrades)). It creates and cleans unique disposable databases, applies the non-authorization
schema, seeds existing users/keys/sessions/saved pins/reporting and six legacy
ciphertext columns, then qualifies migration, verified readmission, financial/hash
conservation, refusal before partial authorization changes, snapshot recovery and
forward repair. The separate local OSS drill exercises actual dump/restore for
all eight encrypted columns. These are source-runtime checks with synthetic data.

The local OSS qualification included actual disposable-database dump/restore for all encrypted stores and a
refused authorization downgrade that preserved schema columns and migration
versions. Synthetic loopback traffic qualified authentication, credential
revocation, settlement/derivation and five selected observation audits.

These local checks do not certify production mail delivery, TLS/
trusted proxies, database privileges, restore/RPO/RTO, sustained shared-user load,
rolling deployment or rendered-browser journeys. Those named-deployment gates
remain on the [roadmap](roadmap.md#configuration-access-and-everyday-use).

### Provider-native ReqLLM backends

`provider` accepts any provider registered by the installed ReqLLM build. It
is the logical routing and pricing identity; `dialect` is optional. With no
dialect every request uses ReqLLM's native transport. With both configured, a
matching client stays on Ixway's raw Finch path and only cross-dialect traffic
uses ReqLLM:

```elixir
config :ixway, Ixway.Gateway,
  backends: [
    # ReqLLM owns Google's native endpoint and Gemini JSON/SSE. Omitting
    # base_url uses the provider default.
    %{
      id: "google",
      provider: :google,
      auth: {:api_key, {:env, "GOOGLE_API_KEY"}}
    },
    # Explicitly grants ReqLLM the host's native AWS credential chain. With
    # auth: :none that ambient chain is deliberately unavailable.
    %{
      id: "bedrock-us-east-1",
      provider: :amazon_bedrock,
      auth: :provider,
      provider_options: [region: "us-east-1"]
    },
    # Direct Anthropic clients remain byte-faithful; OpenAI/Responses clients
    # reaching this backend translate through ReqLLM's Anthropic provider.
    %{
      id: "anthropic",
      provider: :anthropic,
      dialect: :anthropic,
      base_url: "https://api.anthropic.com",
      auth: {:api_key, {:env, "ANTHROPIC_API_KEY"}}
    }
  ]
```

For a direct OpenAI API connection serving the GPT-6 family, use Responses and
an API credential held by the gateway. These are literal IDs; keep only models
the API project can access. This connection is separate from ChatGPT Codex
subscription passthrough:

```elixir
%{
  id: "openai-api",
  provider: :openai,
  dialect: :responses,
  base_url: "https://api.openai.com",
  auth: {:bearer, {:env, "OPENAI_API_KEY"}},
  models: ["gpt-6-astra", "gpt-6.1-sol", "gpt-6-sol", "gpt-6-luna"]
}
```

Google Vertex, Azure, and similar providers put deployment-specific settings
under `provider_options`. Values can use recursive `{:env, "NAME"}` references;
they resolve immediately before dispatch and a missing value fails before a
socket opens. For example:

```elixir
%{
  id: "vertex",
  provider: :google_vertex,
  auth: :provider,
  provider_options: [project_id: {:env, "GOOGLE_CLOUD_PROJECT"}, region: "us-central1"]
}
```

`transport_provider` is a narrow compatibility escape hatch, not a provider
alias. It selects a verified alternate encoder while `provider` remains
routing, discovery, and pricing truth. The current known example is ReqLLM
1.20's Z.AI Coding Plan tool-result encoder; its OpenAI-compatible endpoint
preserves `tool_call_id`:

```elixir
%{
  id: "zai-coding-plan",
  provider: :zai_coding_plan,
  transport_provider: :openai,
  base_url: "https://api.z.ai/api/coding/paas/v4",
  auth: {:api_key, {:env, "ZAI_API_KEY"}},
  models: ["glm-4.7"]
}
```

For NVIDIA-hosted chat, the custom registration exposes logical provider
`nvidia` with the hosted endpoint and Bearer credential recommendation. See
[NVIDIA setup](providers-nvidia.md) for chat-only catalog behavior, ordinary
profile examples and a bounded qualification procedure.

### Client-passthrough Anthropic and Codex catalogue

Client passthrough deliberately does not infer provider identity from the wire
dialect, so a passthrough backend with no `provider` has no llm_db catalogue to
follow and serves only the model IDs it declares. Declaring none means it
serves nothing and `mix ixway.audit` reports `backend_serves_no_models`. Pair
passthrough backends with stable aliases or intents and declare catalogue
defaults:

```elixir
config :ixway, Ixway.Gateway,
  backends: [
    %{
      id: "anthropic-passthrough",
      dialect: :anthropic,
      base_url: "https://api.anthropic.com",
      auth: :client_passthrough,
      models: ["claude-haiku-4-5"]
    },
    %{
      id: "openai-codex-passthrough",
      dialect: :responses,
      base_url: "https://chatgpt.com/backend-api/codex",
      upstream_path: "/responses",
      auth: :client_passthrough,
      models: ["gpt-5.6-terra", "gpt-6-astra", "gpt-6.1-sol", "gpt-6-luna"]
    }
  ],
  aliases: [
    %{
      name: "claude-ixway",
      display_name: "Claude through Ixway",
      targets: [
        %{backend: "anthropic-passthrough", model: "claude-haiku-4-5"}
      ]
    },
    %{
      name: "codex-ixway",
      display_name: "Codex through Ixway",
      targets: [
        %{backend: "openai-codex-passthrough", model: "gpt-5.6-terra"}
      ]
    }
  ],
  catalog_defaults: %{
    anthropic: "claude-ixway",
    openai_chat: "codex-ixway",
    responses: "codex-ixway"
  }
```

The concrete target IDs above illustrate the configuration shape. Replace them
with exact model IDs the authenticated upstream account can actually serve;
OpenAI API model availability does not establish Codex subscription entitlement.
The alias names are stable client-facing identifiers, and since ADR-0111 the
backend's own allowlist is discoverable too — it is literal IDs, or the provider
catalogue it follows.

Clients may disambiguate collisions with `provider:model`; the qualifier is
used for routing and stripped before the provider call. `GET /v1/models`
returns both qualified and compatible bare forms for every model a backend
serves — its declared IDs, or llm_db's text-execution catalog for a backend
that declares none.
Every returned intent, alias, and concrete model includes
`ixway_ingress_dialects`, whose values are `anthropic`, `openai_chat`,
`responses` and/or `gemini`. Clients should filter on that field rather than treating
`claude`/`anthropic` or another model-name prefix as protocol metadata. The
field describes accepted chat ingress only; it does not promise raw
passthrough, `count_tokens`, legacy Completions, tools, or vision.

The catalogue is deterministic, but clients must not treat the first row as a
default. An operator may declare one alias or intent per ingress dialect:

```elixir
config :ixway, Ixway.Gateway,
  catalog_defaults: %{
    anthropic: "claude-ixway-general",
    openai_chat: "ixway/general",
    responses: "ixway/general"
  }
```

Those entries publish `ixway_recommended: true` and the applicable dialects in
`ixway_default_for`. Without a declaration, a harness must require an explicit
choice. Backend model patterns are rejected at load. Omit `models` to follow a
logical provider's llm_db catalogue, or list literal IDs to narrow it. A
dialect-only passthrough backend has no provider catalogue and must list the
IDs it serves. Such backends remain providerless for pricing and accounting
even when their compatible transport can be inferred.

The Gateway settings UI shows the effective discoverable-model count and
structured `empty_model_catalogue` or `missing_catalog_default` warnings. A
successful `PUT /api/admin/settings/gateway.topology` returns the same status
under `data.catalogue`; these diagnostics do not turn a routing-valid topology
into a validation error and do not change `/readyz`. Explicit backend model IDs
are discoverable. Concrete aliases or intents are the preferred stable
client-facing IDs, and `catalog_defaults` should name one for every enabled
ingress dialect.
After a topology change, downstream consumers may need to refresh their
authenticated catalogue or connection before the new entries and defaults are
visible.

Registry reads normalize old backend structs retained by development hot-code
reload and heal the ETS value in place. Restart after topology or config
changes so every registry table and capability declaration is rebuilt; a stale
struct should degrade to its legacy defaults, never turn `/v1/models` into a
500.

Development disables detailed Phoenix exception responses. Gateway and
telemetry exceptions use a sanitized JSON boundary, and capture/persistence
redacts model keys, telemetry keys, provider credentials, cookies, session
headers, and configured provider HTTP headers. Rotate any development key that
was previously reflected by Plug.Debugger.

After adding or changing backends, preview and refresh
[provider pricing](configure/pricing.md#refreshing-provider-pricing) to load
eligible catalogue rates for the models each backend serves. Supply reviewed
rates for custom models. Bedrock Converse reports uncached input, cache reads
and cache writes separately. Ixway uses the reported write duration when AWS
supplies it. A legacy combined cache count cannot identify the billed meter
and leaves the request UNPRICED. [AWS prompt caching](https://docs.aws.amazon.com/bedrock/latest/userguide/prompt-caching.html)

The builder and runtime use the architecture-specific APK locks in
`deploy/wolfi`. Review OTP changes together with `.tool-versions` and qualify
the finished source build on both native architectures.

Compose runs migrations and the server with a read-only filesystem, no Linux
capabilities, and `no-new-privileges`. The writable `/tmp` is temporary, while
the `ixway-cache` volume at `/opt/ixway/.cache` keeps pinned model/tokenizer
downloads across restarts. Keep `RELEASE_TMP` on a writable temporary path. A
custom model cache outside that volume needs its own writable mount.

## Pulling and starting a published image {: #pulling-and-starting-a-promoted-image}

Each release publishes a signed image for amd64 and arm64 at
`ghcr.io/ixway-labs/ixway`, tagged with its version and `latest`; no registry
login is needed. With it, the checked-in Compose stack installs from packaging
alone. It includes PostgreSQL, waits for readiness, runs migrations once, then
starts the non-root ixway image. It needs Docker Compose 2.30 or later. The
[homelab quickstart](https://docs.ixway.ai/quickstart-homelab.html) walks
through the same install up to a first request.

The release tag you check out picks the version. This checks out the newest
release and copies the settings files, readable only by you. To run another
release, check out its tag instead, for example `git checkout v2026.12.2`.

```sh
git clone https://github.com/Ixway-Labs/ixway
cd ixway
git checkout "$(git tag --list 'v*' --sort=-version:refname | grep -v -- -rc | head -n 1)"
cd deploy
cp .env.example .env
cp ixway.env.example ixway.env
chmod 600 .env ixway.env
```

Then select the matching image, generate the secrets and set the public
address. Change the first two lines for a host that others reach, for example
`https://ixway.example.com` and `ixway.example.com`. `IXWAY_PUBLIC_URL` is the
origin in every generated link and `PHX_HOST` is its host name; anything but
loopback needs [HTTPS](#public-origin-and-https).

```sh
public_url=http://localhost:4000
public_host=localhost
sed -i.bak \
  -e "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$(openssl rand -hex 24)|" \
  -e "s|^COMPOSE_FILE=.*|COMPOSE_FILE=compose.yaml|" \
  -e "s|^IXWAY_IMAGE_TAG=.*|IXWAY_IMAGE_TAG=$(git describe --tags --exact-match --exclude '*-rc*' | sed 's/^v//')|" \
  .env
sed -i.bak \
  -e "s|^SECRET_KEY_BASE=.*|SECRET_KEY_BASE=$(openssl rand -base64 64 | tr -d '\n')|" \
  -e "s|^IXWAY_ADMIN_TOKEN=.*|IXWAY_ADMIN_TOKEN=$(openssl rand -hex 32)|" \
  -e "s|^IXWAY_ENCRYPTION_KEYS=.*|IXWAY_ENCRYPTION_KEYS={\"deployment-v1\":\"$(openssl rand -base64 32)\"}|" \
  -e "s|^IXWAY_PUBLIC_URL=.*|IXWAY_PUBLIC_URL=$public_url|" \
  -e "s|^PHX_HOST=.*|PHX_HOST=$public_host|" \
  ixway.env
rm -f .env.bak ixway.env.bak
```

Back up `ixway.env` separately from the database: its encryption key protects
stored credentials. To pin a digest instead of a version, set
`IXWAY_IMAGE_REF=ghcr.io/ixway-labs/ixway@sha256:…` in `.env`; it takes
precedence over `IXWAY_IMAGE` and `IXWAY_IMAGE_TAG`.

Compose publishes Ixway on `127.0.0.1:4000`. If another program uses that
port, first [set another host port](https://docs.ixway.ai/troubleshooting.html#another-port).
Then pull the images, start the stack and wait until Ixway answers:

```sh
docker compose config --quiet
docker compose pull
docker compose up -d
tries=0
until curl -fs --max-time 5 "http://$(docker compose port ixway 4000 2>/dev/null)/readyz?surface=application"; do
  tries=$((tries + 1))
  if [ "$tries" -ge 36 ] ||
      docker compose ps -a --format '{{.Service}} {{.State}} {{.ExitCode}}' | grep -q '^migrate exited [1-9]'; then
    echo 'ixway is not ready. Container states and recent logs:'
    docker compose ps -a
    docker compose logs --tail 30 migrate ixway
    break
  fi
  sleep 5
done
```

The loop ends when it prints `{"status":"ready"}`. Next,
[create the owner](#accounts-and-project-access) and sign in, as steps 5 to 8
of the [homelab quickstart](https://docs.ixway.ai/quickstart-homelab.html#install)
show.

In both workflows the listener remains bound to host loopback and needs a
TLS-terminating reverse proxy for remote clients. PostgreSQL persists in the
named `postgres-data` volume. An external managed database can replace the
bundled service with a small Compose override that supplies `DATABASE_URL`;
keep credentials out of the checked-in files.

The bundled PostgreSQL service sets its shared-memory mount maximum to
512 MiB, configurable through `POSTGRES_SHM_SIZE` in `deploy/.env`.
This is separate from a container RAM cap and from `shared_buffers`;
raising either of those does not resize `/dev/shm`.
The mount maximum is not reserved at startup, but pages used there consume
memory and must fit the database/container/host budget.
Changing it requires recreating the PostgreSQL container with its retained
volume. An earlier memory investigation found repeated Derive and Tokenize
allocation failures at Docker's 64 MiB default, and no stored errors in those
workers or Repin at 512 MiB.
The larger allocation still left derivation debt and delayed maintenance;
it is a tested default, not a sustained-capacity guarantee
([ADR-0167](adr/architecture-decisions.md#adr-0167)).

```sh
MIX_ENV=prod mix deps.get --only prod
MIX_ENV=prod mix assets.setup
MIX_ENV=prod mix compile --warnings-as-errors
MIX_ENV=prod mix assets.deploy
MIX_ENV=prod mix release
PHX_SERVER=true DATABASE_URL=ecto://... SECRET_KEY_BASE=... _build/prod/rel/ixway/bin/ixway start
```

`PORT` (default 4000) is the listen port. `IXWAY_PUBLIC_URL`, or `PHX_HOST`
when it is unset, is the origin in generated links; see
[Public origin and HTTPS](#public-origin-and-https). `priv/runtime.exs`
(loaded by `config/runtime.exs`) owns the environment policy. The release
templates in `rel/` (`vm.args.eex`, `env.sh.eex`) are picked up by `mix release`
automatically — no `releases()` entry in `mix.exs` is needed or present.

The release exposes `Ixway.Release.migrate/0`, so an assembled artifact can
migrate its database before it starts:

```sh
DATABASE_URL=ecto://... _build/prod/rel/ixway/bin/ixway eval "Ixway.Release.migrate()"
```

Versions, verified builds and evaluating a candidate image are described in
[versions and verified builds](#versions-and-verified-builds).

The listener is plaintext HTTP/1.1 — TLS is assumed terminated upstream. Note
what that implies for connection counts: every client stream is its own TCP
connection.

### Upgrading the bundled Postgres

#### PostgreSQL 18 to 19

The bundled PostgreSQL 19 image stores its cluster under
`/var/lib/postgresql/19/docker`. It refuses the existing PostgreSQL 18
cluster on the retained `/var/lib/postgresql` mount. To continue running 18
while you prepare the upgrade, create `compose.keep-pg18.yaml`:

```yaml
services:
  postgres:
    image: postgres:18-alpine
```

Use it after `compose.yaml` (and alongside the existing image or environment
overrides) on the original Compose project. For a logical upgrade:

1. Close admission and verify [observation durability](management.md#observation-durability).
   Stop the application and other writers. Use PostgreSQL 19 client tools to
   dump roles and application databases from 18. Keep the dumps, the original
   volume and the deployment keyring.
2. Start 19 on a fresh named volume using a temporary cluster administrator
   whose role is absent from the dump. Restore roles first, then application
   databases with ownership and grants. Stop on the first restore error and
   analyze the restored databases. Select the new volume using a separate
   Compose override. For example, after creating `ixway-postgres-19`:

   ```yaml
   volumes:
     postgres-data:
       external: true
       name: ixway-postgres-19
   ```

3. Verify the restored roles, keyring decryption, admission authority, pending
   jobs, and the same audit scope. Compare ledger chains, receipt digests and
   sampled reconstructed body digests. Reopen admission after application
   readiness and these checks pass.

For rollback, stop writes on 19, take a backup of the target if its new writes
need investigation or reconciliation, then start with the 18 image and the
original volume. Drop the new-volume override from the Compose invocation.
The restored 18 service has no writes from after cutover to 19.

Review server settings independently of the logical dump. PostgreSQL 19 removed
`io_workers`, changed lock capacity per `max_locks_per_transaction` unit, and
disables JIT by default. `wal_compression=on` now selects the best available
algorithm. Choose an explicit algorithm where that behavior matters.
[PostgreSQL 19 migration notes](https://www.postgresql.org/docs/19/release-19.html#RELEASE-19-MIGRATION)
cover the compatibility changes. The [database comparison lane](workload-qualification.md#compare-postgresql-major-versions)
reuses the same Ixway release across both major versions.

#### Moving an existing 17 volume to 18

The historical 17-to-18 procedure uses `compose.keep-pg18.yaml` to
select the 18 image (ADR-0147). From 18 the image keeps its cluster one
level down, in `/var/lib/postgresql/18/docker` beneath a volume mounted at
`/var/lib/postgresql`. So pulling a `compose.yaml` with the new image
upgrades nothing by itself. The 18 container finds the 17 cluster in
`postgres-data` and keeps restarting with an error that names it. `migrate` and
`ixway` wait on it and never start, so nothing starts empty and nothing is
lost.

Move the data with a dump and a restore. The gateway is down for as long as
it takes to read the database and write it back, mostly the captures.

```sh
cd deploy
docker compose down                     # stops the stack; volumes stay
project=$(docker compose config | sed -n 's/^name: //p')
old=$(docker volume ls -q --filter label=com.docker.compose.project="$project" \
  --filter label=com.docker.compose.volume=postgres-data)

# 1. Dump from a Postgres 17 server started on the old volume.
docker run -d --name ixway-pg17 -v "$old":/var/lib/postgresql/data postgres:17-alpine
until docker exec ixway-pg17 pg_isready -U ixway -q; do sleep 1; done
docker exec ixway-pg17 pg_dump -U ixway -d ixway -Fc > ixway-pg17.dump
docker stop ixway-pg17 && docker rm ixway-pg17

# 2. Keep the 17 cluster in a volume of its own, then empty postgres-data.
docker volume create ixway-postgres-17
docker run --rm -v "$old":/from -v ixway-postgres-17:/to alpine cp -a /from/. /to/
docker volume rm "$old"

# 3. Start 18 on a fresh volume, restore, refresh statistics, start the rest.
docker compose -f compose.yaml -f compose.keep-pg18.yaml up -d --wait postgres
docker compose -f compose.yaml -f compose.keep-pg18.yaml exec -T postgres pg_restore -U ixway -d ixway --exit-on-error < ixway-pg17.dump
docker compose -f compose.yaml -f compose.keep-pg18.yaml exec postgres vacuumdb -U ixway -d ixway --analyze-only
docker compose -f compose.yaml -f compose.keep-pg18.yaml up -d
```

Keep `ixway-pg17.dump` and the `ixway-postgres-17` volume until the
upgraded gateway has run for a while. `mix ixway.audit` against it is a good
check. To go back to 17, losing whatever was written on 18, put the kept
cluster back and start the previous release's `compose.yaml`:

```sh
docker compose down
project=$(docker compose config | sed -n 's/^name: //p')
old=$(docker volume ls -q --filter label=com.docker.compose.project="$project" \
  --filter label=com.docker.compose.volume=postgres-data)
docker volume rm "$old"
docker volume create --label com.docker.compose.project="$project" \
  --label com.docker.compose.volume=postgres-data "$old"
docker run --rm -v ixway-postgres-17:/from -v "$old":/to alpine cp -a /from/. /to/
git checkout <previous release> -- compose.yaml
docker compose up -d
```

Both directions were tested against a throwaway stack, the upgrade including
the refusal it starts from.

- **Staying on 17 for now.** Nothing ixway runs needs 18 yet. Override
  **both** the image (`postgres:17-alpine`) and the mount
  (`postgres-data:/var/lib/postgresql/data`). A 17 image on the new mount
  does not refuse the old volume the way 18 does: it initializes an empty
  cluster in a `data` directory beside the old one, and `migrate` then
  builds an empty ixway on it.
- **An external or managed Postgres** upgrades by its own procedure. No
  migration depends on the major version.
- **`pg_upgrade`** is faster on a large database. It needs both majors'
  binaries in one container, and a new 18 cluster must be initialized with
  `--no-data-checksums` to match a 17 cluster that has none. The dump and
  restore above is the path this page has tested. It also leaves the new
  cluster with data checksums, which 18 turns on by default.

## Versions and verified builds {: #versions-and-verified-builds}

Ixway uses a UTC calendar version that is also valid SemVer. The checked-in
Mix version and the [changelog](https://github.com/Ixway-Labs/ixway/blob/main/CHANGELOG.md)
identify a build, and a source archive from a release tag builds with the
same version without Git.

| Build | Form | Example |
|---|---|---|
| Release | `YEAR.MONTH.NUMBER`, numbered from 1 within the UTC month | `2026.12.1` |
| Release candidate | `YEAR.MONTH.NUMBER-rc.N` | `2026.12.1-rc.1` |

Months and numbers are unpadded, so the first January release is `2027.1.1`,
not `2027.01.1`. Releases are cut on demand; the
[release process](releasing.md) covers tags, signatures and the SDK bundle.

Settings shows the running version at the foot of its navigation, linked to
its changelog. The installation checks its running version every five minutes
and publishes one Notifications entry the first time it sees a new version.

### Verified container builds

`scripts/build-container.sh` builds the root Dockerfile from signed Wolfi APK
locks, exercises the packaged release (its NIFs, streaming gateway, database
and distribution) under non-root, read-only limits, and scans the exact OCI
index. It needs apko 1.5.3, a native Linux Docker engine with a containerd
image store, Buildx and Grype 0.122.1:

```sh
CONTAINER_PLATFORM=linux/arm64 bash scripts/build-container.sh ixway:qualification
```

The image carries each shipped dependency's license and notice files under
`/usr/share/doc/ixway/third-party`, beside the gateway's `LICENSE` and
`NOTICE`, and the base packages' licenses and written source offer under
`/usr/share/doc/ixway/base-image/`.

To evaluate a candidate on two hosts, build a bundle from a full commit on one
native Linux host, then load and qualify it on a second with the same commit
and an independently obtained index digest. No registry login or tag is
needed, and neither step publishes anything:

```sh
revision=$(git rev-parse HEAD)
scripts/evaluate-container build "$revision" linux/amd64 /var/tmp/ixway-candidate
cat /var/tmp/ixway-candidate/index-digest
# on the second host, from a checkout of the same commit:
scripts/evaluate-container qualify "$revision" linux/amd64 /var/tmp/ixway-candidate "$digest" /var/tmp/ixway-workload
```

The second host writes `qualification.json` beside both reports. An
interrupted check leaves an incomplete record; use a fresh output directory
for each attempt.

Pull a published release by its version tag or digest; `latest` follows the
newest release. [Releasing](releasing.md#verify-a-release) shows how to
verify its signature and contents. Pin a digest for reproducible deployments.

## Public origin and HTTPS

Every absolute link Ixway generates uses one origin: sign-in and invite links
(including those in the operator mailbox), harness base URLs on Connect a
harness, and every other generated URL. Set it whole with `IXWAY_PUBLIC_URL`
in `deploy/ixway.env`:

```sh
IXWAY_PUBLIC_URL=https://ixway.example.com   # behind an HTTPS proxy
IXWAY_PUBLIC_URL=http://localhost:4000       # loopback, no proxy
```

The value is an `http://` or `https://` origin with an optional port and no
path, query or credentials; anything else stops the release at boot. Without
it, links use `https://PHX_HOST` on port 443, which assumes an HTTPS proxy in
front.

**The rule: HTTPS for anything but loopback.** Plain HTTP works only on
`localhost` and `127.0.0.1`. The release redirects plain-HTTP requests for any
other host to HTTPS, and sign-in links carried over plain HTTP can be read on
the way. Put an HTTPS proxy in front of a LAN or Internet install (for example
Caddy, nginx or `tailscale serve`) and set `IXWAY_PUBLIC_URL` to its
`https://` origin. When the origin is neither HTTPS nor loopback, the release
logs a warning at boot.

A mail provider is optional either way. Without one, the operator mailbox
below delivers sign-in links, and they carry this origin.

## Mail and the first account

With `MAILER_ADAPTER` unset (or `log`), Ixway keeps account mail in a
private, in-memory operator mailbox so a standalone installation can bootstrap
without a mail provider. Request a sign-in link at `/users/log-in`, then take
the message from the node that handled the request:

```sh
docker compose exec ixway /opt/ixway/bin/ixway rpc \
  'Ixway.Release.take_local_mail("owner@example.com") |> IO.inspect()'
```

The operator mailbox retains the latest message per recipient for five minutes,
up to 128 recipients. Reading a message removes it, and a restart clears the
mailbox. Treat release-shell command output as a sign-in credential and keep it
out of log stores and support bundles. Sign-in, email change and MCP
credential-entry token paths are excluded from the normal Ixway request logs. Configure equivalent filtering for
any reverse proxy or ingress log you operate;
[keep credentials out of access logs](team-self-hosting.md#access-logs) has an
Nginx and a Caddy configuration and a check that uses synthetic markers.

To send for real, name one of `resend`, `brevo`, `postmark`, `sendgrid`, or
`mailgun` in `deploy/ixway.env`:

```text
MAILER_ADAPTER=resend
MAILER_API_KEY=...
MAILER_FROM=Ixway <ixway@your-domain.example>
# MAILER_DOMAIN=your-domain.example   # mailgun only
```

Delivery goes over the Req client `config/prod.exs` already configures, so no
new dependency is involved — which is also why SMTP and SES are *not* offered:
both would pull in `gen_smtp` or `ex_aws` for a surface nothing else here
uses. Adding another Swoosh API adapter changes the policy in `priv/runtime.exs`.
`MAILER_FROM` is required rather than defaulted because every provider rejects
or junks mail from a sender it has not verified. An unknown `MAILER_ADAPTER`,
or a named provider missing its key, raises at boot — that is a stated
intention that cannot be honoured, unlike an absent one.

A provider that rejects a delivery no longer strands the account either:
registration retains the pending account, logs a sanitized failure reason, and
says on the login page that the link can be requested again. Failed requests
consume the shared delivery budget; repeated attempts may need to wait fifteen
minutes. Provider responses and credentials are not included in this failure log.

## The feedback relay and how to turn it off {: #feedback-relay}

The **Feedback and bugs** form sends a report to Ixway Labs only when a person
submits it. Before submitting, they can open **Preview submission JSON** to read
exactly what it contains; previewing is optional. The server, not the browser,
relays the report to `https://ixway.ai/api/feedback` by default. A report
carries the type, the details the reader wrote, the page and, for a bug,
display mode and error counts, plus this installation's release version and
deployment kind. The form never sends anything in the background.

Feedback is separate from aggregate platform usage counters, which have their
own settings and send nothing unless a maintainer endpoint is configured; see
[Platform usage measurements](configure/data-and-privacy.md#platform-usage).

To turn sending off, set an empty value in `deploy/ixway.env` and restart:

```sh
IXWAY_FEEDBACK_URL=
```

The form then offers only to copy the report. Set another `http(s)` URL,
without credentials, query or fragment, to relay reports to your own
receiver; any other value stops the release at boot. Leaving the variable
unset keeps the ixway.ai default.

## File descriptors: the budget per stream

Every proxied stream holds **two sockets for its entire generation** — the
client accept and the upstream egress connection — and generations run tens of
seconds to minutes. The per-node budget:

```
fds ≈ (concurrent streams × 2)
    + POOL_SIZE + QUERY_POOL_SIZE    # primary 56 + query 3 at current defaults
    + egress pool idle connections   # lazily opened, up to size × count per origin
    + epmd + dist ports              # ~2, plus one per clustered peer
    + ~100                           # files, code paths, logs, headroom
```

So ~2,100 fds for 1,000 concurrent streams; ~20,200 for the admission valve's
default 10,000 ceiling. Two independent caps apply and the lower one wins:

- **OS `ulimit -n`.** `rel/env.sh.eex` raises the soft limit to the hard limit
  at every start and warns loudly on stderr if the result is below
  `IXWAY_MIN_FDS` (default 8192). It warns rather than exits so `bin/ixway
  remote` still works mid-incident. The **hard** limit can only come from the
  supervisor: systemd `LimitNOFILE=65536`, docker
  `--ulimit nofile=65536:65536`, or `/etc/security/limits.conf`.
- **BEAM `+Q` (port table).** Set to 262,144 in `rel/vm.args.eex` (~128k
  streams) so it is never the binding cap; `+P` (process table) is 1,048,576
  for the same reason. Both are cheap — comments in that file carry the
  per-flag reasoning.

**What hitting it looks like:** `:emfile` in accept or connect errors, upstream
attempts failing instantly, log lines mentioning `emfile` — while CPU and
memory look fine. If you see that, check `ulimit -n` for the *running* process
(`cat /proc/<pid>/limits` on Linux) before debugging the network.

## Egress pool sizing: streams per origin = size × count

Finch pools are per-`{scheme, host, port}`, HTTP/1 carries one request per
connection, and a stream holds its connection for the whole generation. So
**concurrent streams per upstream origin = pool size × pool count**, and nearly
all traffic converges on one or two origins. HTTP/1-only is deliberate
(finch#265 — mixed-ALPN pools fail on >64 KB bodies); do not "fix" it to h2.

| Path | Config | Default | Streams/origin |
|---|---|---|---|
| Passthrough | `IXWAY_EGRESS_POOL_SIZE` / `_COUNT` (or the `egress.pool_*` settings; `config :ixway, :egress_pool` bootstraps them) | 800 × 1, 1 s checkout | 800 |
| Translation | `IXWAY_TRANSLATION_POOL_SIZE` / `_COUNT` (over `config :req_llm` `stream_pool_size`, `stream_pool_count`, `stream_pool_timeout`) | 128 × 1, 2 s checkout | 128 |

Prefer one large shard to several small ones. Finch picks a shard at random
for each request, and a stream holds its connection for minutes, so shards
never rebalance. With several shards, a request can find its shard full
while other shards sit idle. At 200 × 4, about 7% of requests hit a full
shard at 90% load. At 8 × 16, about 25% did at 75% load, so effective
translated capacity was about 60 rather than 128. Checkout happens once per
request, not once per chunk, so a single pool process is not the bottleneck.

Connections open lazily, so a generous ceiling costs nothing until used —
size for your peak, not your average. The short checkout timeouts are
load-bearing: a saturated pool must surface in about a second as
`:pool_saturated` → **529 + Retry-After, never a backend cooldown** (cooling
a healthy backend for our own full pool used to convert overload
into repeating 15 s windows of non-retryable 404s).

**What hitting it looks like:** 529 responses with `[:ixway, :gateway,
:attempt]`-level errors classified `:pool_saturated`, while the backend itself
is healthy and serving its in-flight streams fine. The fix is raising
`size × count` (and the fd budget above to match), not failing over.

## Postgres pool and derive concurrency are coupled

`POOL_SIZE` is shared by everything off the hot path: Oban's workers, the
observation-plane Writer's pinned batch checkout and its storage connections,
Oban's plugins, Overview
reconciles, retention sweeps, and LiveView reads. Production's Oban slots are
stated in `priv/runtime.exs`, loaded by `config/runtime.exs`: `default: 10`, `derive:
DERIVE_CONCURRENCY` (default 20), `intel`, `route_advisory`, `system_one` and
`inference_batch` at 2 each, and `efficiency` and `extract` at 1 — 40 at the
defaults. `extract` is counted on every node: it starts paused where no
labeling backend is named and resumes when one is saved in Settings, so the
pool is sized for it either way. Every running job can hold a pool
connection. So does each of the writer's storage connections: a settled
batch's blocks and captures are stored across `IXWAY_OBSERVE_WRITE_CONCURRENCY`
connections at once (default 4, ADR-0143), with its two rollup upserts
beside them. The default `POOL_SIZE` is therefore **the sum of those slots,
plus the write concurrency and two, plus 10** (56 at the defaults),
recomputed when either variable changes. Set `POOL_SIZE` yourself only to go
above that rule:

```
POOL_SIZE ≥ Oban slots + write concurrency + 2 + ~10 (writer + plugins + web + headroom)
```

The writer is one process per node, so its busy fraction is the node's
settlement ceiling; `ixway_observe_writer_seconds` says where its time goes
(`docs/metrics.md`). Raise `IXWAY_OBSERVE_WRITE_CONCURRENCY` when `storage`
dominates the batch and Postgres has room. It is read per batch, so a value
saved in the settings UI takes effect at once, but it does not resize the
pool.

Mind Postgres's `max_connections` (100 by default): every node opens its own
primary pool and a separate analytical `QUERY_POOL_SIZE` (default 3, unless
`QUERY_DATABASE_URL` points elsewhere). Both, plus other clients, must fit.

### PgBouncer and the connection budget

The bundled deployment connects directly to Postgres. An external PgBouncer
can share a smaller number of primary server connections across gateway nodes
using transaction pooling. Oban uses the BEAM `PG` notifier, and observation's
reference/accretion locks are transaction-scoped. Keep statement pooling out of
this path: settlement and derivation require multi-statement transactions.

Analytical connections are direct by default. To pool them too, set
`QUERY_POOL_MODE=transaction` and give `QUERY_DATABASE_URL` its own
PgBouncer database alias and a login with only the reporting read privileges
it needs. Cap this alias separately from the primary pool so long reports
cannot exhaust the gateway's server connections. For example:

```sh
DATABASE_URL=ecto://...@pgbouncer:6432/ixway
QUERY_DATABASE_URL=ecto://...@pgbouncer:6432/ixway_query
QUERY_POOL_MODE=transaction
```

In transaction mode, Ixway sets read-only, statement and idle transaction
timeouts, work memory and JIT policy inside each analytical transaction.
That policy travels with the work on backend reassignment and ends on commit
or rollback. The tool and report query surfaces use this boundary. Trusted
application integrations that call the analytical repo directly must use
`Ixway.QueryRepo.read_transaction/2` around each read. Keep the query URL
direct if those callers rely on session defaults. The shared read service
also applies its read policy inside each transaction, before binding tenant
authority.

Choose `POOL_SIZE`, `QUERY_POOL_SIZE` and worker ceilings using the budget
above. Proxying either repo does not resize its client pool. For migration and
session-based maintenance commands, supply a direct `DATABASE_URL` so an
advisory lock stays with its session.

Use a PgBouncer release that supports protocol-level prepared statements and
set a nonzero `max_prepared_statements`; the workload lane tests 200. Postgrex's
normal named statements can then survive backend rotation. SQL `PREPARE`,
session advisory locks and session `SET` state have different compatibility
rules. The derivation/storage `SET LOCAL synchronous_commit` applies inside
its transaction. See the [feature map](https://www.pgbouncer.org/features.html)
and [configuration reference](https://www.pgbouncer.org/config.html).

Size server pools across **all** pooler instances, databases and roles.
`default_pool_size` is per database/user pool, while `max_db_connections` is per
PgBouncer database entry. A separate pooler per gateway still multiplies server
connections; use a shared endpoint when the goal is one organization-wide cap.

For example, with 100 Postgres connections and eight reserved for other clients,
fully opened 30+3 pools fit two gateway nodes. A shared cap of 12 primary server
connections plus three direct analytical connections per node fits 26 nodes
in that **connection budget**. This arithmetic does not establish CPU, memory,
WAL, lock, provider or request-throughput capacity. Pooling moves waiting into
another queue and adds a shared service; it does not reduce a request's SQL or
write amplification. Use the [owned workload comparison](workload-qualification.md#compare-transaction-pooling)
to measure useful completed/settled work and report the pooler's resource cost.

Compare smaller direct pools at the same offered load before adding a pooler.
Preserve the worker/writer budget above and qualify checkout waits, background
maintenance and settlement/derive debt. A reduced-worker synthetic fixture
does not establish an appropriate production pool size.

The Writer tells a pool checkout timeout apart from "Postgres unreachable" and
waits a busy pool out, with the batcher's backpressure and the observe-queue
watermarks below governing what happens upstream.

Raise `DERIVE_CONCURRENCY` when the `oban_jobs` available backlog grows under
sustained traffic (derivation is one job per settled request).
An undersized pool does not fail loudly: it queues the Writer's commits
behind derive jobs, which lowers the observation drain rate, which pushes the
producer queue toward its watermarks below — the symptom shows up two systems
away from the cause.

The request path never queries this pool, but saturation can still refuse new
proxy requests indirectly: observation backlog trips admission, and key authority
expires when off-path refreshes cannot complete. Existing admitted requests
do not wait on database queries. Watch freshness and shed signals as well as
pool wait time.

## Space for observation findings updates

`gateway_requests` reserves 20% of newly filled heap pages (`fillfactor=80`).
Its cache and waste window indexes use BRIN summaries, so deriving those
findings can use heap-only tuple (HOT) updates instead of rewriting entries in
all the ledger's indexes. Waste summaries include the waste values as well as
time; a time-only summary can make sparse waste reads substantially costlier.
HOT still requires free space on the row's page. Other indexes and identity
updates retain their existing contracts.

The migration builds and verifies both replacement indexes concurrently before
retiring the old indexes. A cancelled build can be retried: an invalid remnant
is rebuilt, while an unexpected valid definition refuses the migration. Brief
DDL locks still apply. Rollback creates the original B-tree indexes first and
restores `fillfactor=100`.

There is no automatic heap rewrite or production backfill. Full existing pages
benefit gradually through normal maintenance and new writes. Reserved space
increases heap/storage and buffer needs, and BRIN reads can visit more pages;
keep autovacuum enabled and monitor `n_tup_hot_upd`, table/index sizes, WAL,
derivation debt and report latency. Lower fillfactor is not a capacity claim or
a reason to run `VACUUM FULL` on a serving database. The bounded
[index experiment](workload-qualification.md#compare-observation-findings-indexes)
measures the write/read tradeoff separately from application qualification.

## Postgres's WAL settings decide most of the observation plane's write volume

The plane writes rows into indexes keyed by content hashes: block rows,
attributions and message blocks. Those arrive in random order. Postgres
writes a full-page image of each index page the first time it is modified
after a checkpoint. With the defaults (`max_wal_size` 1 GB, which triggers
a checkpoint every few seconds under load, and `wal_compression` off), those
images are most of the WAL.

Measured on the benchmark harness's load lane, capture on, same ixway build, 1,000
concurrent sessions (~128 requests/s of 500 KB bodies):

| Postgres settings | WAL per settled request | WAL rate |
|---|---|---|
| Defaults | 500 KB | 64 MB/s |
| `max_wal_size = '16GB'`, `checkpoint_timeout = '15min'`, `wal_compression = 'lz4'` | 179 KB | 23 MB/s |

Full-page images across the run fell from about a million to 409.

- **What to set.** A deployment that captures bodies, or runs at hundreds of
  requests a second either way, should raise `max_wal_size` and
  `checkpoint_timeout` from their defaults and turn `wal_compression` on.
  `lz4` needs Postgres 15; `on` (pglz) works from 9.5.
- **What it costs.** Fewer checkpoints mean more WAL to replay after a
  crash, so recovery takes longer. `pg_wal` also needs room for
  `max_wal_size`. Compressing full-page images costs a little CPU, less with
  lz4.
- **Replicas.** Size these for your recovery target and your replica's
  apply rate, not for this lane.

## Postgres 18's I/O method and data checksums

Two of Postgres 18's defaults cost ixway time. Measured on the same lane,
same build, at 1,000 concurrent sessions:

| Postgres | `io_method` | Data checksums | Postgres execution per settled request |
|---|---|---|---|
| 17.10 (two runs) | — | off | 5.52 ms, 5.56 ms |
| 18.6 | `sync` | off | 5.57 ms |
| 18.6 | `sync` | on | 5.60 ms, 6.17 ms |
| 18.6 | `worker` (the default), 3 workers | on | 7.38 ms |
| 18.6 | `worker`, 16 workers | on | 6.66 ms |

- **`io_method`.** `worker` hands every read to an I/O worker and waits for
  it, including the single-block reads of an index scan. The observation
  plane's heaviest reads probe `content_blocks` once per block, and their
  pages are mostly in the OS page cache, so the round trip is most of the
  read's cost. Derive's input read went from 1.5 ms to 2.4 ms. Sixteen
  workers left it at 2.2 ms, so the handoff costs, not the size of the pool.
  18's asynchronous reads speed up sequential scans, bitmap heap scans and
  vacuum, which these reads are not. The bundled Compose stack therefore
  sets `io_method = sync`, which is how 17 reads. A host whose data does
  not fit in memory, on storage with real latency, may do better with
  `worker`, or with `io_uring` on Linux. Docker's default seccomp profile
  blocks `io_uring`.
- **Data checksums** are on for any cluster 18 initializes, including one
  restored into by the upgrade above. On this lane they cost nothing
  measurable: 5.60 ms with them in the run that repeated, 5.57 ms without.
  They detect storage corruption that would otherwise go unnoticed, so the
  stack keeps them on. To go without them,
  initialize the cluster with `POSTGRES_INITDB_ARGS=--no-data-checksums`.
- **With `sync`**, with or without checksums, 18 measured the same as 17
  on this lane. Nothing measured here got faster with 18. At 2,000
  sessions, where the lane buckles, the count of degraded observations
  varied too much between repeats of one configuration to rank them: 17
  alone ranged from 4,702 to 5,896.

## What a Postgres crash can cost the observation plane

Block and capture storage, and every derive job's writes, commit with
`synchronous_commit = off` (ADR-0146). Each is vouched for by a later
synchronous commit: the derive jobs the writer inserts after storage, and
Oban marking the job complete. WAL is flushed in order, so a crash can lose
them only together with that later commit. At most `wal_writer_delay` of
them is at risk (200 ms by default).

What that costs is a request settled without its observation, which
`mix ixway.audit`'s derivation coverage reports, or a derive job that runs
again. The ledger and the rollups still wait for every commit, so no billed
row is ever lost this way.

## Captures are partitioned by day

`raw_captures` has a partition per day of `inserted_at`, plus a
`raw_captures_history` partition holding the table as it stood before the
change and a default partition (ADR-0146).

- **Who creates the partitions.** The daily retention sweep creates a week
  of days ahead and drops every day older than `retention.raw_capture_days`
  whole. A capture no day covers lands in the default partition and is moved
  into its day when that day is created, so a missed sweep never loses a
  write.
- **Dump and restore** tools see one table per partition. Restore the parent
  with its partitions, not a partition alone.

## The shed valve and the observe queue: watermarks and their telemetry

Two layered defenses keep overload from becoming an OOM. Their thresholds
are deliberately ordered — the valve's observe trip sits *below* the queue's
drop watermark, because shedding new work beats dropping observations for
money already spent.

**The shed valve** (`config :ixway, Ixway.Gateway.Admission`) refuses new chat
requests with 529 + Retry-After *before their bodies are read*:

| Trip | Default | Telemetry |
|---|---|---|
| Node in-flight ceiling | `max_in_flight: 10_000` | `[:ixway, :gateway, :shed]`, reason `:node_saturated` |
| Observe backlog | `max_observe_pending: 20_000` | `[:ixway, :gateway, :shed]`, reason `:observe_backlog` |

`:infinity` disables a signal. `:node_saturated` firing means the node is
genuinely at its concurrency ceiling — add nodes or raise the ceiling *and*
the fd/pool budgets that back it. `:observe_backlog` firing means settlement
is outrunning the Postgres drain — look at `POOL_SIZE`/`DERIVE_CONCURRENCY`
and database health, not at traffic.

**The observe producer queue** (`config :ixway, Ixway.Observe.Pipeline`)
applies watermarks to its internal buffered envelopes and body bytes, degrading
before dropping. Mailbox, processor, Writer and derive work lie outside that
byte account; these settings do not cap total observation-plane memory:

| Watermark | Default | Behavior | Telemetry |
|---|---|---|---|
| Degrade | 10,000 envelopes / 256 MB | strips request bodies + chunk timings from new envelopes — billing survives, replay fidelity (blocks, capture) is sacrificed | `[:ixway, :observe, :envelope_degraded]` |
| Drop | 50,000 envelopes / 1 GB | envelope dropped loudly, counted as settled so `sync/0` cannot hang | `[:ixway, :observe, :envelope_dropped]`, reason `:queue_full` |

A degraded request's row records `request_body_shed = true`: it keeps usage
and cost but has no blocks, and `mix ixway.audit` reports it under "unlabelled
prefix breaks" as shed rather than as a body shape to re-walk — nothing was
stored, so `mix ixway.reingest --rewalk` cannot recover it.

A trickle of `envelope_degraded` during a burst is the system working as
designed. *Any* `envelope_dropped` with reason `:queue_full` is billing data
lost — treat it as an incident signal even though the proxy stayed up.

## Per-backend idle guard: `receive_timeout_ms`

Egress uses `receive_timeout` as a **per-chunk idle guard**, not a wall-clock
deadline — long generations are fine as long as bytes keep arriving. The
global default is 600 s, but the right silence threshold is a property of the
backend: a cloud API that has said nothing for ten minutes is dead and is
pinning a pool slot the whole time, while a slow local model still
grinding through prefill is healthy. Override it per backend:

```elixir
config :ixway, Ixway.Gateway,
  backends: [
    %{id: "anthropic", dialect: :anthropic, base_url: "https://api.anthropic.com",
      auth: {:api_key, {:env, "ANTHROPIC_API_KEY"}},
      # a frontier API silent for 2 minutes is not coming back
      receive_timeout_ms: 120_000},
    %{id: "ollama", dialect: :openai_chat, base_url: "http://127.0.0.1:11434",
      # a big model on small hardware can legitimately sit in prefill
      receive_timeout_ms: 1_800_000}
  ]
```

`nil` (the default) keeps the global 600 s. The value must be a positive
integer of milliseconds; `Backend.from_config!/1` raises at boot otherwise.

## Behind a CDN, tunnel or reverse proxy

Most installs put something in front of ixway: Cloudflare (often through a
tunnel), nginx, Traefik, a cloud load balancer. Three of its behaviours meet
the gateway's own, and none of them shows up in a local run because nothing
local has them. For a complete Nginx or Caddy configuration with private paths,
safe access logs, an edge sign-in and a check from a real client, see
[put HTTPS in front of the loopback listener](team-self-hosting.md#3-put-https-in-front-of-the-loopback-listener).

**The proxy's idle timeout.** A proxy closes an origin that sends nothing for
too long: Cloudflare after about 100 s (answering the client `524`), nginx
after `proxy_read_timeout` (60 s by default), most cloud load balancers after
60 s. An LLM request can be silent that long before its first byte — a model
reasoning, an upstream queueing it, a local model loading — and ixway cannot
see a client that the proxy has abandoned until it next writes, so the
generation runs on for no one.

- **Streamed requests** are kept alive by ixway itself: after
  `IXWAY_STREAM_KEEPALIVE_MS` (default 20 000) of silence it writes an SSE
  comment, `: keepalive`, and repeats every interval until the model writes
  (ADR-0175). The first comment commits the `200`; an error after it arrives
  as the dialect's in-band error event rather than an HTTP status. Keep the
  interval below the shortest idle timeout in the path. `0` turns it off.
- **Non-streamed requests cannot be kept alive** — a status cannot be sent
  before the body exists — so the proxy's timeout is their wall-clock limit.
  Point long-running clients at streaming. When a client does leave, ixway
  still reads the upstream's answer to the end so its usage is settled.
- **A total request deadline** (some load balancers have one) is not an idle
  timeout and no keepalive helps; raise it above your longest generation.

**Response buffering.** A proxy that buffers responses turns a stream into one
late burst. Cloudflare and Traefik pass `text/event-stream` through; for
nginx set `proxy_buffering off` on the gateway's location.

**Headers the proxy adds.** Each hop stamps the client's address, country and
its own identity on the request (`x-forwarded-*`, `cf-connecting-ip`,
`cdn-loop`, …). ixway records them as received and strips them before
forwarding upstream, so a provider never sees your users' addresses
(ADR-0177). Login rate limiting reads them only from proxies you trust — see
[Authentication behind a reverse proxy](#authentication-behind-a-reverse-proxy).

## Retention: what is bounded and what is not

The retention config (`config :ixway, Ixway.Observe.Retention`, swept daily at
04:17 by `Ixway.Observe.RetentionSweep`) governs raw capture
store:

- `raw_capture_days` (default 30) — deletes verbatim prompt/completion bytes
  the installation and key permit storing (`raw_capture` defaults on for new installations;
  per-key on `virtual_keys.raw_capture`). It has a real default because
  unbounded capture fills a disk in weeks. Since ADR-0144 a request body is
  stored as content-addressed chunks shared by every capture that carries
  them. So a session's capture grows with what is new in it, not with its
  whole replay: on the load lane, 12 GB of request bodies took 771 MB. The
  same daily sweep collects chunks no remaining capture can name, by date,
  without scanning references.
- `forget_content_days` (default `nil`) — blanks prompt payloads while keeping
  every derived number intact. A privacy policy, not a storage bound, so it
  stays `nil` until you declare one.

### Which posture am I in, and what does insight cost me there

Those two knobs plus the extraction switches put a deployment on one of four
named rungs ([ADR-0031](adr/architecture-decisions.md#adr-0031)).
Insight is not all-or-nothing across them, and the row you are on decides what
"what was this spend for" can answer:

| Tier | What is kept | How to be on it | What extraction does |
|---|---|---|---|
| **Persistent content** | Bodies and/or block content, indefinitely | `raw_capture` on, `forget_content_days` unset | Everything: turn, call and session labels, lazily, memoized, re-runnable |
| **Time-boxed content** | Block content until `forget_content_days` sweeps it | `raw_capture` on, `forget_content_days` set | The same, run inside the window — and **the labels outlive the sweep**, because a label is keyed by digest hash, not by the bytes |
| **Ephemeral** | No body or block text is written; labels, subagent titles and briefs, and web calls' masked queries and URLs stay until the content window | `raw_capture` off, `extract.ephemeral` on (the default) | Turn and tool-call labels built from the request bytes in memory and never stored, anchored to the request that carried them and pinned to the stored turn or call; session summaries from those labels |
| **Metadata-only** | Hashes, lengths, pairing, counts | `raw_capture` off, `extract.ephemeral` off | Nothing model-assisted. The deterministic layer still works: the thread, turns, flame graph and replay structure, recurrence, tool-call facts, every attributed number |

Two things follow that surprise people. **Turning capture off does not turn
labeling off** — the ephemeral tier (`IXWAY_EXTRACT_EPHEMERAL`) and the
session tier (`IXWAY_EXTRACT_SESSIONS`) default on, so a deployment that names
a backend gets labels whatever it stores. A summary of a prompt is a statement
about the prompt; an operator who counts that as content sets
`IXWAY_EXTRACT_EPHEMERAL=false` to reach the metadata-only tier (ADR-0279).
And **a remote
labeling backend is data egress on every tier**, including the ephemeral one:
nothing is stored, and real prompt text is still on the wire.

The ephemeral tier accepts missed labels rather than queueing work: a turn
offered while its single labeling slot is busy is dropped and re-offered by
the next request in the same turn, and a turn whose bytes never pass again
stays unlabeled. Finished tool calls are re-offered the same way by every
request of their turn, and a call already labeled costs one lookup. So it has two coverage numbers and they say different things:
`ixway_extract_ephemeral_turns_total{outcome}` counts what the tier *offered*,
drops included, which no database can see (see [`metrics.md`](metrics.md)),
and `/insights` counts what it *landed*.

**What that tier answers, and how surely.** Measured: the activity and domain
mix, the keyword mix, the clusters, a session's turn chips, and each turn's
request count, billed tokens and wall-clock span. Inferred: *which* turn each
request was serving, and therefore the priced purpose split and the session
summary that sits on it. The inference is that a run of consecutive requests
sharing a recorded label is one turn — sound because the closed turn does not
move while a turn is open — and it has three named failure modes in ADR-0074,
of which only one misattributes rather than declines. Read them before
publishing a number from `purpose_spend` on this tier; it is a diagnostic
split, not a billing basis. A deployment that needs priced purpose *measured*
wants the time-boxed tier, which answers it exactly.

A no-capture session summary is also thinner than a capturing one, honestly
so: its opening line renders `(opening text not retained)` and its tool counts
are absent rather than zero, because both need content nobody kept.

**The ledger is bounded only when you bound it.** `retention.ledger_days`
(`IXWAY_LEDGER_DAYS`, blank by default, so billing history is kept forever)
makes the same daily sweep prune `gateway_requests` rows past the window with
`Ixway.Observe.Retention.prune_ledger/2`. Their dependents —
`raw_captures`, `request_blocks`, `block_sequences`, `request_messages`,
`request_mcp_servers` and
`token_attributions` — go with them by cascade, and blocks no remaining record
refers to are reclaimed afterwards. The prune is chain-aware: it takes only an
unbroken run from the start of each chain and advances the chain's anchor
before deleting, so `mix ixway.verify_chain` still passes over what is kept.
Left blank, those tables grow with traffic; at serious sustained load, plan for
Postgres disk growth or set the window.

## Local intelligence: model weights, cache pre-seeding, and node placement

The embedding model (`IXWAY_INTEL_*` in `priv/runtime.exs`) runs
in-process under `Nx.Serving` — no Python, no model server — and its weights
follow ADR-0023's rules mechanically:

- **Fetched at boot, never at request time.** First boot with an embedder
  configured downloads the pinned revision (~90MB for the default
  all-MiniLM-L6-v2) into `IXWAY_INTEL_CACHE_DIR` — default: the XDG user
  cache under `ixway/models`. **Set it explicitly in a container**: the
  release image runs as UID 65532, and the directory must be writable by
  that user and persistent across restarts, or every boot re-downloads.
- **Air-gapped installs pre-seed the cache**: run any network-connected
  machine once with the same `IXWAY_INTEL_MODEL_REPO`/`_REVISION`/
  `_CACHE_DIR`, copy the cache directory across, and set
  `IXWAY_INTEL_OFFLINE=true` — a cache miss then refuses loudly instead of
  reaching for the network.
- **The proxy never waits on any of this.** The serving subtree starts after
  the endpoint, a failed fetch retries with backoff
  (`Ixway.Intel.ServingKeeper`), and fingerprint workers snooze until it is
  up. A broken model is a quiet intel outage, never a gateway outage.
- **Placement**: `IXWAY_INTEL_SERVE=false` makes a node a consumer — its
  workers reach a peer's serving over the cluster (`Nx.Serving`'s `:pg`
  discovery rides the same distribution the Clustering section below sets
  up). Run the serving on the node with the memory headroom; expect roughly
  a few hundred MB of RSS for the default model under EXLA CPU, on top of
  the baseline — and re-read the fd/RSS caps above with that in mind.

The fingerprint tables (`turn_fingerprints`, `fingerprinted_turns`,
`prompt_clusters`, `cluster_assignments`) join the retention sweep's
superseded-insight collection: a fingerprint outlives its content's bytes
(it is a distillation, ADR-0031) and is collected once nothing anchors it.
A fingerprint hangs off its turn (`messages`), not off a ledger row, so the
ledger window does not reach it: anchored fingerprint rows stay while their
turn does.

## The local tokenizer: how spans are weighed

Attribution splits a span's provider-reported tokens across its content
blocks. It weighs each block by an estimate, and by a *counted* token length
wherever `Ixway.Observe.Tokenizer` has counted one (ADR-0071). The tier is
**on by default** — `config/config.exs` ships `Xenova/gpt-4o` at a pinned
revision — because a tier that needed an environment variable on every launch
would default to silently degraded.

- **A count is a weight, never a price.** Anthropic does not publish its
  vocabulary, so a local count is a better *ratio* between blocks, not a
  number the provider agreed with. `local_tokenizer` is deliberately absent
  from the exact-method set, and the Composition panel never shows a locally
  counted row as measured. `mix ixway.enrich` (ADR-0028) stays the only path
  to a provider-agreed count, and it spends API budget.
- **Weights are fetched once and cached.** First use downloads the pinned
  tokenizer (~9MB) into `IXWAY_TOKENIZER_CACHE_DIR`. As with the intel cache,
  **set it explicitly in a container** — the release image runs as UID 65532
  and the directory must be writable by that user and persistent, or every
  boot re-downloads.
- **Turning it off is `IXWAY_TOKENIZER=off`.** Not an empty override:
  `Config` deep-merges keyword lists, so `[]` merges with the shipped pin and
  disables nothing.
- **Overriding the model**: `IXWAY_TOKENIZER_REPO`, `_REVISION`, `_FILE`,
  `_CACHE_DIR`. Naming a repo (or a file) **replaces** the shipped pin rather
  than merging with it — inheriting the default revision under someone else's
  repo id would resolve a hash that does not exist there, or worse, one that
  does. The revision must be a **hash, never a branch**: a moving vocabulary
  changes what every stored count means underneath it. A repo named without a
  revision resolves the tier off.
- **A changed pin heals itself.** Each block records the tokenizer that
  counted it beside the count, so re-pinning makes those blocks candidates
  again — unlike a fingerprint's revision, which has no repair path.
- **Counts live on the content-addressed block.** One system prompt is
  counted once and read by every span that contains it, so attribution reads
  a column and never calls a tokenizer on the request path.
- **Running it**: `Ixway.Observe.TokenizeWorker` is on the hourly cron, so it
  ordinarily needs no operator. `mix ixway.tokenize` is the immediate path; it
  spends no API budget and needs no credentialed backend. Counts reach spans
  that were *already* attributed only after a re-derive
  (`mix ixway.reingest --stale`).

## Metrics: `/metrics` and OTLP

Full reference in [`metrics.md`](metrics.md); the two things that bite at
deployment time:

**Behind a reverse proxy, set a token.** With no `IXWAY_METRICS_SCRAPE_TOKEN`
the endpoint serves only peers on loopback or a private range — and behind a
proxy every peer *is* the proxy, so the whole internet arrives from a private
address. The check reads the socket peer, never `X-Forwarded-For`, because
that header is spoofable and a metrics endpoint is spend and topology data.
Without a token, requests carrying `Forwarded`, `X-Forwarded-For` or `X-Real-IP`
are refused (404), and a boot warning is logged when the public host looks public;
a proxy that sets none of those headers still looks like a direct peer.

**Counters are node-local.** `sum()` across instances is the correct
aggregation and no cross-node coordination exists, matching the posture
budgets and saturation counters already have. A restart resets them, which
Prometheus reads as an ordinary counter reset.

The container image sets `IXWAY_METRICS_ENABLED=false`, and the environment
variable overrides the saved `metrics.enabled` setting, so set it to `true` in
the container environment to serve `/metrics`. Source and native installs
default to on.

```sh
IXWAY_METRICS_ENABLED=true                          # false removes the route
IXWAY_METRICS_SCRAPE_TOKEN=...                      # required behind a proxy
OTEL_EXPORTER_OTLP_ENDPOINT=http://collector:4318   # OTLP push, off by default
OTEL_SERVICE_NAME=ixway
IXWAY_OTLP_INTERVAL_MS=15000
```

A scrape reads ETS only and never Postgres, so a picker scraping at 50ms
costs nothing at the database — but it is still one BEAM process rendering
every series, so keep the cardinality cap in mind if you front hundreds of
models.

## Graceful shutdown and rolling deploys

On SIGTERM the node drains before it stops (ADR-0176). In order:

1. `GET /readyz` starts answering 503 `{"status":"draining"}`. `GET /healthz`
   stays 200. Requests that still arrive are **served**, not refused.
2. This node's Oban queues pause; queued jobs wait for another node or the
   next boot.
3. The node waits until no gateway request is in flight, or until
   `IXWAY_DRAIN_TIMEOUT_MS` (default `25000`; `0` disables the wait) passes.
   It logs the in-flight count and the deadline when it starts, and either
   `drained` or `drain deadline … passed with N requests in flight`, naming
   the cut requests' ids, when it ends.
4. The observation processing barrier waits within the remaining budget.
   Dropped/failed observations also complete processing. For independently
   witnessed SQL/WAL coverage, use the [pre-stop durability result](management.md#observation-durability).
5. The endpoint closes its listener and drops any connection still open, and
   the rest of the tree stops — normally in well under a second.

A request still in flight near the deadline is **ended, not killed**
(ADR-0196). A short grace before it (three seconds, or a fifth of a short
deadline) the drain asks each one to stop: a response already streaming gets
the dialect's in-band `overloaded_error` — the error clients retry — and one
with nothing sent yet is refused with a retryable 503/529. Both settle with a
ledger row (`gateway_error`, interrupted) and count on
`ixway_gateway_drain_cuts_total`. Only a request that is not waiting on its
upstream at that moment, such as one queued for a dispatch slot, can still be
killed without a row; the deadline log line names those. Size the deadline
above the streams you expect to outlive a deploy — a cut is a retry for the
client either way — and raise the deadline and the grace together.

**The termination grace pays for the preStop sleep, the drain and a margin.**
Kubernetes counts a preStop hook against `terminationGracePeriodSeconds`.
Docker's default is 10 s. The flush gets up to 2 s once a deadline is spent,
and what follows the drain is bounded at a few seconds even when Postgres is
slow. So:

```
terminationGracePeriodSeconds ≥ preStop seconds + IXWAY_DRAIN_TIMEOUT_MS / 1000 + 10
```

With no preStop hook, budget at least 35 s for the 25 s default drain and
10 s margin rather than relying on Kubernetes' default 30 s grace. With a
10 s preStop, set the grace to at least 45 s or lower the deadline. A deployment
serving long generations raises both:
`IXWAY_DRAIN_TIMEOUT_MS=240000` with a 10 s preStop and a 300 s grace lets a
four-minute stream finish across a deploy (10 + 240 + 10 ≤ 300). `deploy/compose.yaml` sets `stop_grace_period: 35s` on
the gateway for the same reason.

**Use a preStop sleep so the ingress stops routing before SIGTERM.** A
terminating pod is removed from its Service's endpoints at once, but ingress
controllers and load balancers take seconds to notice. Without the sleep, a
node with nothing in flight finishes its drain instantly and closes its
listener while the ingress is still sending to it, which clients see as a 502.
Probe readiness on `/readyz` and liveness on `/healthz`, never the other way
round: a liveness probe that failed during a drain would restart a node that is
finishing on purpose. Both paths are exempt from the release's `force_ssl`,
because a probe arrives over plain HTTP at the pod's address; redirected to
`https://`, a Kubernetes probe does not follow and reports success, so
readiness would never actually be read.

```yaml
spec:
  terminationGracePeriodSeconds: 45     # preStop 10 + drain 25 + 10
  containers:
    - name: ixway
      env:
        - name: IXWAY_DRAIN_TIMEOUT_MS
          value: "25000"
      lifecycle:
        preStop:
          sleep:
            seconds: 10                  # Kubernetes ≥ 1.30; older: exec ["sleep", "10"]
      readinessProbe:
        httpGet: { path: /readyz, port: 4000 }
        periodSeconds: 5
        failureThreshold: 2
      livenessProbe:
        httpGet: { path: /healthz, port: 4000 }
        periodSeconds: 10
        failureThreshold: 3
```

**One replica means two pools during a rollout.** A rolling update starts the
new pod before the old one drains, so for up to the whole grace both hold
primary and query pools. Size `max_connections` (and Postgres memory, at roughly
its per-connection cost) for **2 × (`POOL_SIZE` + `QUERY_POOL_SIZE`)** plus
migration and administrative clients when both pools use that database. Otherwise
the new node's checkouts queue and settlement falls behind while the old node
drains. With N replicas and `maxSurge: 1`, the peak is
(N + 1) × (`POOL_SIZE` + `QUERY_POOL_SIZE`); count a separate query database
against its own limit. At the defaults, two nodes need 118 pool connections,
before other clients, exceeding the usual Postgres limit of 100.

A settlement still queued in the observation pipeline when the node finally
stops is past the flush budget. It is not written, and it is reported, not
lost silently: an error log and `ixway_observe_envelope_dropped_total{reason="shutdown"}`.

## Clustering

Node discovery is libcluster, configured at runtime (`priv/runtime.exs` has
worked Kubernetes and Gossip examples; the default is single-node). Clustered
nodes additionally need unique routable node names and a shared cookie,
exported in the environment:

```sh
export RELEASE_DISTRIBUTION=name
export RELEASE_NODE="ixway@$(hostname -f)"
export RELEASE_COOKIE=...   # same value on every node
```

`rel/env.sh.eex` documents but does not set these. A Mix release always starts
local `sname` distribution when `RELEASE_DISTRIBUTION` is unset (`bin/ixway rpc`
and `remote` need it), so a single node does listen on epmd (4369) and a
distribution port: never publish or route them. In the container image a
single node uses a cookie generated per container (kept in `RELEASE_TMP`,
mode 0600) rather than the one baked into the image at build time, so an
image puller does not hold a working cookie. Setting `RELEASE_DISTRIBUTION=name`
without `RELEASE_COOKIE` makes `start`, `rpc`, `remote` and the other
distribution commands exit 1 with an error; the baked cookie is never used.
Set the same secret `RELEASE_COOKIE` on every clustered node. `eval` (migrations)
and `version` start no distribution and still run. Node names also
identify ledger chains: never run two live nodes under the same name.

Saturation uses local depth plus fresh connected-peer observations through
`Ixway.Gateway.FleetDepth`; stale or absent peers contribute no depth. This is
an advisory routing signal, not a hard shared-engine ceiling. For a hard limit,
declare a [Dispatch policy](routing-and-batches.md#bounded-synchronous-waiting)
with disjoint `node_limits` or the fenced `dynamic` allocator, and use one
canonical resource identity for endpoints sharing hardware. A simple configured
`limit` is per node; without a Dispatch policy there is no Dispatch ceiling.
Other direct engine clients bypass reservations.

Session pins and advisory routing caches remain node-local. Qualify balancer
affinity or continuity before relying on them across gateways. A common database
and node discovery alone do not establish a safe rolling deploy or peer recovery.

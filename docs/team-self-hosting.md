# A small team on one always-on host

This is the starting path for **one organization**, several people and projects,
and gateway-owned Codex logins. Use an always-on Linux VM (for example EC2 or
Compute Engine), a host TLS reverse proxy and the Compose stack with a published
release image.
It is not a hosted multi-tenant service, an HA design, or a measured sizing,
latency or monthly-cost promise. No GPU is needed to proxy cloud providers;
local inference is a separate capacity decision.

The [deployment reference](deployment.md) owns the detailed operating contracts.
[Managed Codex pooling](codex-pooling.md) owns connection and refresh custody.
Account-sharing permission and a new Sign in with ChatGPT integration are not
part of this guide.

## 1. Choose and protect the host

Provision a supported Docker/Compose Linux host with persistent disk, adequate
RAM for PostgreSQL, model/tokenizer caches and expected
streams, and for the release build if you build from source. The published image
supports amd64 and arm64. Measure
memory, connection use, derivation lag and stream concurrency before choosing
production instance size; do not size it from user count alone. Include disk,
backups, egress, domain, mail, database and monitoring in cost estimates.

Use a dedicated VM identity with only the cloud permissions your backup or
monitoring agent actually needs. Require your cloud's hardened metadata access
and encrypt persistent disks. Restrict administrative access to your VPN or
administrative sources; expose only your intended HTTPS ingress (and HTTP if
needed for certificate issuance/redirects). Do not expose 4000, 5432, epmd or BEAM
distribution ports to the Internet. Keep OS patches, disk alerts and recovery
access independent of Ixway.

Cloud Run, ECS and similar services are not categorically incompatible. They
need separate qualification of always-available execution for Oban and refresh,
stream and load-balancer deadlines, shutdown/drain, storage, networking and
rollout connection budgets. SSE keepalives do not extend a platform's total
request deadline. They are not the primary path qualified by this guide.

## 2. Prepare secrets and run one release for migrations and serving {: #2-prepare-secrets-and-build-the-same-release-for-migrations-and-serving}

Install Docker with Compose, then check out the newest release. The release tag
you check out picks the version; to run another one, check out its tag instead,
for example `git checkout v2026.12.2`.

```sh
git clone https://github.com/Ixway-Labs/ixway
cd ixway
git checkout "$(git tag --list 'v*' --sort=-version:refname | grep -v -- -rc | head -n 1)"
cd deploy
cp .env.example .env
cp ixway.env.example ixway.env
chmod 600 .env ixway.env
sed -i.bak \
  -e "s|^COMPOSE_FILE=.*|COMPOSE_FILE=compose.yaml|" \
  -e "s|^IXWAY_IMAGE_TAG=.*|IXWAY_IMAGE_TAG=$(git describe --tags --exact-match --exclude '*-rc*' | sed 's/^v//')|" \
  .env
rm -f .env.bak
grep '^IXWAY_IMAGE_TAG=' .env
```

The last line prints the release that both Ixway services run, such as
`IXWAY_IMAGE_TAG=2026.12.2`. Keep the two settings files readable only by you,
as above. [Verify the release's signature](releasing.md#verify-a-release)
before you rely on it.

To pin both Ixway services to a digest instead, set `IXWAY_IMAGE_REF` to the
complete `repository@sha256:…` reference in `.env`. Set `POSTGRES_IMAGE_REF`
independently to a compatible PostgreSQL image. `IXWAY_RUNTIME_ENV_FILE` accepts
an absolute path outside the checkout. Docker Compose 2.30 or newer reads that
file in raw format. Use literal JSON and dollar signs without shell quotes.
In the Compose interpolation file (`.env`), single-quote a database password
containing dollar signs. Ixway percent-encodes the bundled password for Ecto.
An explicit `DATABASE_URL` in the runtime file selects an external database.

From the deploy directory, run `docker compose config -q` followed by
`docker compose config --images` and `docker compose config --services`.
These commands validate the stack and show its image and service names.
For Podman use the Docker Compose provider with `podman compose`.

Fill in `.env`'s PostgreSQL password and `ixway.env`'s public origin, browser secret,
recovery bearer and encryption keyring. Use URL-safe password characters or
properly encode the password in the database URL. Generate **independent**
random values: `openssl rand -hex 64` for `SECRET_KEY_BASE`, and a separate
`openssl rand -base64 32` for each encryption key and recovery bearer. Never
reuse the browser secret as an encryption key. Set, for example:

```text
IXWAY_ENCRYPTION_KEYS={"deployment-v1":"<independent-base64-32-byte-key>"}
IXWAY_ENCRYPTION_CURRENT_KEY=deployment-v1
IXWAY_PUBLIC_URL=https://ixway.example.com
IXWAY_METRICS_ENABLED=false
```

`IXWAY_PUBLIC_URL` is the origin in every link Ixway generates, sign-in links
included. Use HTTPS for anything but loopback: plain HTTP works only on
`localhost` and `127.0.0.1`, and the release warns at boot about any other
plain-HTTP origin. See [public origin and HTTPS](deployment.md#public-origin-and-https).

Keep actual values in protected local files or a secret manager, not Git,
terminal recordings or tickets. The current encryption ID and all reading keys
must match on the migration job and every server. Back up the keyring separately
from the database. Older encrypted stores can still need historical browser
roots; follow [rotation and restore](deployment.md#encryption-custody-rotation-and-restore)
before retiring any key or `SECRET_KEY_BASE`.

Do not print resolved `docker compose config` into logs: it contains secrets.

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

Both `migrate` and `ixway` use that same image. The loop stops when
`migrate` fails or after three minutes, and prints container states and recent
logs, not settings.
Confirm the one-shot migration exited successfully before diagnosing server
startup. PostgreSQL data lives in `postgres-data`; downloaded caches live in
`ixway-cache`. Never use `down -v` on a retained installation. A cache volume
is not a database backup.

### Build from source instead {: #build-from-source}

Skip this if you run the published image. The source build verifies the locked
Wolfi APKs with the pinned package signing key;
[verified builds](deployment.md#versions-and-verified-builds) covers checking
one. Check out a reviewed release and prepare the settings as above, then run
this in `deploy/` in place of `docker compose pull`:

```sh
sed -i.bak \
  -e "s|^COMPOSE_FILE=compose.yaml|COMPOSE_FILE=compose.yaml:compose.build.yaml|" \
  -e "s|^IXWAY_BUILD_REVISION=.*|IXWAY_BUILD_REVISION=$(git rev-parse HEAD)|" \
  .env
rm -f .env.bak
docker compose build ixway
```

Every `docker compose` command in `deploy/` then uses the image you built, for
both services. Leave `IXWAY_IMAGE` and `IXWAY_IMAGE_TAG` as they are: the
build override replaces them. Set `IXWAY_LOCAL_TAG` to identify your candidate.
The build makes `config/runtime.exs` and `priv/` readable inside the image, so
a checkout made under `umask 077` also works.

### Run a qualified image with Podman

A [verified build](deployment.md#versions-and-verified-builds) uses Docker
Buildx and qualifies the final OCI artifact with attestations and Grype. On a
native Linux Podman host, use that artifact's digest with both the one-shot
migration and the gateway. Pass `-f compose.yaml` so a source-build override
named in `.env` is never used. [Podman Compose delegates to a Compose provider](https://docs.podman.io/en/latest/markdown/podman-compose.1.html).
The commands here use the Docker Compose provider from Ubuntu’s `docker-compose-v2`
package. On other systems, set `PODMAN_COMPOSE_PROVIDER` to the installed
Docker Compose executable. Podman needs service-name resolution on the project
network. With the Netavark backend, install `aardvark-dns` alongside `netavark`
so the migration and gateway can resolve `postgres`.

Set `IXWAY_IMAGE_REF` in the private Compose interpolation file to the qualified
repository and digest. From `deploy/` run the following commands.

```sh
export PODMAN_COMPOSE_PROVIDER=/usr/libexec/docker/cli-plugins/docker-compose
test -x "$PODMAN_COMPOSE_PROVIDER"
podman compose -f compose.yaml config --quiet
podman compose -f compose.yaml pull
podman compose -f compose.yaml up -d
podman compose -f compose.yaml ps -a
curl -fsS 'http://127.0.0.1:4000/readyz?surface=application'
```

Check that `migrate` exited 0. Use `config --quiet` to validate the files
without displaying resolved secrets. A native Linux ARM64 smoke with Podman
6.2.0 and Docker Compose 5.8.0 exercised database health, migration, loopback
application readiness and graceful stop with the shipped container security
settings on the PostgreSQL 18.7 and 19.0 Alpine images; it covers only that
combination.

For cross-architecture Podman build experiments, specify the target
architecture explicitly so the Dockerfile selects the matching Codex
CLI stages. For example, from the repository root:

```sh
podman build --platform linux/amd64 --build-arg TARGETARCH=amd64 .
```

Use `linux/arm64` and `TARGETARCH=arm64` for an ARM64 target. The pinned base
pulls still require registry access. The build and release qualification
path above uses Buildx, Wolfi APK locks and Grype.

### Optional managed PostgreSQL

The bundled PostgreSQL stays on a private container network. For a managed
database, supply a private Compose override that replaces `DATABASE_URL` for
**both** services; an `env_file` cannot override the explicit Compose entry.
Mount a readable provider CA bundle into both containers and set:

```text
IXWAY_DATABASE_SSL=true
IXWAY_DATABASE_CA_FILE=/run/ixway/database-ca.pem
```

Use the database certificate's DNS hostname, not an arbitrary alias or IP.
Verified mode checks the CA chain and the URL hostname. It requires a readable
PEM CA bundle and rejects URL query options on both `DATABASE_URL` and optional
`QUERY_DATABASE_URL`, so URL options cannot silently override TLS policy. A
separate query replica inherits verification but resolves its own hostname.
There is no insecure skip-verification switch. Mount updated CA material and
recreate connections when the provider rotates its certificates.

The database role must support the actual migration extensions (including
`citext` and `btree_gist`), schema/partition DDL and locking. Confirm the managed
service supports them; do not claim a least-privilege split merely by renaming
the user. Backups, failover and connection limits remain service-specific.

The current primary pool default is **56**: 40 Oban slots, four observation
storage connections, two rollup connections and ten headroom. The paused
extraction slot still counts. Add the query pool (default three), migration and
administrative clients. Two overlapping default nodes need at least 118 pool
connections before other clients, exceeding PostgreSQL's usual 100-connection
default. Do not lower only `POOL_SIZE` while leaving its workers unchanged.

## 3. Put HTTPS in front of the loopback listener

Compose binds the plaintext app to `127.0.0.1:4000`. Run the reverse proxy on the
host, obtain a valid certificate for the host in `IXWAY_PUBLIC_URL`, and keep
this boundary private. A mail provider stays optional: the operator mailbox
delivers sign-in links without one, at this HTTPS origin.

The following Nginx file is a complete starting point. Replace
`ixway.example.com` with the host in `IXWAY_PUBLIC_URL`, and use your own
certificate paths:

```nginx
# /etc/nginx/conf.d/ixway.conf, read in Nginx's http context.
map $http_upgrade $ixway_connection {
    default upgrade;
    ''      close;
}

# The logged path: no query string, and no one-time token from the path.
map $uri $ixway_log_path {
    ~^/users/log-in/                      /users/log-in/-;
    ~^/users/settings/confirm-email/      /users/settings/confirm-email/-;
    ~^/configure/mcp-changes/credential/  /configure/mcp-changes/credential/-;
    default                               $uri;
}

log_format ixway_safe '$time_iso8601 $remote_addr "$request_method $ixway_log_path" '
                      '$status $body_bytes_sent $request_time '
                      'upstream=$upstream_status/$upstream_response_time '
                      'id=$request_id ixway=$upstream_http_x_ixway_request_id';

server {
    listen 80;
    server_name ixway.example.com;
    access_log /var/log/nginx/ixway-access.log ixway_safe;
    return 308 https://ixway.example.com$request_uri;
}

server {
    listen 443 ssl;
    server_name ixway.example.com;
    ssl_certificate     /etc/ixway/tls/fullchain.pem;
    ssl_certificate_key /etc/ixway/tls/key.pem;

    access_log /var/log/nginx/ixway-access.log ixway_safe;
    # Nginx quotes the whole request line and referrer in error entries.
    error_log  /var/log/nginx/ixway-error.log crit;

    proxy_http_version 1.1;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto https;
    proxy_set_header X-Forwarded-For $remote_addr;
    proxy_set_header X-Request-ID $request_id;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $ixway_connection;
    proxy_buffering off;
    proxy_cache off;
    proxy_read_timeout 650s;
    proxy_send_timeout 650s;

    location ^~ /internal/ { return 404; }
    location ^~ /metrics   { return 404; }

    location / {
        proxy_pass http://127.0.0.1:4000;
    }
}
```

- **Origin.** Ixway builds every link from `IXWAY_PUBLIC_URL`, and its HTTPS
  redirect trusts `X-Forwarded-Proto`. The proxy overwrites that header and
  `X-Forwarded-For` rather than passing on what the client sent.
- **WebSockets and streams.** `Upgrade` and `Connection` carry the LiveView
  WebSocket. With buffering off, SSE events leave as Ixway writes them. The
  timeouts are illustrative idle limits, not a total-duration guarantee; choose
  them with client and backend limits.
- **Private paths.** The proxy answers `/internal/` and `/metrics` itself. See
  [private paths and health checks](#private-paths-and-health-checks).
- **Logs.** No query string, referrer or other header reaches the access log.
  See [keep credentials out of access logs](#access-logs).

Configure `IXWAY_AUTH_TRUSTED_PROXIES` to **only the actual socket peer
addresses/CIDRs** seen from the container, not all private networks or `/0`.
Docker's bridge can make the peer differ from host loopback. Behind the Compose
stack's published loopback port, the peer is the gateway of ixway's Compose
network:

```sh
gateway=$(docker inspect --format '{{range .NetworkSettings.Networks}}{{.Gateway}}{{end}}' "$(docker compose ps -q ixway)")
sed -i.bak "s|^IXWAY_AUTH_TRUSTED_PROXIES=.*|IXWAY_AUTH_TRUSTED_PROXIES=$gateway/32|" ixway.env
rm -f ixway.env.bak
docker compose up -d
```

After a request through the proxy, `docker compose logs ixway | grep -c 'Ignoring X-Forwarded-For'`
prints `0`; the warning it counts means every client shares the proxy's sign-in
budget. Recreating the Compose network, for example with `docker compose down`
or a restore under another project name, can change the gateway, so check
again afterwards.

### Private paths and health checks {: #private-paths-and-health-checks}

`/internal/management/` is the control surface for an external management
plane. It belongs on a private, direct connection to each node, never on the
public proxy. Ixway also refuses it over the proxy's plain-HTTP hop, but the
example answers 404 before the request reaches Ixway.

Keep metrics disabled (`IXWAY_METRICS_ENABLED=false`, as the image ships) until
a scraper needs them. Every request through this proxy reaches Ixway from a
private peer, so "private peers only" is not an Internet access control here.
To scrape, set `IXWAY_METRICS_ENABLED=true` and a separate
`IXWAY_METRICS_SCRAPE_TOKEN`, never a gateway or recovery bearer, and point a
scraper on the host at
`http://127.0.0.1:4000/metrics` with that token. Leave `/metrics` answered by
the proxy.

`GET /healthz` proves process liveness. Before the first provider is saved, use
`GET /readyz?surface=application` for readiness: it needs no inference backend.
Once a backend serves gateway traffic, plain `/readyz` checks local inference
authority and routable presence, **not** provider health or a database round
trip. Both answer through the proxy and on the loopback port. Keep readiness
failures distinct from liveness/restart policy.

### Keep credentials out of access logs {: #access-logs}

These requests carry a credential in the request line:

| Request | Where the credential is |
|---|---|
| Sign-in link, `/users/log-in/<token>` | Path; still valid until the person confirms |
| Invitation link, `/users/register?invitation=<token>` | `invitation` query parameter |
| Email-change confirmation, `/users/settings/confirm-email/<token>` | Path |
| MCP credential entry, `/configure/mcp-changes/credential/<entry>` | Path |
| Organization sign-in callbacks, `/auth/oidc/callback` and `/auth/oidc_step_up/callback` | `code` and `state` query parameters |
| Sign-in and step-up redirects, such as `/users/log-in?return_to=…` | A credential-entry path in `return_to` |
| Gemini-dialect gateway requests | An Ixway key in the `key` query parameter |
| LiveView WebSocket and long-poll, `/live/…` | `_csrf_token`, `token` and the page path in `browser_path` |

A page opened from a sign-in, invitation or MCP credential-entry link also
sends its URL, token included, as the `Referer` of its asset and form
requests.

The `ixway_safe` format records the time, client address, method, path,
status, bytes sent, duration, upstream status and time, and two IDs. It
records no query string, referrer or other header, and it replaces the token
in the three credential paths. The proxy sends its own request ID to Ixway as
`X-Request-ID`; Ixway uses it for that request and logs it as `request_id=`,
so `id=` finds a page request or an organization sign-in step in both logs. `ixway=` is the gateway's
ledger ID (`x-ixway-request-id`) of a model request. Nginx quotes the request
line and referrer of a failed upstream request in its error log, so the
example logs errors only at `crit`; the access log still shows the failure as
`upstream=502`.

Ixway's own request log records the method, path, status and duration, never
the query string or referrer. It does not log requests to the three credential
paths at all, filters parameters named like credentials, and logs gateway
requests only at debug level. A failed organization sign-in logs only its
phase and a reference. Apply your log retention to the container logs as
well.

The [team quickstart](https://github.com/Ixway-Labs/ixway/blob/main/docs/site/get-started/quickstart-team.md)
uses Caddy. Caddy keeps no access log until a site has a `log` directive. By
default, though, its own log records the full URI and most headers, including
`Referer` and API-key headers, of a request that fails at the upstream or a
stream that ends early. This Caddyfile gives the same boundary as the Nginx
file:

```text
{
	# Error and aborted-stream entries quote the full URI and headers.
	log default {
		exclude http.log.error http.handlers.reverse_proxy
	}
	log ixway_errors {
		include http.log.error http.handlers.reverse_proxy
		output file /var/log/caddy/ixway-error.log
		format filter {
			request>uri regexp "^(/users/log-in/|/users/settings/confirm-email/|/configure/mcp-changes/credential/)[^?]*|\?.*$" "$1"
			request>headers delete
			wrap json
		}
	}
}

ixway.example.com {
	respond /internal/* 404
	respond /metrics* 404

	reverse_proxy 127.0.0.1:4000 {
		header_up X-Request-ID {http.request.uuid}
		flush_interval -1
	}

	log_append ixway_request {http.response.header.X-Ixway-Request-Id}
	log {
		output file /var/log/caddy/ixway-access.log
		format filter {
			request>uri regexp "^(/users/log-in/|/users/settings/confirm-email/|/configure/mcp-changes/credential/)[^?]*|\?.*$" "$1"
			request>headers delete
			resp_headers delete
			wrap json
		}
	}
}
```

Caddy records the ID it sends as `X-Request-ID` in each entry's `uuid` field,
and `ixway_request` holds the gateway's ledger ID.

### Behind an edge sign-in {: #edge-sign-in}

An edge sign-in in front of Ixway, such as oauth2-proxy, Authelia or a cloud
identity-aware proxy, must pass Ixway's two
[organization sign-in](organization-sign-in.md) callbacks through whether or
not the browser still holds an edge session:

- `https://ixway.example.com/auth/oidc/callback`
- `https://ixway.example.com/auth/oidc_step_up/callback`

The identity provider returns the browser to them after sign-in and after
step-up verification. An edge that stops that request for its own sign-in
loses the one-time code. Exempt exactly these two paths. Ixway accepts a
callback only in the browser session that started the sign-in, and answers
any other callback with 401 (404 while organization sign-in is off). The
sign-in start (`/auth/oidc`), enrollment and every other path stay behind the
edge.

With Nginx's `auth_request`, keep the edge's own locations as its guide shows
and add:

```nginx
    location = /auth/oidc/callback         { auth_request off; proxy_pass http://127.0.0.1:4000; }
    location = /auth/oidc_step_up/callback { auth_request off; proxy_pass http://127.0.0.1:4000; }
```

With Caddy's `forward_auth`, guard every other path inside the site block:

```text
	@edge not path /auth/oidc/callback /auth/oidc_step_up/callback
	forward_auth @edge 127.0.0.1:4180 {
		uri /oauth2/auth
	}
```

Health checks through the proxy also meet the edge. Probe the loopback port on
the host, or exempt `/healthz` and `/readyz` too; they report only liveness
and readiness.

The identity provider reaches Ixway only through the user's browser, so a
deployment reachable only on a VPN or tailnet keeps that boundary. Ixway itself
needs outbound HTTPS to the issuer for discovery, token exchange and signing
keys. Register the callbacks on the origin users open, `IXWAY_OIDC_ORIGIN`,
normally the origin of `IXWAY_PUBLIC_URL`.
[Configure OIDC](organization-sign-in.md#configure-oidc) has the provider
settings, and `Ixway.Release.standalone_signin_check()` reports both
registered callbacks.

### Check the proxy from a real client {: #check-the-proxy}

Run this from a machine outside the host, on a network your users use. A
synthetic marker stands in for each credential, so the logs can be searched
for it afterwards.

```sh
host=ixway.example.com
marker=ixwaylogcheck$(date +%s); echo "$marker"
dig +short "$host"
curl -fsS "https://$host/readyz?surface=application"; echo
curl -sS -o /dev/null -D - "https://$host/users/log-in" | grep -iE '^(HTTP|set-cookie)'
curl -s --http1.1 -m 3 -o /dev/null -w 'websocket %{http_code}\n' \
  -H 'Connection: Upgrade' -H 'Upgrade: websocket' -H 'Sec-WebSocket-Version: 13' \
  -H 'Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==' -H "Origin: https://$host" \
  "https://$host/live/websocket?vsn=2.0.0&_csrf_token=$marker"
for target in "/auth/oidc/callback?code=$marker&state=$marker" \
    "/auth/oidc_step_up/callback?code=$marker&state=$marker" \
    "/users/log-in/$marker" "/users/register?invitation=$marker" \
    "/users/settings/confirm-email/$marker" "/v1beta/models?key=$marker" \
    /internal/management/v1/capabilities /metrics; do
  curl -sS -o /dev/null -w "%{http_code} %header{x-request-id} $target\n" \
    -H "Referer: https://$host/users/log-in/$marker" "https://$host$target"
done
```

- `dig` prints the host's address, and the readiness request, which verifies
  the certificate, prints `{"status":"ready"}`.
- The login page answers 200 to an anonymous client, and every cookie it sets
  is `secure` and `HttpOnly`.
- The WebSocket request prints 101 and stops after three seconds.
- Each callback prints Ixway's status and a request ID: 401 with organization
  sign-in configured, 404 without it. A redirect to an edge sign-in, or no
  request ID, means the proxy did not pass the callback to Ixway.
- The link and gateway requests print an Ixway status and a request ID. The
  private paths print 404 and no request ID: Ixway never saw them.

In a browser, open `https://ixway.example.com/users/log-in`, restart the proxy,
and check that the page reconnects without a reload. Once a provider and a key
exist, stream a long answer and check that lines arrive over several seconds,
not in one burst at the end:

```sh
curl -sSN "https://$host/v1/chat/completions" \
  -H "Authorization: Bearer $IXWAY_KEY" -H 'Content-Type: application/json' \
  -d '{"model":"<MODEL>","stream":true,"messages":[{"role":"user","content":"Count from 1 to 50."}]}' |
  while IFS= read -r line; do [ -n "$line" ] && printf '%s %s\n' "$(date +%T)" "${line:0:80}"; done
```

Then, on the host, with `marker` set to the value printed above:

```sh
sudo cat /var/log/nginx/ixway-access.log /var/log/nginx/ixway-error.log | grep -c "$marker"
sudo journalctl -u nginx --since '-1 hour' | grep -c "$marker"
docker compose logs ixway | grep -c "$marker"
```

Every count is 0. With Caddy, read `/var/log/caddy/ixway-access.log`,
`/var/log/caddy/ixway-error.log` and `journalctl -u caddy` instead. Search
the proxy log and `docker compose logs ixway` for a callback's request ID to
find the same request in each.

## 4. Bootstrap the organization, then connect people

Create the first owner through the running release, not public registration:

```sh
docker compose exec ixway \
  /opt/ixway/bin/ixway rpc 'Ixway.Release.bootstrap_owner("owner@example.com")'
```

Request a sign-in link at `/users/log-in` and retrieve it through the
[private operator mailbox](deployment.md#mail-and-the-first-account), or
configure a mail adapter and verify delivery. Set a password, complete the
organization's required assurance, and add a second active owner for recovery
and independent offboarding.

Invite ordinary members through Manage access, assign project membership and
separate content/people/export grants deliberately. Give each person their own
Ixway key for the intended project; do not distribute an operator/recovery
bearer or a shared browser session. Key attribution is not permission to inspect
someone else's captured prompts. Test with two ordinary users, not only owners.

To sign people in through your organization's identity provider instead of
local passwords, follow [organization sign-in](organization-sign-in.md).
Register `https://ixway.example.com/auth/oidc/callback` and
`https://ixway.example.com/auth/oidc_step_up/callback` with the provider, and
route both through the proxy as [behind an edge sign-in](#edge-sign-in)
describes.

## 5. Connect Codex and set boundaries

Use **Gateway › Providers & Models › Subscription Management → Add
subscription → ChatGPT subscription** for the existing device-code flow. The gateway creates a dedicated
login and takes its refresh ownership only after the helper exits. Uploading a
fresh login file from a dedicated `CODEX_HOME` is the fallback; never transfer a
file still being refreshed by another client. A separately created CLI login
can remain in use. Follow [the lifecycle guide](codex-pooling.md), including the
image's pinned CLI/version requirements and headless login prerequisites.

Record the contributor's **local user ID** at import. Blank in the human UI means
you; an operator importing for a colleague must supply that colleague's active
local UUID. This is recorded custody, not proof of provider identity. Custody is
immutable; it cannot be reassigned by reimport or a policy save. Legacy accounts
and deployment/automation imports without a contributor remain explicitly
deployment-managed, not inferred to belong to an employee.

Each contributor can see only their own secret-free contribution list and can
permanently withdraw it under **Keys & connections** without operator authority.
Withdrawal erases the live encrypted login, fences background writes and blocks
reimport/reconnect/resume for that identity. Suspending, closing or externally
offboarding a contributor pauses their contributions and fences refresh claims;
reactivation does not resume them. Review the offboarding impact before changes.
Already-running provider calls may finish; peer projections converge through
notifications/repair and expire if not refreshed. These are not instantaneous
fleet-wide cancellation or provider-session revocation. Backups can retain old
credentials; use provider account controls when revocation there is required.

Allow only the intended keys and models, wait for recent `active` verification,
and add the account to the gateway. Test model discovery with each member's
key, not only the account's provider list. Keep a direct account target for a
simple start; opt into routing pools and API fallback only after reviewing their
eligibility and financial policy. The account's default 20% **foreground reserve**
is not a private owner reservation. Pool owner reserves are separate policies;
percentages are observations, not exact provider-token reservations.

Subscription cost stays unknown/unallocated unless the **Subscription
requests** [pricing policy](configure/pricing.md#undeclared-prices) records
$0.00 or an estimate. API-equivalent cost is illustrative, not the subscription invoice. A key's
approximate dollar preflight/asynchronous spend cap is not a hard dollar ceiling
and does not cap provider allowance consumption. Do not silently enable a paid
API fallback to make a subscription test pass.

## 6. Decide privacy before inviting traffic

Global capture and each key's capture permission are separate. New client keys
default capture on however they are created. Untick it per key to stop
storing bodies (labels still come from memory), set privacy mode on a key or
project for the full opt-out, or lock capture on or off for every new key with
**New key capture** on Data & Privacy. Ixway's own role keys default it off. Raw bodies default to a
30-day window, while stored blocks and billing history default to indefinite
retention. Choose all windows explicitly, including log and backup retention.
Metadata, hashes, usage and money can remain when readable content is absent.

**Capture off does not mean no model sees prompt content.** Once a labeling
backend is configured, session summaries and ephemeral in-memory analysis default
to enabled. They can send prompt/tool digests to that backend without retaining
raw bodies. Turn off `extract.session_tier` and `extract.ephemeral` independently
(or set `IXWAY_EXTRACT_SESSIONS=false` and `IXWAY_EXTRACT_EPHEMERAL=false`) before
configuring a backend if that processing is unwanted. Explicit environment
`false` values are honored independently; naming a backend no longer implicitly
disables those defaults. No configured backend means those tiers do no work.

Per-key/project privacy mode suppresses content capture and content labeling;
it does not erase settlement metadata or historical backups. Ask content access
and fingerprint contribution have separate permissions. Review
[Data & privacy](configure/data-and-privacy.md),
[Intelligence](configure/intelligence.md) and the intended backend's data policy.
A successful relay does not guarantee durable observation, derivation or an
exact billing ledger under overload.

## 7. Operate, upgrade and recover

- Monitor free disk, database connections, failed/stalled Oban jobs, refresh
  failures, quota freshness, observation drop/degrade counters and derivation
  lag. Test alerts without logging credentials or captured traffic.
- Match shutdown to your accepted stream length. Compose's default drain is
  25 seconds and its stop grace is 35 seconds; a longer generation can be cut
  during deployment. Raise **both** with a flush margin. For Kubernetes include
  preStop time as well; see [shutdown](deployment.md#graceful-shutdown-and-rolling-deploys).
- Stop old refresh owners before starting a restored clone. Restore tests must
  not let two installations refresh the same provider login. A rotated token in
  an old backup can require a fresh login, not a retry loop.
- Before upgrading, take a restorable database backup and preserve the exact
  source/image reference, configuration and keyring. Pull the new release (or
  build it), run its migrations once, and recreate the server with the same
  Compose overrides; [upgrade](https://docs.ixway.ai/upgrade-back-up-and-recover.html#upgrade)
  has the commands.
  Qualify rollback separately: old code is not automatically compatible with a
  new schema. Do not edit shipped migrations or run destructive volume commands.
- Restore into an isolated network, verify decryption with the retained keyring,
  reconcile users, keys and withdrawn contributors before reopening access, then
  confirm observation and provider recovery. A successful dump is not a restore
  drill; [back up and rehearse a restore](#back-up-and-restore) gives the
  commands. A managed installation additionally needs its offline authority fence.
- One VM is a single failure domain. A second gateway sharing Postgres is not
  automatically HA: routing/session pins and authority/cache projections have
  node-local state. Browser cookie signing roots and encryption keys must match;
  libcluster needs private BEAM connectivity and a protected shared cookie, and
  rollout/database budgets still apply. Use the [cluster guide](deployment.md#clustering)
  before adding replicas.

### Back up and rehearse a restore {: #back-up-and-restore}

Run these commands in `deploy/` of the installation. `pg_dump` takes a
consistent snapshot while ixway keeps serving. The copy of `ixway.env` holds
the encryption keyring and the other deployment secrets, so move it into
separate custody, such as a password manager or secret store, not beside the
dump.

```sh
umask 077
mkdir -p ~/ixway-backups ~/ixway-keyring
stamp=$(date -u +%Y%m%dT%H%M%SZ)
docker compose exec -T postgres pg_dump -U ixway -d ixway -Fc > ~/ixway-backups/ixway-$stamp.dump
docker compose exec -T postgres pg_restore --list < ~/ixway-backups/ixway-$stamp.dump > /dev/null
cp ixway.env ~/ixway-keyring/ixway-$stamp.env
git rev-parse HEAD > ~/ixway-backups/ixway-$stamp.revision
docker compose config --images > ~/ixway-backups/ixway-$stamp.images
```

The `pg_restore --list` line reads the dump back and fails on a truncated file.
Restore with the commit and image recorded beside the dump.

To rehearse, restore into a second Compose project from the same checkout and
image. Its network has no outbound access and it publishes no port, so the copy
can reach neither providers nor clients and cannot refresh a provider login
that the live installation holds. `!reset` needs Compose 2.24 or later. Set
`stamp` to the backup you restore, and point `IXWAY_RUNTIME_ENV_FILE` at the
retained keyring, wherever you keep it. If you build from source, put
`compose.build.yaml` after `compose.yaml` in `COMPOSE_FILE`.

```sh
cat > compose.restore.yaml <<'EOF'
# Restore drill: no published port and no outbound network.
services:
  ixway:
    ports: !reset []
networks:
  default:
    internal: true
EOF
stamp=20261217T014118Z
export COMPOSE_PROJECT_NAME=ixway-restore
export COMPOSE_FILE=compose.yaml:compose.restore.yaml
export IXWAY_RUNTIME_ENV_FILE=$HOME/ixway-keyring/ixway-$stamp.env
docker compose up -d --wait postgres
docker compose exec -T postgres pg_restore -U ixway -d ixway --exit-on-error < ~/ixway-backups/ixway-$stamp.dump
docker compose exec -T postgres vacuumdb -U ixway -d ixway --analyze-only --quiet
docker compose up -d
for i in $(seq 1 60); do
  docker compose exec ixway /opt/ixway/bin/ixway rpc ':ok' >/dev/null 2>&1 && break
  sleep 2
done
docker compose exec ixway /opt/ixway/bin/ixway rpc 'IO.inspect(Ixway.Release.rotate_encryption())'
docker compose exec -T postgres psql -U ixway -d ixway -c 'select email, role, status from users order by email'
```

- `docker compose logs migrate` ends with "Migrations already up": the dump and
  the image are the same release.
- `rotate_encryption()` prints `{:ok, 0}`. It decrypts every stored secret
  (provider credentials, Codex logins, authenticator secrets and batch data)
  with the retained keyring. Rows still under an older key ID are re-encrypted
  on the copy alone and counted in place of the `0`.
  `{:error, %{reason: :invalid_ciphertext, …}}` names a store this keyring
  cannot read: find the matching keyring before you rely on the backup.
- The account list matches the live installation.

To end the drill, run `docker compose down --volumes` while
`COMPOSE_PROJECT_NAME=ixway-restore` is still exported. It deletes that
project's database, so check the name first.

To recover onto the copy instead, stop the old installation with
`docker compose stop` in a shell without the exports above. Then, in the drill
shell, run `docker compose down`, which keeps the volumes,
`export COMPOSE_FILE=compose.yaml` and `docker compose up -d`.
The copy then publishes its port and reaches providers again. Put the
`COMPOSE_PROJECT_NAME` and `IXWAY_RUNTIME_ENV_FILE` values into `.env`, so
later commands address the copy. Its network is new, so repeat the
`IXWAY_AUTH_TRUSTED_PROXIES` step in
[section 3](#3-put-https-in-front-of-the-loopback-listener), and check that any
host firewall rule for a local engine admits its addresses.

## Qualification checklist

Source tests are not evidence that your VM, reverse proxy, provider account,
client version or recovery procedure works. Record the exact release/image,
provider, CLI/client version, model, date and result for each deployment check;
keep credentials and prompts out of the record.

| Boundary | Required check before relying on it |
|---|---|
| Host and ingress | [Real-client proxy check](#check-the-proxy): HTTPS/secure cookies, WebSockets, external unbuffered SSE, both organization sign-in callbacks past any edge sign-in, `/internal/` and metrics denied, markers absent from proxy and Ixway logs; actual client-IP limits |
| Database | both pools and migration job; managed CA/hostname verification, wrong CA/hostname refused; extensions and rollout connection budget |
| Organization | two ordinary users, project separation, own keys, fresh-write assurance and independent recovery owner |
| Provider lifecycle | dedicated login, initial models/quota, scheduled refresh, expiry/rotation, reconnect and restart |
| Client/protocol | model discovery, non-streaming and streaming Responses, tool calls/results, cancellation and provider extension fidelity |
| Failure policy | stale/missing quota, 401/403/429/5xx, no eligible account, fallback refused unless expressly authorized |
| Custody | contributor-only withdrawal, offboarding pause, late worker fenced, no auto-resume; provider-side revoke and backups handled separately |
| Privacy and observation | capture off/on per key, analysis off/on independently, privacy mode, retention, degradation/drop visibility |
| Operations | real long stream across shutdown, upgrade of populated data, isolated encrypted restore and mail/recovery |

Ixway's automated regression tests exercise local custody, managed
revocation, runtime configuration and peer fencing. They do **not** establish
live OpenAI compatibility, a finished-image/cloud deployment, end-to-end proxy
TLS or a production backup restore. Complete those rows on the intended host
before treating it as a supported team service.

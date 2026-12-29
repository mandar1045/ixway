# Quickstart: small team

Run Ixway on one always-on host for a small team, behind HTTPS, and see a
teammate's first request in it. This page is the short path. The
[small-team self-hosting guide](team-self-hosting.md) explains each choice,
including managed Postgres, Codex logins and the qualification checklist.

You need a Linux host with Docker, Compose 2.30 or later, `git`, `openssl` and
`curl`, a host name your team can reach over HTTPS, and a provider API key. The
published release image runs on amd64 and arm64. A mail provider
is optional. Without one, you read sign-in links from the operator mailbox
and pass them on.

> #### Back up the keyring {: .warning}
>
> `ixway.env` holds the encryption keys for stored provider credentials. Back
> it up separately from the database. A database backup cannot be read
> without it.

## Set up the host and your team {: #set-up}

1. Prepare the host. Expose only HTTPS (443), and 80 if your certificate
   needs it. Do not expose ports 4000, 5432 or the Erlang distribution ports.

2. Get the newest release and protect the settings files.

   ```sh
   git clone https://github.com/Ixway-Labs/ixway
   cd ixway
   git checkout "$(git tag --list 'v*' --sort=-version:refname | grep -v -- -rc | head -n 1)"
   cd deploy
   cp .env.example .env
   cp ixway.env.example ixway.env
   chmod 600 .env ixway.env
   ```

   The release you check out is the version you run. To run another one, check
   out its tag instead, for example `git checkout v2026.12.2`.

3. Select the release image, generate the secrets and set the public URL.

   ```sh
   sed -i.bak \
     -e "s|^POSTGRES_PASSWORD=.*|POSTGRES_PASSWORD=$(openssl rand -hex 24)|" \
     -e "s|^COMPOSE_FILE=.*|COMPOSE_FILE=compose.yaml|" \
     -e "s|^IXWAY_IMAGE_TAG=.*|IXWAY_IMAGE_TAG=$(git describe --tags --exact-match --exclude '*-rc*' | sed 's/^v//')|" \
     .env
   sed -i.bak \
     -e "s|^SECRET_KEY_BASE=.*|SECRET_KEY_BASE=$(openssl rand -base64 64 | tr -d '\n')|" \
     -e "s|^IXWAY_ADMIN_TOKEN=.*|IXWAY_ADMIN_TOKEN=$(openssl rand -hex 32)|" \
     -e "s|^IXWAY_ENCRYPTION_KEYS=.*|IXWAY_ENCRYPTION_KEYS={\"deployment-v1\":\"$(openssl rand -base64 32)\"}|" \
     -e "s|^IXWAY_PUBLIC_URL=.*|IXWAY_PUBLIC_URL=https://<HOST_NAME>|" \
     -e "s|^PHX_HOST=.*|PHX_HOST=<HOST_NAME>|" \
     ixway.env
   rm -f .env.bak ixway.env.bak
   grep '^IXWAY_IMAGE_TAG=' .env
   ```

   **Check:** the last line prints the release you checked out, such as
   `IXWAY_IMAGE_TAG=2026.12.2`. `<HOST_NAME>` is the name your team opens in a
   browser, such as `ixway.example.com`. Every link Ixway generates uses
   `IXWAY_PUBLIC_URL`.
   Non-loopback installs need HTTPS; see
   [public origin and HTTPS](deployment.md#public-origin-and-https).

4. Optional: add mail. To email sign-in links and invitations, add a provider
   to `ixway.env`.

   ```text
   MAILER_ADAPTER=resend
   MAILER_API_KEY=<PROVIDER_API_KEY>
   MAILER_FROM=ixway <ixway@example.com>
   ```

   `MAILER_ADAPTER` is one of `resend`, `brevo`, `postmark`, `sendgrid` or
   `mailgun`; `mailgun` also needs `MAILER_DOMAIN`. `MAILER_FROM` must be a
   sender the provider has verified.

5. Start Ixway, then wait until it answers on the host. This needs port 4000
   free on `127.0.0.1`; if it is not,
   [set another host port](troubleshooting.md#another-port) first.

   ```sh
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

   The first start downloads the image. To compile Ixway yourself, first
   [build from source](quickstart-homelab.md#build-from-source).
   **Check:** the loop prints
   `{"status":"ready"}`. If `migrate` fails or Ixway is not ready within three
   minutes, it stops and prints the state of each container and the last log lines of `migrate` and
   `ixway`; look the message up in
   [First-run troubleshooting](troubleshooting.md#install).

6. Put HTTPS in front of `127.0.0.1:4000`. The proxy must pass WebSockets
   and must not buffer responses. It also answers the internal management
   and metrics paths itself, so they stay private. With Caddy, which gets a
   certificate for you:

   ```text
   {
       log default {
           exclude http.log.error http.handlers.reverse_proxy
       }
   }

   <HOST_NAME> {
       respond /internal/* 404
       respond /metrics* 404
       reverse_proxy 127.0.0.1:4000 {
           flush_interval -1
       }
   }
   ```

   Sign-in and invitation links carry their token in the URL. The first block
   keeps Caddy's error entries, which quote the full URL and headers, out of
   its log. Before you add an access log, an edge sign-in or organization
   sign-in, use the
   [self-hosting guide's proxy configuration](team-self-hosting.md#access-logs).

   On a tailnet, `tailscale serve --bg http://127.0.0.1:4000` serves the host
   at its `https://….ts.net` name; use that name as `<HOST_NAME>`. For nginx,
   see the [self-hosting guide](team-self-hosting.md). **Check:**
   `curl -fsS 'https://<HOST_NAME>/readyz?surface=application'` prints
   `{"status":"ready"}`.

7. Tell Ixway the address the proxy connects from, so sign-in limits apply
   to each client rather than to the proxy. Behind Docker's published port,
   that address is the gateway of Ixway's Compose network.

   ```sh
   gateway=$(docker inspect --format '{{range .NetworkSettings.Networks}}{{.Gateway}}{{end}}' "$(docker compose ps -q ixway)")
   sed -i.bak "s|^IXWAY_AUTH_TRUSTED_PROXIES=.*|IXWAY_AUTH_TRUSTED_PROXIES=$gateway/32|" ixway.env
   rm -f ixway.env.bak
   docker compose up -d
   ```

   Recreate the stack the same way after any other `ixway.env` change.
   **Check:** open `https://<HOST_NAME>/users/log-in`, then
   `docker compose logs ixway | grep -c 'Ignoring X-Forwarded-For'` prints
   `0`. The gateway can change when the Compose network is recreated, for
   example after `docker compose down`. Run this step again then.

8. Create the owner and sign in. Follow steps 5 to 8 of the
   [homelab quickstart](quickstart-homelab.md#install), opening
   `https://<HOST_NAME>/users/log-in` instead of `localhost`. With mail set up,
   the link arrives by email instead of the operator mailbox. Optionally add an
   authenticator in the **Account security** panel of **Account settings**.

9. Add a provider. Open **Gateway › Providers & Models › Cloud Providers ›
   Add provider** and finish the wizard with **Save provider**. See
   [Connect a provider](connect-a-provider.md) for local engines and
   subscriptions, and [pricing](pricing.md) for how cost is worked out.

10. Decide privacy before traffic arrives. New client keys capture request
    and response bodies by default. Open **Settings › Data & Privacy** to set
    retention, or to lock capture with **New key capture**. A key or project
    in privacy mode stores no bodies. See
    [body capture](data-and-privacy.md#capture).

11. Invite your team. Open **Settings › Access › Accounts** and choose
    **Invite**. Invite a second owner too, so you can recover access. Without
    mail, copy the private link and send it yourself. **Check:** a teammate
    creates their own key, sends a request, and it appears under
    **Gateway › Requests** in **Live**.

<figure class="ix-shot"><img class="ix-shot-light" src="images/access-invite-someone-light.webp" alt="Settings › Access on the Accounts tab, with the Invite Someone dialog open over the account list: an email address entered, and the Role, Access scope and Disclosure permissions fields below it." width="1440" loading="lazy"><img class="ix-shot-dark" src="images/access-invite-someone-dark.webp" alt="Settings › Access on the Accounts tab, with the Invite Someone dialog open over the account list: an email address entered, and the Role, Access scope and Disclosure permissions fields below it." width="1440" loading="lazy"></figure>

Stuck? See [First-run troubleshooting](troubleshooting.md).

## Next steps {: #next-steps}

- [Bring your team](bring-your-team.md): roles, projects, disclosure and how
  teammates join.
- [Connect your tools](connect-your-tools.md): set up each teammate's coding
  agent or app.
- [Small-team self-hosting](team-self-hosting.md): backups, upgrades and the
  checks to run before you rely on the service.

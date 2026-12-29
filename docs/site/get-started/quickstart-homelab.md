# Quickstart: homelab

Run Ixway on one machine for yourself, and see your first request in it. You
start the published release image with Docker Compose, then reach it at
`http://localhost:4000` from the same machine.

{: diagram="first-run" alt="The first run: install, create the owner, sign in, add a provider, create a key, send a request, see it in Ixway"}

You need Docker with Compose 2.30 or later, `git`, `openssl`, `curl`, and an
API key for a cloud provider such as Anthropic or OpenAI. The image runs on
amd64 and arm64 and needs no registry login. You do not need a mail provider.
Ixway keeps sign-in links in a private operator mailbox that you read from the
command line.

> #### The release you check out is the version you run {: .info}
>
> Step 1 checks out the newest release tag, and step 2 selects the image with
> the same version. To run another release, check out its tag in step 1, for
> example `git checkout v2026.12.2`. To compile Ixway yourself, see
> [Build from source instead](#build-from-source).

## Install and send a first request {: #install}

1. Get the newest release, copy the example settings and make the copies
   private.

   ```sh
   git clone https://github.com/Ixway-Labs/ixway
   cd ixway
   git checkout "$(git tag --list 'v*' --sort=-version:refname | grep -v -- -rc | head -n 1)"
   cd deploy
   cp .env.example .env
   cp ixway.env.example ixway.env
   chmod 600 .env ixway.env
   ```

   Git says you are in a "detached HEAD" state. That is expected: you are on
   a release, not on a branch.

2. Select the release image, generate the secrets and set the public URL. Run
   this in `deploy/`.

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
     -e "s|^IXWAY_PUBLIC_URL=.*|IXWAY_PUBLIC_URL=http://localhost:4000|" \
     -e "s|^PHX_HOST=.*|PHX_HOST=localhost|" \
     ixway.env
   rm -f .env.bak ixway.env.bak
   grep '^IXWAY_IMAGE_TAG=' .env
   ```

   **Check:** the last line prints the release you checked out, such as
   `IXWAY_IMAGE_TAG=2026.12.2`. `IXWAY_PUBLIC_URL` is the origin in every link
   Ixway generates, sign-in links included, and `PHX_HOST` is its host name.
   Keep `ixway.env` private: its encryption key protects the provider
   credentials you store.

3. Check that port 4000 is free on this machine.

   ```sh
   curl -s -o /dev/null --max-time 5 http://127.0.0.1:4000
   [ $? -eq 7 ] && echo 'port 4000 is free' || echo 'port 4000 is in use'
   ```

   If it is in use, [set another host port](troubleshooting.md#another-port)
   before you go on, and use that port in place of `localhost:4000` below.
   Otherwise Ixway cannot start, or another program answers in its place.

4. Start Ixway, then wait until it answers. The first start downloads the
   image.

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

   Postgres starts first, then a one-shot `migrate` service, then Ixway. The
   loop ends when it prints `{"status":"ready"}`. If `migrate` fails, or Ixway
   is not ready within three minutes, the loop stops and prints the state of
   each container and the last log lines of `migrate` and `ixway`, without
   printing your settings files. Look the message up in
   [First-run troubleshooting](troubleshooting.md#install). If the logs show
   Ixway still starting, run the loop again.

5. Create yourself as the owner. This works once per installation.

   ```sh
   docker compose exec ixway /opt/ixway/bin/ixway rpc \
     'IO.inspect(Ixway.Release.bootstrap_owner("<YOUR_EMAIL>"))'
   ```

   `<YOUR_EMAIL>` is the address you will sign in with. Success prints
   `{:ok, %{…}}` with your email and `role: "owner"`.

6. Request a sign-in link. Open `http://localhost:4000/users/log-in`, enter
   the same email and choose **Send magic link**. Use `localhost`, not
   `127.0.0.1`, so the address matches `IXWAY_PUBLIC_URL`.

7. Read the link from the operator mailbox within five minutes.

   ```sh
   docker compose exec ixway /opt/ixway/bin/ixway rpc \
     'Ixway.Release.take_local_mail("<YOUR_EMAIL>") |> IO.inspect()'
   ```

   Open the `http://localhost:4000/users/log-in/…` link it prints, then choose
   **Confirm and stay logged in**. Reading the mail removes it, so run the
   command once. The sign-in page shows both commands under
   **I operate this instance**.

8. Set a password. Open the account menu (top right), choose
   **Account settings**, and fill in the **Password** panel with at least 12
   characters. Choose **Save Password**. Changing settings and creating keys
   needs a recent password sign-in, and saving signs you in with it.

9. Add a provider. Open **Gateway › Providers & Models › Cloud Providers** and
   choose **Add provider**. Pick the provider, paste its API key and choose
   **Check connection**. Choose the models to offer, then
   **Continue to prices** and **Save provider**. Nothing is written until you
   save. For an API that is not listed, choose the
   [**OpenAI-compatible** tile](connect-a-provider.md#openai-compatible). To
   use a local engine such as Ollama instead, see
   [Connect a provider](connect-a-provider.md#local).

10. Create a key. Open **Personal › Keys & connections**, choose **Connect a harness**,
    pick a **Harness API** and a model, and leave **Public Ixway URL** as
    `http://localhost:4000`. Choose **Mint and connect**. Copy the `ixk_…` key
    now: it is shown once. Then export it in your terminal.

    ```sh
    export IXWAY_API_KEY='ixk_…'
    ```

    Replace `ixk_…` with the key from the page, and keep the single quotes.
    The page also shows paste-ready configuration for your harness, which
    exports the same variable.

11. Send a request and watch it arrive. Open **Gateway › Requests** and choose
    **Live**. Then list the models your key can use, and send a message with
    one of their `id` values.

    ```sh
    curl -sS http://localhost:4000/v1/models -H "x-ixway-key: $IXWAY_API_KEY"
    curl -sS http://localhost:4000/v1/messages \
      -H "x-ixway-key: $IXWAY_API_KEY" \
      -H "anthropic-version: 2023-06-01" \
      -H "content-type: application/json" \
      -d '{"model":"<MODEL_ID>","max_tokens":64,"messages":[{"role":"user","content":"Say hello"}]}'
    ```

    `<MODEL_ID>` is an `id` from the first response. **Check:** the reply
    contains the model's answer, and the request appears in **Live** within a
    few seconds. If the page was opened late, choose **History**.

<figure class="ix-shot"><img class="ix-shot-light" src="images/requests-live-first-row-light.webp" alt="Gateway › Requests in Live mode with one row: the request that just arrived, showing its time, status, model, tokens and cost." width="1440" loading="lazy"><img class="ix-shot-dark" src="images/requests-live-first-row-dark.webp" alt="Gateway › Requests in Live mode with one row: the request that just arrived, showing its time, status, model, tokens and cost." width="1440" loading="lazy"></figure>

Something went wrong? See [First-run troubleshooting](troubleshooting.md).
For what a request costs, see [pricing](pricing.md).

## Build from source instead {: #build-from-source}

Skip this section if you run the release image. To compile Ixway from your
checkout, do steps 1 to 3 above, then run this in `deploy/`:

```sh
sed -i.bak \
  -e "s|^COMPOSE_FILE=compose.yaml|COMPOSE_FILE=compose.yaml:compose.build.yaml|" \
  -e "s|^IXWAY_BUILD_REVISION=.*|IXWAY_BUILD_REVISION=$(git rev-parse HEAD)|" \
  .env
rm -f .env.bak
docker compose build ixway
```

Then continue at step 4. `COMPOSE_FILE` now makes every `docker compose`
command in `deploy/` use the image you built, and `IXWAY_BUILD_REVISION`
records its commit. The build compiles the release and its numerical
libraries. Expect it to take a while and to need a good share of Docker's
memory.

## Next steps {: #next-steps}

- [Connect your tools](connect-your-tools.md): point Claude Code, Codex, an
  SDK or your own app at Ixway.
- [Connect a provider](connect-a-provider.md): add more providers, local
  engines or subscriptions.
- [Check an invoice](check-an-invoice.md): reconcile a provider's
  invoice against the usage and cost Ixway recorded.
- [Bring your team](bring-your-team.md): invite people once Ixway runs on a
  shared host.

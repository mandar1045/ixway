<p align="center"><img src="design/telemetry/brand/svg/ixway-lockup-tile.svg" width="260" alt="Ixway"></p>

<p align="center">Ixway is an open-source AI gateway for your coding agents, apps and teams.<br><strong>See, govern and optimize every AI token your organization sends through it.</strong></p>

<p align="center"><a href="https://ixway.ai">Website</a> · <a href="https://docs.ixway.ai">Documentation</a> · <a href="#self-host-ixway">Quickstart</a> · <a href="https://github.com/Ixway-Labs/ixway/discussions">Discussions</a></p>

<p align="center"><a href="https://github.com/Ixway-Labs/ixway/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-AGPL--3.0-4a6600?labelColor=0a0d12" alt="License: AGPL-3.0"></a> <a href="https://github.com/Ixway-Labs/ixway/releases/latest"><img src="https://img.shields.io/github/v/release/Ixway-Labs/ixway?label=release&amp;labelColor=0a0d12&amp;color=4a6600" alt="Latest release"></a></p>

<p align="center"><picture><source media="(min-width: 641px) and (prefers-color-scheme: dark)" srcset="docs/readme/hero-dark.svg"><source media="(prefers-color-scheme: dark)" srcset="docs/readme/hero-phone-dark.svg"><source media="(max-width: 640px)" srcset="docs/readme/hero-phone-light.svg"><img src="docs/readme/hero-light.svg" width="838" alt="Animation: requests from Claude Code, Codex, Cursor and OpenCode pass through Ixway to cloud and local models. Ixway lists each request with its model and estimated cost, and marks the part that was waste. Illustrative figures."></picture></p>

## Replay a session

Open a session and watch it back: which agent was working, which tool it called,
which model answered, and what it had cost by then. Costs are estimates, worked
out from the usage each provider reports and the prices stored in Ixway. When
there is no price for a request, Ixway says so instead of showing $0.

Guide: [Review a session](https://docs.ixway.ai/review-a-session.html)

<p align="center"><picture><source media="(min-width: 641px) and (prefers-color-scheme: dark)" srcset="docs/readme/replay-dark.svg"><source media="(prefers-color-scheme: dark)" srcset="docs/readme/replay-phone-dark.svg"><source media="(max-width: 640px)" srcset="docs/readme/replay-phone-light.svg"><img src="docs/readme/replay-light.svg" width="838" alt="Animation: a playhead crosses one coding session of 47 turns. The estimated cost climbs from $1.75 to $11.34 while a list shows what the agent read, delegated, tested and edited. Illustrative figures."></picture></p>

## Find wasted tokens

Some of what you pay for does no work: context sent again above the cache rate,
tool definitions a turn never used, output nobody received. Ixway prices each kind
and lists the requests behind the context it saw twice and the output that was
cut off. It also flags patterns, such as a large tool result sent again turn
after turn, or a tool call that keeps failing.

Guide: [Find waste](https://docs.ixway.ai/find-waste.html)

<p align="center"><picture><source media="(min-width: 641px) and (prefers-color-scheme: dark)" srcset="docs/readme/waste-dark.svg"><source media="(prefers-color-scheme: dark)" srcset="docs/readme/waste-phone-dark.svg"><source media="(max-width: 640px)" srcset="docs/readme/waste-phone-light.svg"><img src="docs/readme/waste-light.svg" width="838" alt="Animation: of one session's $11.34, $3.52 went on context sent again above the cache rate, $0.36 on unused tool definitions and $0.20 on discarded output. These are leads to check, not proven savings. Illustrative figures."></picture></p>

## Choose which model gets which work

Put your models in a routing profile, in the order you want them tried, and set
the lowest quality you will accept. Cloud models and your own hardware can share
a profile: Ixway works with vLLM, SGLang, llama.cpp and Ollama. If a model is
rate limited or down, the next one takes over. You can also let
a strategy pick for you, and try it in Shadow mode first: it records what it
would have picked while your own order stays in charge.

Guide: [Routing](https://docs.ixway.ai/routing.html)

<p align="center"><picture><source media="(min-width: 641px) and (prefers-color-scheme: dark)" srcset="docs/readme/routing-dark.svg"><source media="(prefers-color-scheme: dark)" srcset="docs/readme/routing-phone-dark.svg"><source media="(max-width: 640px)" srcset="docs/readme/routing-phone-light.svg"><img src="docs/readme/routing-light.svg" width="838" alt="Animation: planning work needs Frontier quality, so a cloud model answers. Test work accepts Standard quality, so a local model answers first, with a cloud model next if it fails. Illustrative figures."></picture></p>

## Keep the tools you use

Point a tool at Ixway by changing its base URL and key. Ixway Connect can do it
for you: it shows each change first and can undo it. Claude Code and Codex can
keep signing in with your own subscription. Cursor sends requests from its own
servers, so it needs an Ixway address the internet can reach.

Guide: [Connect your tools](https://docs.ixway.ai/connect-your-tools.html)

<p align="center"><picture><source media="(min-width: 641px) and (prefers-color-scheme: dark)" srcset="docs/readme/tools-dark.svg"><source media="(prefers-color-scheme: dark)" srcset="docs/readme/tools-phone-dark.svg"><source media="(max-width: 640px)" srcset="docs/readme/tools-phone-light.svg"><img src="docs/readme/tools-light.svg" width="838" alt="Ixway works with Claude Code, Codex, Cursor, OpenCode, Gemini CLI, Copilot CLI, Aider, Continue, Pi, Lemieux, Cline, Zed and more. Two settings change: the base URL and the key."></picture></p>

## See it in the app

A session's replay, with made-up data. Pick any point on the track to see what
each agent was doing.

<p align="center"><a href="docs/site/images/session-replay-multi-agent-light.webp"><picture><source media="(min-width: 641px) and (prefers-color-scheme: dark)" srcset="docs/site/images/session-replay-multi-agent-dark.webp"><source media="(prefers-color-scheme: dark)" srcset="docs/readme/app-replay-phone-dark.webp"><source media="(max-width: 640px)" srcset="docs/readme/app-replay-phone-light.webp"><img src="docs/site/images/session-replay-multi-agent-light.webp" width="838" alt="The Replay tab in Ixway: two agents with their models and tool calls, a track with a playhead at 25 seconds, the cost so far, and a list telling the story of the session."></picture></a></p>

<p align="center"><a href="https://ixway.ai/#overview"><picture><source media="(min-width: 641px) and (prefers-color-scheme: dark)" srcset="docs/readme/overview-dark.svg"><source media="(prefers-color-scheme: dark)" srcset="docs/readme/overview-phone-dark.svg"><source media="(max-width: 640px)" srcset="docs/readme/overview-phone-light.svg"><img src="docs/readme/overview-light.svg" width="838" alt="Watch the 37-second overview on ixway.ai. You know what you spent on AI last month. Do you know where it went?"></picture></a></p>

## Self-host Ixway

Anyone can host Ixway, on a laptop, a machine at home or a server for a team.
It is free software under the
[AGPL-3.0](https://github.com/Ixway-Labs/ixway/blob/main/LICENSE): run it, change it and use it at work.

### Get it running

1. Get the newest release, fill in the settings files and start its image with Docker Compose.
2. Create your owner account and sign in.
3. Add a provider, then create an Ixway key.
4. Send a request with that key and watch it arrive on the **Live** page.

Two quickstarts give every command:

- [Homelab quickstart](https://docs.ixway.ai/quickstart-homelab.html): just you, on one machine.
- [Small-team quickstart](https://docs.ixway.ai/quickstart-team.html): one shared host, behind HTTPS.

You need Docker with Compose, `git`, and a provider API key or a model running
locally. The [published image](https://github.com/Ixway-Labs/ixway/pkgs/container/ixway)
runs on amd64 and arm64. You can also
[build from source](https://docs.ixway.ai/quickstart-homelab.html#build-from-source). For
running it long term, see the [deployment guide](https://docs.ixway.ai/deployment.html).

### Connect your providers

Use one of these or mix them. Each is added in Ixway under **Providers & Models**.

| What you have | How it connects |
|---|---|
| An API key | Ixway stores it encrypted. Anthropic, OpenAI, Google Gemini, OpenRouter, Groq and more. [Connect a provider](https://docs.ixway.ai/connect-a-provider.html#cloud) |
| Your own Claude Code or Codex login | The tool stays signed in as you. Ixway forwards the login and holds no copy. [Connect your tools](https://docs.ixway.ai/connect-your-tools.html#sign-in) |
| One or more ChatGPT subscriptions of your own | Ixway holds the sign-in and can balance work across the accounts. [Codex pooling](https://docs.ixway.ai/codex-pooling.html) |
| A cloud platform | AWS Bedrock and Google Vertex use the server's cloud identity. [Cloud setup](https://docs.ixway.ai/deployment.html#provider-native-reqllm-backends). Azure OpenAI uses an API key. [Azure settings](https://docs.ixway.ai/providers-openai-compatible.html#provider-table). None of the three has been tested against a live account yet. |
| Another OpenAI-compatible API | Give Ixway its address and key. [Provider list, with test status](https://docs.ixway.ai/providers-openai-compatible.html#provider-table) |
| A model on your own hardware | Ollama, vLLM, SGLang or llama.cpp, by address. [Add a local engine](https://docs.ixway.ai/connect-a-provider.html#local) · [Several machines](https://docs.ixway.ai/local-inference-fleet.html) |

Ixway supporting a subscription or a login does not mean the provider permits
that use. Check your plan, and read the [provider terms](#provider-terms) note.

### Connect your apps

An app needs two things: Ixway's address as its base URL, and an Ixway key. The
OpenAI, Anthropic and Google SDKs then work as they are.
[Call the gateway](https://docs.ixway.ai/call-the-gateway.html) covers the requests.
[Ixway Connect](https://github.com/Ixway-Labs/ixway/blob/main/sdk/connect/README.md) sets up coding tools for you, and the
[client SDKs](https://docs.ixway.ai/client-sdks.html) add checks and tracing to your own code.

Questions are welcome in
[Discussions](https://github.com/Ixway-Labs/ixway/discussions).

---

## Reference

[Install details](#install-details) · [Documentation](#documentation) ·
[Development](#development-requirements) · [Using the gateway](#using-the-gateway) ·
[Tests](#tests) · [Clustering](#background-jobs-and-clustering) ·
[Agent tooling](#agent-tooling) · [License](#license)

Ixway is built with Elixir on the BEAM. It routes requests and traces usage and
spend across models, people and projects. One installation serves one
organization and can run on a single host or a cluster. Advanced commercial
analysis is optional.

## Install details

The quickstarts run the published image of the release you check out, and stop
with diagnostics if Ixway does not become ready within three minutes. The
[Compose installation](docs/deployment.md#pulling-and-starting-a-promoted-image) and the
[single-host team guide](docs/team-self-hosting.md) explain each setting. To build the
image yourself, add `deploy/compose.build.yaml` as in
[building an image](docs/deployment.md#building-and-starting-an-image).
After migration, create the first owner from the Compose directory:

```sh
docker compose exec ixway /opt/ixway/bin/ixway rpc 'Ixway.Release.bootstrap_owner("you@example.com")'
```

Open Ixway, choose **Send magic link**, then expand **I operate this instance** to retrieve it.
Set a password in Account settings for protected changes. We recommend adding an authenticator there too.

## Documentation

- [Documentation map](docs/documentation-map.md)
- [Implementation roadmap](docs/roadmap.md) — unfinished work only
- [Architecture](docs/architecture.md) — current engineering contracts
- [Decision registry](docs/adr/architecture-decisions.md) — decision summaries by ADR number
- [API and harness integration](docs/api.md), [small-team self-hosting](docs/team-self-hosting.md),
  [deployment reference](docs/deployment.md),
  [operability](docs/operability.md), and
  [application execution observability](docs/execution-observability.md)
- [Python, TypeScript, and Elixir client SDKs](https://github.com/Ixway-Labs/ixway/blob/main/sdk/README.md)

`MIX_ENV=test mix docs --warnings-as-errors` builds the maintained guides and
module reference as grouped ExDoc pages. Open `doc/overview.html` locally.
`MIX_ENV=test mix docs.site` builds the public documentation site into
`doc/site/`: user and operator guides, the configuration guide and generated
settings reference, with no module reference. Only the roadmap tracks
unfinished work.

<a id="requirements"></a>

## Development requirements

- Erlang and Elixir as pinned in
  [`.tool-versions`](https://github.com/Ixway-Labs/ixway/blob/main/.tool-versions)
  (`mise install` or `asdf install`)
- PostgreSQL 19 for the bundled Compose stack and CI. PostgreSQL 18
  is available for external databases and retained-volume rollback. See
  [upgrading the bundled PostgreSQL](docs/deployment.md#upgrading-the-bundled-postgres).
- EPMD running locally (`epmd -daemon`). The test suite boots peer nodes, and
  without EPMD it fails at startup with `:nodistribution`.

## Run from a development checkout

```sh
mix setup          # deps, database, assets
mix phx.server     # or: iex -S mix phx.server
```

Development and test databases default to port 5432; set `PGPORT` when your
local PostgreSQL uses another port. Put machine-specific development backends
and listener overrides in the optional, gitignored `config/dev.local.exs`.

Then create the first owner. Registering does not: public registration needs
an invitation and never grants ownership. Install the owner once from this
checkout:

```sh
mix ixway.accounts.bootstrap you@example.com
```

Visit [`localhost:4000`](http://localhost:4000) and request a login link at
`/users/log-in` for that address; it lands in the local mailbox at
`/dev/mailbox`. Invite everyone else from **Settings › Access**.

## Using the gateway

Three steps take a fresh install to its first request. The dashboard's
Overview and Live tail link them in this order while no traffic has arrived.

**1. Add a provider.** Sign in and open **Gateway › Providers & Models**, then
**Add provider**: a cloud provider with its API key, a local engine such as
Ollama, or a provider whose harness sends its own login. `config/dev.exs`
carries a worked example (Anthropic cloud plus a local Ollama) that a fresh
install starts from, but it is bootstrap only: after the first save in
Settings, the topology saved in the dashboard is what the gateway uses, and
backend changes in `config/*.exs` are no longer read. Prices come from
**Settings › Instance › Operations → Refresh provider pricing** (or
`mix ixway.pricing.seed`).

**2. Get a key.** There is one recommended path for each situation:

- **In the browser, open [`/me/keys/connect`](http://localhost:4000/me/keys/connect)**
  (Connect a harness). It mints a key, plus a separate telemetry key, with
  configuration ready to paste for Claude Code, Codex, or an Anthropic or
  OpenAI SDK. Choose who signs in to the provider: *this gateway*, with a
  provider key stored on the backend, or *the harness, with its own login* — a
  Claude subscription, Codex signed in with ChatGPT, or the SDK's own API
  key.
- **For a plain key with a budget or rate limit**, use **Settings › Access ›
  Credentials → Mint a key**. The result shows the same
  ready-to-paste configuration.
- **For scripts and CI**, `mix ixway.gen.key --name ci-bot` prints a key once.

The dashboard's generated snippets read the key from `IXWAY_API_KEY` and send it
in the `x-ixway-key` header (or as a Bearer token). The interactive setup below
can instead collect the key through a hidden prompt.

**3. Point a harness at the gateway** and watch requests arrive at
[Requests in Live mode](http://localhost:4000/requests?mode=live).

**Interactive setup — Ixway Connect (Python 3.11+).** From this checkout:

```sh
python3 -m venv .venv-connect
.venv-connect/bin/python -m pip install ./sdk/connect
source .venv-connect/bin/activate
ixway connect
```

Choose any combination of **Codex, Claude Code, Cursor, OpenCode, Pi and
Lemieux** in one setup. Enter your instance URL and the inference key from
step 2; setup checks discovery, previews changes, and installs companion
skills alongside the configuration. Cursor's endpoint step still uses its
Models settings UI. Restart the selected harnesses afterward.

Use `ixway doctor` to check discovery and `ixway disconnect --harnesses all`
to restore unchanged configuration. Discovery does not submit a model request.
See the [setup guide](https://github.com/Ixway-Labs/ixway/blob/main/sdk/connect/README.md) for authentication modes, private
credential storage, configuration precedence and recovery. The manual examples
below remain available.

The developer footer also links the version-matched
[`/api-docs`](http://localhost:4000/api-docs); machine clients start at
`GET /.well-known/ixway` or download `GET /openapi.json`.

`GET /v1/models` is authenticated and deterministic. Clients use an explicit
model or an entry whose `ixway_default_for` contains their ingress dialect;
they must not treat the first array entry or a provider-looking name as an
implicit default. It lists only models the presented credentials can use, so
a key on its own does not list the models of a backend that takes the
harness's own login.

### Claude Code

```sh
export IXWAY_API_KEY='ixk_…'                                  # the key from step 2
export ANTHROPIC_BASE_URL=http://localhost:4000                # no /v1 — the SDK appends it
export ANTHROPIC_CUSTOM_HEADERS="x-ixway-key: $IXWAY_API_KEY"
unset ANTHROPIC_API_KEY                                        # keeps Claude Code on its own login
claude
```

With a backend that takes the harness's own login, Claude Code keeps its
subscription login and the gateway holds no Anthropic credential. With a
backend whose Anthropic key is stored in the gateway, the gateway sends that
key upstream instead.

### OpenAI SDKs

OpenAI-dialect clients point at the same gateway and get their own wire back —
`POST /v1/chat/completions`, OpenAI-shaped errors, and `prompt_tokens`
accounted with its own cache semantics:

```sh
export IXWAY_API_KEY='ixk_…'
export OPENAI_BASE_URL=http://localhost:4000/v1
export OPENAI_API_KEY="$IXWAY_API_KEY"            # when the gateway holds the provider key
```

To send your own OpenAI key instead, keep `OPENAI_API_KEY` as your provider
key and send the Ixway key as an extra `x-ixway-key` header.

The same base URL serves `POST /v1/embeddings` for embedding models listed on
an OpenAI-dialect backend. The request is relayed unchanged and is never
translated, so codebase indexers and RAG tools can use the gateway too.

### Gemini CLI and Google GenAI SDKs

Gemini clients speak the Gemini API (`/v1beta/models/{model}:generateContent`).
Point them at the gateway origin and use the Ixway key as the Gemini API key:

```sh
export GOOGLE_GEMINI_BASE_URL=http://localhost:4000   # no /v1beta
export GEMINI_API_KEY="$IXWAY_API_KEY"
```

A Google backend gets the bytes unchanged; any other backend serves the request
translated into Gemini's response shape. Only API-key mode is supported: Gemini
CLI's Google login is never routed through Ixway, per Google's terms.

### Codex

Codex CLI speaks only the Responses API, and is pointed at a gateway through
`~/.codex/config.toml`. There are two ways to run it; choose one per ChatGPT
login:

- **Codex keeps your own ChatGPT login (client passthrough).** Use this for
  one person on their own machine: Codex signs in as you, and the gateway
  forwards that login upstream and holds none, so you keep using the Codex
  CLI as normal. It needs a Codex backend in **Gateway › Providers & Models**
  that takes the harness's own login (`config/dev.exs` declares one).

  ```toml
  model_provider = "ixway"

  [model_providers.ixway]
  name = "Ixway"
  base_url = "http://localhost:4000/v1"   # Responses clients do send /v1
  wire_api = "responses"
  requires_openai_auth = true             # forwards your ChatGPT login
  env_http_headers = { "x-ixway-key" = "IXWAY_API_KEY" }
  ```

- **A gateway-managed, pooled Codex subscription account.** Use this to run
  your own ChatGPT subscription across several of your keys or harnesses, or
  to balance several accounts you hold. OpenAI's terms govern who may use each
  account; see [Managed Codex pooling](docs/codex-pooling.md). In **Gateway › Providers & Models →
  ChatGPT Connections**, use **Sign in with ChatGPT** (the existing device-code
  flow). A fresh login-file upload from a dedicated `CODEX_HOME` is the fallback.
  Choose which keys and models may use it, then add it to the gateway from its
  card. Ixway takes refresh ownership of that dedicated login: **do not use its
  login file elsewhere**. A separately created CLI/IDE login can remain in use.
  Codex then sends only its Ixway key:

  ```toml
  model_provider = "ixway"

  [model_providers.ixway]
  name = "Ixway"
  base_url = "http://localhost:4000/v1"
  env_key = "IXWAY_API_KEY"
  wire_api = "responses"
  requires_openai_auth = false
  ```

  The account's card shows this configuration once it is added. See
  [Managed Codex pooling](docs/codex-pooling.md).

Codex routes across dialects like any other client: `codex exec -m gemma4:12b`
against a gateway whose Ollama backend serves that model runs the turn locally,
translated in both directions, and the ledger records what it *would* have cost
on the declared baseline.

Any Anthropic-dialect SDK works the same way (`base_url` without `/v1`).
Dialect-matched passthrough preserves provider content and extensions. Explicit
routing, shaping and cache policies can change forwarded requests; stream
keepalives add client-side comments. Off-path settlement extracts available
provider usage, applies effective-dated pricing and records the declared-baseline
counterfactual. Readable capture requires both the global switch (on for new installations)
and the key's permission. Missing usage or prices remain unknown, and pipeline
overload/failure can leave gaps. Watch recorded requests
live at [Requests in Live mode](http://localhost:4000/requests?mode=live) (requires a logged-in account).

Budgets are enforced per key (daily, weekly or monthly, set when the key is
minted), and the Credentials tab of Settings → Access (`/configure/access`) shows each budgeted key's spend and
what is left this window. `mix bench.overhead` measures the gateway's own
added latency against a local stub — direct-vs-proxied in the same run.

See the [changelog](CHANGELOG.md) and
[versions and verified builds](docs/deployment.md#versions-and-verified-builds)
for the version scheme and how to check a container build.

## Tests

```sh
mix test                 # all ordinary tests
mix test.property        # generated inputs and invariants
mix test.regression      # known defects and their controls
mix test.harness_timing  # real launch timing against a local HTTP stub
mix test.distributed     # multi-node tests
```

Multi-node tests are tagged `@tag :distributed`. Because LocalCluster has to
rename the node before the application tree boots, the whole suite runs with
`--no-start` and `test/test_helper.exs` starts `:ixway` itself.

## Before you push

```sh
mix precommit
```

That alias runs audits, compilation with warnings as errors, formatting,
Credo, architecture and dependency rules, xref, Sobelow, ExDoc, JavaScript
contracts and the full ordinary ExUnit suite. The harness timing check then
runs on its own. SDK checks, populated upgrades, peer tests, Dialyzer,
gateway overhead and container qualification have separate lanes.
Run the additional checks required by the changed contract; [testing](docs/testing.md)
and [agent guidelines](https://github.com/Ixway-Labs/ixway/blob/main/AGENTS.md) define them.

## Background jobs and clustering

Background work is [Oban](https://hexdocs.pm/oban), backed by Postgres, which
also means it coordinates across the cluster without any extra machinery. Tests
run with `testing: :manual`, so they assert jobs were *enqueued* rather than
executing them.

Node discovery is [libcluster](https://hexdocs.pm/libcluster), configured via
`config :libcluster, :topologies`. It defaults to `[]` — a single node — and
`priv/runtime.exs`, loaded by `config/runtime.exs`, carries Kubernetes and
Gossip examples.
Clustered releases also need a shared Erlang cookie, a unique routable
`RELEASE_NODE` and `RELEASE_DISTRIBUTION=name`. Set them in deployment;
a single-node release runs local `sname` distribution (used by `bin/ixway rpc`); keep epmd and distribution ports unpublished.

## Agent tooling

The repo ships [Tidewave](https://hexdocs.pm/tidewave) MCP, which lets a coding
agent talk to the running app rather than guess about it — evaluate code in the
live application, read its logs, query the dev database, and read docs pinned to
the exact locked versions.

Two things to know, or it will look broken:

- It only answers **while the app is running**. Start `mix phx.server` first.
- `.mcp.json` is project-scoped and therefore **pending approval** until you
  approve it in an interactive `claude` session. Check with `/mcp`.
- The tracked `.claude/settings.json` does not approve project servers. To
  approve them automatically, put `"enableAllProjectMcpServers": true` in your
  untracked `.claude/settings.local.json` (gitignored) or in your user settings.
- A headless run (`claude -p`, the Agent SDK) loads project servers without
  asking. An unattended session or review should pass
  `--strict-mcp-config --mcp-config <file>` naming only the servers it needs.

Tidewave binds to localhost only and ships no authentication.

`AGENTS.md` is the guidance file for coding agents. The block between the
`usage-rules` markers at the bottom is generated from the installed
dependencies — run `mix usage_rules.sync --yes` after changing deps and commit
the result; CI fails when it drifts.

## License

The gateway is licensed under the GNU Affero General Public License, version 3
only ([AGPL-3.0-only](https://github.com/Ixway-Labs/ixway/blob/main/LICENSE)).
You can self-host it, customize it, and run it commercially. If you modify the
gateway, offer users who interact with your version over a network access to its
corresponding source, as described in section 13.

The client SDKs, Ixway Connect, and conformance files under `sdk/` use
[Apache-2.0](https://github.com/Ixway-Labs/ixway/blob/main/sdk/LICENSE).
Third-party components retain their own terms and notices. See
[NOTICE](https://github.com/Ixway-Labs/ixway/blob/main/NOTICE).

<a id="provider-terms"></a>

**Provider terms.** Ixway connects to AI providers with accounts and
credentials you supply. Each provider's terms, usage policies and plan
conditions govern that use, including rules on sharing accounts or credentials
and on using subscriptions through a gateway. Whoever operates an Ixway
installation is responsible for complying with them. Support for a provider,
subscription or configuration, including subscription pools and credential
passthrough, does not mean the provider permits it.

Ask questions in [GitHub Discussions](https://github.com/Ixway-Labs/ixway/discussions).
Report a suspected vulnerability privately, as the
[security policy](https://github.com/Ixway-Labs/ixway/blob/main/SECURITY.md)
describes, not in a public issue.

Bug reports, documentation fixes, and code contributions are welcome.
[Contributing to Ixway](https://github.com/Ixway-Labs/ixway/blob/main/CONTRIBUTING.md)
explains the limited permission for Ixway Cloud and how to sign off a commit.

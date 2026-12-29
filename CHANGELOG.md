# Changelog

## Unreleased

## 2026.12.2

[All changes on GitHub](https://github.com/Ixway-Labs/ixway/compare/a4db67cc7fe6dccc082046f3d3f788662c63c44b...v2026.12.2)

- **Behaviour change: Ixway looks for efficiency findings on the organization's
  behalf, and permissions decide who sees them:** a recurring scan used to run
  with the access of the person who enabled it, so it stopped when they left,
  and a minimum group size above 1 stopped detection and hid people's own
  findings from them. See
  [Efficiency detection](docs/configure/data-and-privacy.md#efficiency-detection)
  and [the decision](docs/adr/architecture-decisions.md#adr-0305).
  - **Efficiency detection** (`efficiency.detection`,
    `IXWAY_EFFICIENCY_DETECTION`) is **Every project** on a new installation.
    **An upgraded installation starts on Projects turned on**: projects with
    recurring scans keep them and nothing else is analyzed until an owner
    widens it. Scans that had already stopped do not restart. **Off** hides
    findings at once and deletes them with their reviews and scan history. The
    settings page warns when that deletion has not finished after an hour.
  - Keys and projects in privacy mode are no longer analyzed. Findings stored
    for them are hidden at once and deleted by the daily cleanup.
  - Everybody sees findings on their own personal keys, whatever **Show
    individual people** and **Minimum visible group size** say. Findings on
    shared service keys show to organization-wide readers.
  - Owners, operators, leaders, finance and security admins who read the whole
    organization see **Shared across people**: finding types common on one
    harness, for at least five people, rounded and without names.
  - Copying the improvement prompt for your own finding no longer needs
    **Export aggregate**, on the page or through the harness tools.
  - **Scan project** is now **Ask Ixway to scan now** and needs permission to
    configure the project and a recent sign-in. Members can no longer start a
    scan of their own requests; the hourly scan covers them.
- **New findings in your own work show in the notification bell** for seven
  days or until reviewed. The open-findings count on Personal › Overview now
  covers the period you chose, as the page it links to does; it always counted
  30 days while the page opened on 7.
- **Your account export includes efficiency findings** on your personal keys
  and the recommendations held for you.
- **Efficiency scans cost much less:** the nightly pass no longer rereads the
  whole retained window, a project without new requests is not scanned, and two
  slow detection queries read far fewer rows.
- **The guides install the published image:** the quickstarts and the
  self-hosting guides check out the newest release and run its image from
  `ghcr.io/ixway-labs/ixway` instead of building from source. A new
  `deploy/.env` runs the published image too. To keep building from source, set
  `COMPOSE_FILE=compose.yaml:compose.build.yaml` in it. An existing `.env` is not
  affected.
- **Live counts each request once:** the count beside **Pause** on **Requests ›
  Live** could be higher than the number of requests, because a request that
  finished just before its details were stored was counted again. The same
  happened to requests that fell back to another provider, and to those that
  started just before the page opened.
- **API Documentation links its guides on docs.ixway.ai:** six links under
  **Guides** opened the Markdown files on GitHub.
- **HTTP client update for CVE-2026-155482:** Mint, the library Ixway uses to
  call providers, is updated to 1.12.2. A server Ixway called could send a very
  long `Content-Length` header and make Ixway spend CPU on every part of the
  response. The advisory rates it medium.

## 2026.12.1

[All changes on GitHub](https://github.com/Ixway-Labs/ixway/compare/3873b2060a03c2f032aace2f2dc168ede765ad96...v2026.12.1)

- **Behaviour change: a project cannot continue another project's stored
  OpenAI response:** when projects share a provider credential, Ixway refuses a
  request that names a response or item another project created. That covers
  `previous_response_id`, `prompt_cache_options.comparison_response_id`, and the
  `id` and `approval_request_id` of input items, in native batches too. Ids from
  the same project, and ids Ixway does not know, work as before. To carry a
  conversation into another project, send its history without item ids. Requests
  from before the upgrade count as stored, even if they said `store: false`.
  This is a safeguard with limits: see
  [Projects that share a credential](docs/api.md#stored-state-between-projects).
- **Behaviour change: item references without a `type` are stored state:**
  OpenAI lets an `item_reference` input item omit its `type` or send it as
  null, so `{"id": "msg_…"}` alone is a reference. Ixway recognised only the
  typed spelling: the untyped one could be translated for a Chat Completions,
  Anthropic or Gemini backend, or sent to a managed Codex pool, and answered
  with the earlier context silently gone. It now follows the typed spelling's
  rules: it goes only to a native Responses backend, a route with none gets the
  404 (or the pool's 400) that asks for the full history, and one naming an id
  Ixway minted on a translated route is refused with a 400. The reference is
  also recorded with the request, so a later turn joins the session of the
  request it names when content cannot link them. An item with a `role`, or
  with any other `type`, is not a reference whatever `id` it carries, and is
  handled as before. An item with an `id` and neither, such as a message sent
  without its `role`, used to be dropped on a translated route and is now
  refused there too; the refusals say how such an item is read.
  See [Stored Responses state](docs/api.md#stored-responses-state).
- **Item references without a `type` hold their place in the conversation:**
  a later turn that resends an earlier reply as `{"id": "msg_…"}` skipped the
  reference, so without tools, an output cap or a schema it was classed as a
  housekeeping probe and left out of its thread. Such turns now count as main
  turns in their thread, as typed ones do, and a reference is the same block
  whether its `type` is sent, omitted or null.
  - Such a turn can take a turn label and take its session out of the
    housekeeping-only filter. It also counts in the rolling latency figures,
    speed rollups and settlement performance metrics, which leave probes out.
    A routing profile that uses the stage strategy counts each reference
    towards a conversation's depth.
  - When content cannot link such a turn to an earlier request, for example
    after a model switch, its whole prompt is attributed (basis `full`), where
    a probe's repeated blocks were attributed nothing (`repeat`).
  - **A conversation in progress at the upgrade** keeps its session, but its
    earlier turns were stored without their references. Its first turn after
    the upgrade is therefore measured against the opening request, so the
    input tokens attributed to it cover everything since, once; the turn after
    that is measured normally. If its requests carry tools or an output cap
    above 1,024, or come from a subagent, its earlier user turns after the
    first are also stored a second time and can be counted and labelled twice.
    Billed cost comes from provider usage and does not change.
  - Requests already recorded keep their class. Where bodies were kept, `mix
    ixway.reingest --rewalk --reset-accretion` with a scope can rebuild such a
    conversation, but use it with care: it changes `request_class`, while
    billing evidence keeps the class recorded at settlement, so a reclassified
    request under a billing agreement can stop matching its evidence.
- **Item references no longer hide a compaction:** the compaction phrase is
  looked for in the system text and the first and last message, and a typed
  `item_reference` in either place took that position, so the request was
  classed as something else. References are now passed over when those messages
  are picked, and such requests are `compaction`, outside the thread. Requests
  with untyped references were already classed that way.
- **Responses messages with a null `type` are read as messages:** an input
  message sent as `{"type": null, "role": "user", …}` was skipped, where the
  same message without a `type` was read. A translated backend never saw it,
  `developer` and `system` instructions included, and recording, request
  classes and routing left it out. Both spellings now mean the same everywhere.
  What a native Responses backend receives is unchanged, and an item with an
  `id`, a null `type` and no `role` is still an item reference.
  - For clients that send a null `type`, a request with no tools, output cap or
    schema that carries an earlier assistant message now counts as a main turn
    in its thread, where it was a housekeeping probe. The compaction phrase is
    now found in such messages, and one of them can be the first or last
    message, so a few requests become `compaction` or stop being it.
  - The stage strategy counts these messages towards a conversation's depth and
    looks for its compaction marker in them, which selects the capable tier. The
    classifier, System One and Task intent strategies read them.
  - A conversation in progress at the upgrade was stored without them, so its
    first turn afterwards is not a plain continuation of the one before and is
    attributed more input tokens, once. Billed cost comes from provider usage
    and does not change. Requests already recorded keep their class.
- **Tool calls in Codex programs read braced surrogate pairs:** a character
  written as two braced escapes (`"\u{D83D}\u{DE80}"`), or as one fixed-width
  and one braced, was recorded as replacement characters, so the call did not
  match the same call made directly. It is now one character, as JavaScript
  reads it. Requests already recorded keep the input they were stored with.
- **Seeding unchanged Epoch AI scores again adds no rows:** scores that Epoch
  publishes without a version or a date were stored under the day of the seed,
  so seeding or refreshing on a later day stored them all again, and both copies
  counted. A score is now stored again only when it changed or has a newer date,
  and it then replaces the earlier one. When one archive holds several dated
  runs of a model on a benchmark, only the newest counts from the first seed on.
  An installation that seeded before this change keeps the rows it stored under
  a day, and they go on counting until they are removed.
- **Behaviour change: exports of captured sessions as test fixtures mask by
  default and refuse unsafe directories:** the command contributors use to turn
  captured traffic into redacted fixtures now keeps text or a number only where
  Anthropic Messages, Chat Completions or Responses defines it. Ids keep only
  their known prefix, signatures are replaced, and object keys that look like
  credentials or random identifiers are masked. Exports made earlier can
  contain content that is masked now, so review them before sharing. The
  command writes nothing when a target directory already holds an export or
  can't be read, when two sessions would share one, when one `--name` is given
  for several sessions, or when a session has no captures. The default
  directory name is the masked session id. An unredacted export needs `--name`
  unless the session id is a plain file name. Lines of multiline stream events
  are kept, and large bodies take seconds rather than minutes.
- **Container image: glibc fix for CVE-2026-146837:** the image's Wolfi
  packages are refreshed. glibc moves to 2.44-r39, which fixes that High
  advisory and CVE-2026-145112. OpenSSL stays at 4.0.4, the latest tagged
  release of its 4.0 series; nothing in the image uses this package for what
  three advisories concern, which OpenSSL rates Low and fixes in the coming
  4.0.5.
- **Container image: Erlang/OTP 29.2.1:** the image and `.tool-versions` move
  from 29.2 to the current patch release.
- **Exported Chat Completions, Responses and Gemini streams mask each text
  whole:** the fixture export masked these streams delta by delta, so a delta that
  repeated, such as a common word, repeated its filler, and a tool call's
  streamed arguments no longer joined into JSON. The pieces of one text are now
  masked together, as in Anthropic streams, with choices, output items and tool
  calls kept apart. The events that repeat a text at the end match its deltas.
  Fields that hold log probabilities or token ids (`…logprob…`, `…token_ids`)
  are emptied in exported streams, because they spell the text out piece by
  piece. Replies that weren't streamed leave them out too. A tool call's
  `arguments` string is now masked as the JSON it holds, in
  requests and unstreamed replies too, so it still parses and its field names
  stay, as in Anthropic's tool input. Arguments keyed by people or records
  therefore show those keys, so review an export before you publish it. In a
  damaged stream, or one cut short in the middle of a call, arguments are masked
  as text, Anthropic's included, and the export prints one line that names those
  files. Gemini streams are masked the same way: the text of a candidate is one
  text, with thoughts and answers kept apart. A tool result sent without its
  `type` no longer shows the field names in the arguments of a call inside it.
  Review streams exported earlier before sharing them.
- **Behaviour change: rerun local trials after upgrading:** a finite local
  trial, the deployment inspection it starts from and any grant staged from
  it are bound to the gateway treatment. That is a fingerprint of the gateway
  revision, the `req_llm` and `jason` versions, the shaping and prompt-cache
  settings, and the compiled code of the shaping, prompt-cache, qualification
  and egress modules; this release adds the split ReqLLM projection and
  response modules to it. After an upgrade, inspections and trials recorded
  on the earlier version no longer match, so they cannot support a new grant,
  and a staged grant is refused with `gateway_treatment_changed`. Inspect
  each protected deployment again and rerun its development and confirmation
  splits before staging a grant. Changing a shaping or prompt-cache setting
  has the same effect. Ordinary local routing, and deployments without
  **Protected serial trials**, are unaffected. See
  [Local trials](docs/configure/providers-and-models.md#local-trials).
- **Pages name the instance capture switch when it is why bodies are
  missing:** an installation upgraded from a release where capture was off
  keeps **Store request and response bodies** off, while its keys still show
  capture ticked, so a request's empty **Response** and **Raw capture** tabs
  blamed the key. With the switch off, those tabs, the key forms on **API
  keys** and the create and edit dialogs under **Access › Credentials** now
  say that no request stores a body whatever the key says, with a link to the
  setting. A stored response the page cannot replay now says so and points at
  **Raw capture**, rather than reporting that nothing was captured.
- **Behaviour change: stored Responses state goes only to native Responses
  backends:** a Responses request that continues context the provider stored
  (`previous_response_id`, `conversation`, or `item_reference` input items, the
  Vercel AI SDK's default with `store: true`) used to be translated like any
  other when its route, or a failover, reached a Chat Completions, Anthropic or
  Gemini backend. That backend got only the new turn and the client got a 200
  with the earlier context silently gone. Such a request now passes over
  translated candidates and managed Codex pools. With no native Responses
  backend left it gets a 404 telling it to send the full history in `input`
  (a Codex-pool-only route keeps its 400). If a native backend fails first, the
  client gets that backend's error, not a translated reply. Ixway's own
  translated ids (`resp_ixway_…`) are refused when chained, and translated
  Responses replies now report `store: false`. Clients that relied on
  translation should send full history with `store: false`. See
  [Stored Responses state](docs/api.md#stored-responses-state).
- **Stored-state continuations with a smaller prompt are priced:** a
  `/v1/responses` continuation whose prompt is smaller than the request it
  names (reasoning dropped at a new user turn on models before the gpt-5.6
  family, server-side compaction, truncation) is now measured against the
  nearest earlier request up the same `previous_response_id` chain whose
  prompt it covers, instead of being charged its whole prompt again. The
  walk reads at most 50 requests and stops at a model or agent change. It
  is skipped when the continuation read less than half of that earlier
  prompt from the provider's cache (for prompts of at least 1,024 tokens),
  which marks a truncated or compacted turn rather than dropped reasoning.
  A continuation that is still charged its whole prompt (a model change, no
  ancestor fits, a skipped walk, or a subagent forked from a stored
  response) now spreads that charge over the stored conversation's
  messages and replies, not only its new input, so Composition no longer
  shows the history's cost on the new message. Billed and attributed totals
  are unchanged. The derivation version is now 12, which also covers the
  subagent session change below, so `mix ixway.reingest --stale` re-derives
  requests derived earlier (it selects every earlier row, not only Responses
  ones); add `--reset-accretion` with `--session <id>` to rebuild a
  conversation's thread. `--stale` only re-derives: `item_reference`
  threading and attribution for requests settled before that was recorded
  need `--rewalk`.
- **Responses continuations of stored state are linked:** a `/v1/responses`
  request that sends only its new input and a `previous_response_id`
  (`store: true`, server-side state) is now the child of the earlier request
  on the same key whose provider response id it names. Before, it was a
  root: its whole prompt was charged again, it opened a session of its own
  and its thread broke. It is now charged the growth of its prompt over the
  parent's, joins the parent's session and continues its thread, with the
  parent's reply between the turns. A tool-less continuation also classes as
  a conversation turn (`main`), as a replayed chat's later turn does, so its
  session is no longer housekeeping-only. A response id from another key,
  one Ixway never relayed, a model change or a prompt smaller than its
  parent's is not linked, and the break detail says which. A smaller prompt
  is common, not an edge case: reasoning models before the gpt-5.6 family
  drop the previous turn's reasoning at a new user turn, and server-side
  compaction shrinks the prompt. Except for a request from another agent,
  such a continuation still joins the session and thread of the request it
  names, and is charged its whole prompt. New requests only: rows settled
  before this have no recorded `previous_response_id`. Over retained
  captures, `mix ixway.reingest --rewalk --reset-accretion` fills it and
  rebuilds the threads, provided the parents have a `served_response_id`
  (rows settled before that column need the served backfill first).
- **Responses conversations that reference stored items are followed:**
  a client that stores its responses can resend its history with each
  earlier reply, reasoning item or provider-executed tool call replaced by
  an `item_reference` to its id (the Vercel AI SDK does this by default).
  Ixway skipped those items, so each later turn looked like a first message:
  a tool-less turn classed as a probe and left the thread, the thread had no
  replies, and the reply's tokens were attributed to the new user message.
  A reference now counts as the earlier turn it stands for: it holds the
  reply's place in the thread, the request classes as a conversation turn,
  and the delta lands on the referenced reply. Across a model, toolset or
  system prompt change, which content cannot link, the request now joins
  the session and continues the thread of the request that produced the
  item it referenced last (`response_bridged`), and is charged its whole
  prompt, as a replayed conversation is. Settlement records the output item
  ids of each Responses response (`served_item_ids`) and the last reference
  of each request (`item_reference_id`). New requests only: a conversation
  in progress at the upgrade breaks once, at its first request after it:
  that request is charged its whole prompt and, without a session header,
  opens a new session.
- **A subagent forked from a stored response stays in the conversation:**
  a request that names another agent's response in `previous_response_id`
  now joins that response's session (`response_bridged`), as a subagent
  does on the content path. Its thread stays its own.
- **The housekeeping-only Sessions filter keeps bridged conversations:** a
  session whose capped, tool-less turns were joined only across a model
  change (by the provider's response or item id, or by a replayed reply)
  was hidden as housekeeping alone. A request joined to its session by such
  a bridge now counts as a conversation turn, on both paths.
- **An identity-provider outage no longer stops the node:** with
  `IXWAY_OIDC_ISSUER` set, a failed discovery load at startup or on a later
  refresh stopped the whole application, gateway included, so a node that
  restarted during an IdP outage stayed down. Discovery now retries in the
  background and resumes when the issuer answers. Meanwhile provider sign-in
  fails closed, company sign-in enforcement stays in force, and the local
  recovery owner can still sign in. See
  [Organization sign-in](docs/organization-sign-in.md).
- **A reverse-proxy example that keeps credentials out of logs:** the
  [small-team guide](docs/team-self-hosting.md#3-put-https-in-front-of-the-loopback-listener)
  now has complete Nginx and Caddy configurations. They answer `/internal/` and
  `/metrics` at the proxy and pass both organization sign-in callbacks through
  an edge sign-in. Their logs hold no query string, referrer or one-time token,
  but keep status, latency and request IDs. A check from a real client uses
  synthetic markers to prove it. Ixway's own request log no longer records the
  path of an MCP credential-entry page, and the LiveView connect line filters
  the page path it carries.
- **Privacy mode reaches no router on the request path:** a request on a key
  or project in privacy mode is no longer sent to a Classifier profile's
  blocking judge or to an External profile's inline router call, and neither
  strategy reads a cached verdict for it. Both rank in declared order and
  record `privacy_mode`. Background judges and Task intent already skipped
  private traffic.
- **Upgrade: clustered nodes must set `RELEASE_COOKIE`:** with
  `RELEASE_DISTRIBUTION=name` and no `RELEASE_COOKIE`, commands that use Erlang
  distribution (`start`, `rpc`, `remote`, `stop` and the like) now refuse and
  exit 1 instead of warning and using the cookie baked into the release, which
  anyone who can pull the image holds. Set the same secret `RELEASE_COOKIE` on
  every node before upgrading. A single container whose per-container cookie
  cannot be written to `RELEASE_TMP` refuses the same way. `eval` (migrations)
  and `version` still run. See [Clustering](docs/deployment.md#clustering).
- **Upgrade: `/metrics` is off in the container image:** the image now sets
  `IXWAY_METRICS_ENABLED=false`, as the Compose example env file already did.
  To serve it, set `IXWAY_METRICS_ENABLED=true` in the container environment (it
  overrides the saved `metrics.enabled` setting). Source and native installs keep
  the default of on.
- **Releases are on demand and numbered by month:** versions are now
  `YEAR.MONTH.NUMBER` (for example `2026.12.1`, the first release of December
  2026), replacing `YYYY.W.0-nightly.N` nightlies and the weekly Beta and
  Stable channels. A release publishes its version tag and moves a single
  `latest`; candidates are `YEAR.MONTH.NUMBER-rc.N`. The SDKs ship as an OCI
  bundle beside the image. See [Releasing](docs/releasing.md).
- **The public image package holds releases only:** candidate builds and
  their staging tags go to a private candidates package, and Promote copies a
  qualified candidate's exact bytes into `ghcr.io/ixway-labs/ixway` before
  tagging it. Each release also gets a GitHub Release with its index, platform
  and SDK digests, a verification command pinned to its source commit, and the
  previous release to roll back to. `scripts/verify_release.py` checks a
  published release without a registry login. See
  [Releasing](docs/releasing.md#verify-a-release).
- **Request classes read OpenAI's spellings and plain chats:** a Responses
  `text.format` or Chat Completions `response_format` of type `json_schema`
  on a request without tools now classifies as structured output
  (`utility`/`structured`, previously `probe`); with tools it stays a
  conversation turn, as an agent step that must end in a schema. Chat's `max_completion_tokens` counts as the output cap like
  `max_tokens`, and a tool-less, uncapped chat whose history already holds
  an assistant reply is a conversation turn (`main`) rather than a probe.
  Those chats now thread, accrete and stay visible in **Sessions** from
  their second turn. The change applies to newly settled requests; rows
  already stored keep their old class.
- **Gemini response schemas count as structured output:** a Gemini request
  without tools whose `generationConfig` sets `responseSchema` or
  `responseJsonSchema` now classifies as `utility`/`structured`, as the other
  dialects' `json_schema` formats do. Before, it was a probe, a one-shot or a
  turn, depending on its cap and history. With tools it stays a conversation
  turn. A bare `responseMimeType: application/json` is JSON mode, not a
  schema. Stored rows keep their class unless `mix ixway.reingest`
  reclassifies them.
- **Sessions lists hide housekeeping-only sessions:** some harnesses send a
  thread title or a check of a model's reasoning controls under a session id
  of their own, or none (Codex's title thread, oh-my-pi's thinking probes),
  so each opened a session of one request beside the real conversation.
  Organization and Personal **Sessions** now hide sessions whose every
  request is housekeeping (class `utility`), none extending another, behind
  a new default chip, **Housekeeping only: false**. ✕ shows them again;
  `housekeeping_only=true` lists only those. Overview's **Sessions** tile
  counts the same sessions as the list, so it drops by the same amount.
  Session derivation is unchanged.
- **Savings computes its net the way a statement does:** the Savings page now
  subtracts ixway's own use before the zero floor, as Financial reviews
  statements always have, and both pages name the figures **Saved**, **Saved,
  net of gateway use** and **Saved, after the zero floor**. The net figure is
  no longer floored, so a period that lost money now shows a negative net (a
  $5 loss with $2 of own use reads −$7.00, after the floor $0.00) where it
  used to read $0.00, and when any of ixway's own requests is unpriced the
  floored figure is now unknown too. The statement CSV replaces
  `saved_vs_baseline_floored_usd` and `saved_vs_baseline_net_of_ixway_usd`
  with `saved_net_of_gateway_use_usd` and `saved_after_zero_floor_usd`. The
  Savings **Spend** tile is now **Spend, statement rows**, and Financial
  reviews' statement preview shows its amounts in dollars.
- **Input means every input token on Overview, Spend and People:** their
  token figures and the Overview token tile's cache-read share now use total
  input (uncached input plus cache reads plus cache writes), so cache-heavy
  traffic no longer shows a share above 100%. The hour rollups record it in
  new columns; after upgrading, run **Rebuild rollups** once, until which
  windows that include earlier hours show `—` for Input. Spend CSVs add
  `total_input_tokens` beside an unchanged `input_tokens`, and Data Explorer's
  `spend` entity adds `total_input_tokens`, `uncached_input_tokens` and
  `cache_write_tokens`.
- **Source link on every page:** every page, sign-in and error pages
  included, links to the source this installation runs: the commit its image
  was built from (`IXWAY_SOURCE_REVISION`), or the repository when the build
  recorded none. If you run a modified copy, set `IXWAY_SOURCE_URL` to where
  its users can get your source. The version link in Settings opens that
  version's section of the changelog on `main`.
- **Organization sign-in guide on the site:** OIDC setup, enrollment of
  existing accounts, SAML through a broker and company-only sign-in now have
  their own published guide.
- **Spend shows its change and its history:** the Spend tile now reads its
  change against the previous period (for example **+12.4% vs previous**;
  against the previous calendar month when the window is exactly one month),
  and a new **Spend over time** panel charts the filtered spend per bin, with
  a Chart | Table switch. A bin with unpriced requests shows its priced part
  and a `+N`, a bin with nothing priced reads **UNPRICED**, and a panel with
  nothing priced says so.
- **People compares Saved too, and only when it is fair:** the **Saved vs
  baseline** tile on People now shows its change against the previous period,
  and the **Spend** and **Saved** changes now show only when neither period has
  an unpriced request, where **Spend** used to compare a partial total with a
  partial one. The Saved tile no longer carries the unpriced count; that
  stays on **Spend**.
- **Personal Overview shows your tokens:** a **Tokens** tile (Input to Output,
  with the cache-read share) counts your own keys. When fewer than half your
  requests are priced, **Tokens** leads and **Spend** reads as a subtotal with
  how many requests are priced.
- **Window pickers on Workload and Findings:** Workload offers **24h** and
  **7d**, because batch submissions are kept seven days, and its delivery
  outcomes count the chosen window. Findings, and Personal Findings, offer
  **24h**, **7d** and **30d**, the thirty retained days, and their scope line
  states the window. A link naming a longer window opens the default. The
  application runs page offers **1h**, **24h**, **7d** and **30d**.
- **Clearer billed tiers and work products:** a session's **Billed** tab leads
  with **Input** and **Output** tiles, and names its tiers **Uncached input**,
  **Cache read**, **Cache write**, **Output, reasoning** and **Output, text**.
  The Turns column is **Work products**, the labeler's record, where
  **Outputs** are what detectors found in tool results. Prompt cache and Waste
  show a class's unpriced requests as a `+N` beside the money figure instead
  of an "N unpriced" badge.
- **Request volume and Dashboards read as tables too:** Overview's **Request
  volume** has a Chart | Table switch, and the Dashboards index is a sortable
  table of name, visibility, owner, widgets and last update.
- **Base image source offer:** the container image carries the license texts
  of its GPL and LGPL base packages and a written offer of their source, under
  `/usr/share/doc/ixway/base-image`.
- **Third-party notices in the image:** the container image now includes the
  license and notice files of every dependency it ships, with an index, under
  `/usr/share/doc/ixway/third-party`.
- **Providers named in text:** the provider picker no longer draws provider
  logos, which are their owners' trademarks. Each tile keeps its name.
- **Uploaded files are private to Ixway's system account:** Plug is updated to
  1.21.0 for CVE-2026-155471. A file being uploaded was readable by other
  accounts on the same machine when Ixway ran with a shared temporary directory
  and a common umask. In Ixway that covers the `auth.json` file chosen to import a
  Codex account, until it was read and deleted moments later.
  Organization imports and invoices are read in memory and never written to
  disk. A container that runs only Ixway was not exposed. JSON API bodies keep
  their 8 MB limit.

## Pre-public history

The sections below record builds made before ixway's first public release.

## 2026.50.0-nightly.4

- **Simpler Intelligence settings:** Overview is now **Features**, and the
  separate Extraction tab, which repeated the table's own Extraction rows, is
  gone; its address opens Features, and the Extraction row's Settings opens
  labeling. A row that needs setup says what is missing in the table.
- **Choose the local embedding model from a list:** Local Intelligence offers
  the models known to fit its serving (`all-MiniLM-L6-v2`,
  `all-MiniLM-L12-v2`, `paraphrase-multilingual-MiniLM-L12-v2`), and choosing
  one stages the commit Ixway pins it to as the pinned revision, for review
  before Save. Other… still takes any repository and hash. The page's status
  line names the missing field and links to it.

## 2026.49.0-nightly.3

- **The bill of materials names Ixway itself:** every bill with requests lists
  the gateway as a component with its version, licence, repository and the
  commit its image was built from (images now carry it as
  `IXWAY_SOURCE_REVISION`), and the controls it applied: authentication,
  model eligibility, budgets and rate limits (approximate, never a hard
  ceiling), privacy mode, capture and retention, redaction, the ledger's hash
  chain, export auditing and its own use of traffic, with per-key counts that
  follow the filter. Each client uses it and it dispatches to each backend.
- **Declarations for the bill of materials:** Configure › Data & Privacy has a
  Bill of materials section where owners and security admins state the
  organization that answers for the bill, the system it describes, the default
  sharing marking, and per backend the hosting region, retention, training
  use, data classification, a self-hosted supplier and its terms, each with
  evidence. The bill marks them Declared, shows their date (and when it is over
  a year old), and lists a declaration the configuration contradicts as
  disagreeing, keeping both values. The CycloneDX export names the organization
  as manufacturer and supplier, cites each declared field and carries licences
  and data flows; the page shows an About this bill section.
- **Every bill export carries a sharing marking:** the Export chooser has a
  Sharing marking (TLP CLEAR to RED), starting at the declared default or
  AMBER; the file carries it, the `x-ixway-tlp` header carries it on every
  format and the audit records it. A refused export now says so on the page
  instead of doing nothing.
- **Harnesses carry their package identity:** recognised harnesses list their
  package URLs and CPE for matching against advisories, versioned only where
  the user agent's numbering matches the channel, and their producer.
- **Tool and skill definitions are named by hash:** each tool lists the hash
  of every definition seen with how many requests carried it, and its row says
  when there were several; each skill lists the hash of its body with the home
  directory taken out. Every reader sees them and every export carries them.
- **A request that named no model** reads as a dash, not a blank, in a model's
  facts.

- **Filter bars keep their shape at every width:** a page's visible filter
  controls and Clear now wrap as one block, beside the time window only when
  all of them fit there and otherwise together on the next line, instead of
  splitting into a ragged second row with one control left alone. The bill of
  materials shows person, unit, project and harness in its bar, with key,
  model and backend under Advanced filters; picks its component kind from the
  shared picker in the component panel's header, which keeps its place when a
  filter is cleared or a chip removed; and replaces its four export links with
  one **Export** control beside the heading, whose chooser picks the file
  (CycloneDX 1.7 JSON by default, or one of the three CSV tables) and whether
  to include private host names before it downloads.
- **The bill of materials page says what the bill now knows:** each row's
  kind has an (i) listing its facts in words with the basis of each, including
  a model's and backend's upstream TTFT and duration (p50 · p95), availability
  and outcomes; an MCP server declared to a provider says so under its kind;
  the new unknown reasons read in words, and the unknowns panel tells a host
  an export withheld (known, left out) from a field the bill does not know.
  Exported files now also withhold a loopback or private host named in a URL
  inside free text an operator or client supplied, such as a model profile's
  `source_ref`, a model card's `evidence_ref`, a revision, a requested model
  or an application's name or release, and count it as withheld.
- **Bill of materials states less it cannot know and more it can:** an MCP
  server declared to a provider now carries its declared origin (as a
  CycloneDX endpoint), transport, auth mode (as `authenticated`) and whether
  a provider call was seen ("declared, no provider call seen"), instead of
  claiming its address is unobservable. `x-trust-boundary` follows the
  address scope for MCP servers as it does for destinations, and is left
  out when the scope is unknown. A local engine echoing the dispatched tag no
  longer replaces the operator's declared revision as the version; a local
  model's producer is the Hugging Face owner its `source_ref` names; and a
  self-hosted backend names no supplier (the engine is a fact, not a
  supplier). Unknowns are listed instead of empty lists, and each kind now
  states its missing supplier, version, identifier or licence with a reason;
  the document states its author and signature as unknown, and an exported
  file marks what it withheld (`withheld_from_export`, and
  `ixway:internal_hosts` in the metadata). Withheld ids are keyed by an
  installation secret, so the same private host keeps its id from one export
  to the next without being guessable from the file. Models and services
  gain upstream time-to-first-byte and duration percentiles, request
  outcomes and availability; models gain the catalogue's deprecation and
  retirement dates and a task where the catalogue supports one. The bill
  links tools to the destinations they reached, subagent types to their
  models and tools, skills to their tools, clients to system prompts and
  prompts to models, and applications to the tools they declared; each tool
  says who ran it, and a tool only a provider ran names that provider as
  supplier. The components CSV gains a `facts` column. Client identity
  evidence no longer carries an invented confidence number.
- **The ledger records what the provider reported serving:** each settled
  request keeps the model the provider's own response named, the response id
  it minted, OpenAI's `system_fingerprint` and the reported service tier, beside
  the requested and dispatched models, with a source saying where the answer
  came from. Translated responses, semantic-cache hits, gateway errors and
  refusals record why they have no answer instead of guessing one. The fields
  are in the ledger hash from chain version 5; an older build reports those
  rows as unverifiable, not tampered. Billing statements accept version 5 rows.
  Query and Ask expose them (`served_model`, `served_source`,
  `served_service_tier` to aggregate readers). A maintenance backfill fills
  earlier passthrough rows from kept raw captures without touching any
  hashed field. The provider's request id now falls back to `x-request-id`,
  and an echo of the client's own id is dropped. When an OpenAI Responses
  answer names the conversation it joined, that `conversation.id` is
  recorded as `provider_conversation_id`, from the provider's bytes only and
  outside the ledger hash, and the backfill fills it from kept captures.
  Sessions record a client version from the release number in the user
  agents of Codex, Roo Code, Kilo Code, Gemini CLI, Qwen Code, Zed, oh-my-pi
  and Claude Code; the rest of the user agent is not stored. Claude Code's
  `claude-cli/` agent never labels a session, because Qwen Code sends it too.
  The bill of materials shows on each model row how many of its requests
  carry a provider answer ("4 of 5 requests provider-reported"), with the
  provider-reported ids, their request counts and the requests by source
  behind its (i); its exports carry the same counts. It uses a single
  reported id as the model's version and says per model why an answer is
  missing.
  Requires a migration.
- **AI bill of materials:** Organization › Observe › Agents has a sixth tab,
  **Bill of materials**: the models Ixway dispatched to and their backends, the
  harnesses and applications that sent the traffic, and the subagents, tools,
  MCP servers, skills, system prompts and network destinations it carried, each
  with its basis (observed, configured, catalogue or inferred) and usage, plus
  the fields the bill cannot assert and why. Tools that were only offered have
  their own view. The bill filters by backend, project and harness as well as
  the other Agents tabs' dimensions; harness follows session derivation, so
  the newest traffic joins it late. Readers who may export aggregates download
  the filtered bill as CycloneDX 1.7 JSON or as components, unknowns and
  relationships CSV.
  System-prompt fingerprints are listed only with organization content access,
  and exported only with `export_content` as well. No person appears. Exported
  files withhold loopback and private hosts (self-hosted backend endpoints,
  MCP server origins, network destinations) behind placeholders that keep the
  scope, unless the export asks for `internal_hosts=include`; the page shows
  them. See the metrics guide's Bill of materials section.
- **MCP servers declared to a provider:** the remote MCP servers a request
  declares (Anthropic `mcp_servers`, a Responses `mcp` tool) are now
  recorded per request, with capture on or off and for private traffic too.
  Each keeps its provider, name, URL origin (scheme, host, port), OpenAI
  connector id, transport and whether credentials were sent. Tokens, header
  names and values, tunnel ids, descriptions, paths and queries are never
  kept. The MCP servers pages list declared servers, including ones never
  called, with their origin and loopback/private/public scope, and say
  "declared" rather than "connected". A server Anthropic or OpenAI reaches no
  longer merges with a client-side server of the same name. Before, an
  Anthropic-connector `github` and a Claude Code `github` shared one row
  labelled provider-hosted. Links to client-side servers
  (`/agents/mcp-servers/github`) are unchanged, and each page links to its
  same-named counterpart. A new migration adds `request_mcp_servers`, pruned
  with billing history. History is not backfilled (ADR-0296).
- **Security — MCP credentials in captured bodies:** with body capture on,
  a remote MCP server's token sent in the request body (Anthropic
  `mcp_servers[].authorization_token`; a Responses `mcp` tool's
  `authorization` or `headers` value) was stored verbatim in `raw_captures`.
  Settlement now stores each as `[REDACTED:fp:<fingerprint>]`, as it does
  for header credentials, along with userinfo and credential-named query
  values in the server URL. Forwarded bytes and block identities are
  unchanged. Captures written before this release keep the token until
  retention (30 days by default) removes them: rotate MCP server tokens
  sent through Ixway with capture on. Fixture exports from older captures
  redact these fields too.
- **oh-my-pi sessions are recognized:** the gateway now reads the
  `omp/<version>` user agent oh-my-pi (18.1.6 and later) sends on inference
  requests, so a session opened without `x-ixway-harness: oh-my-pi`, or with a
  value the gateway rejects (such as `omp`), shows as oh-my-pi (inferred)
  instead of Unknown. Sessions already stored are unchanged.
- **Claude Code telemetry that sends:** a Claude Code (`anthropic`) harness
  bundle now prints an `env` block for `~/.claude/settings.json` that turns on
  Claude Code's traces (`CLAUDE_CODE_ENABLE_TELEMETRY`, the traces beta, and
  the telemetry credential on the traces exporter only) and joins each model
  call to its gateway row through `traceparent`. The shell snippet it printed
  before set no switch Claude Code reads, so nothing was ever sent. Codex and
  OpenAI-compatible output is unchanged. What Ixway could do with Claude Code's
  spans, events and metrics is open in `docs/design/claude-code-telemetry.md`.
- **OpenAI-compatible provider coverage:** Together AI, DeepInfra, the
  Hugging Face router, Baseten, SambaNova, Nebius, Novita and Ollama Cloud
  are now valid `provider` values (`togetherai`, `deepinfra`, `huggingface`,
  `baseten`, `sambanova`, `nebius`, `novita_ai`, `ollama_cloud`). They follow the bundled catalogue for model IDs and
  eligible flat prices. Native execution uses ReqLLM’s per-model contracts. Add provider › **More providers** presets 23
  hosted APIs (Groq, DeepSeek, xAI, Mistral, Fireworks, Cerebras, Moonshot,
  Z.ai, MiniMax, Alibaba, Cohere, Gemini, Bedrock and Azure API keys, and
  more). See the OpenAI-compatible providers guide.
- Hosted connections can follow new LLMDB snapshots between releases. The
  gateway removes retired generation models and automatically updates published
  standard rates. A complete authenticated provider list governs explicitly
  selected IDs on supported connections. Twelve of the 13 OpenAI IDs that lost
  token rates have retired. `gpt-5.3-codex-spark` remains listed without a
  published token rate, so catalogue-priced spend for it stays unknown.
- **`api_prefix`:** a raw OpenAI Chat or Responses backend may declare the
  path its API sits under (`/api/paas/v4`, `/v1beta/openai`, `/` for none);
  passthrough, translation and model discovery all use it. A `base_url`
  pasted with its `/v1` (or declared prefix) is trimmed when the backend is
  built, so `/v1` is no longer doubled; a backend with `upstream_path` keeps
  its URL exactly as written.
- **Fixes:** a Responses backend without `provider` is translated through
  the OpenAI Responses encoder (it used Codex's, which posted
  `/codex/responses`); only `chatgpt.com` keeps Codex. A topology credential
  without `models` now loads and serves every model of its backend (it
  defaulted to `"*"`, which the loader refused).
- **Live provider suite:** maintainers can check each configured provider
  preset against the real provider, gated on `LIVE_*` variables, with a
  per-provider summary; it is excluded from ordinary runs.
- **More coding clients in Ixway Connect:** `ixway connect` now configures
  Aider, Continue, Copilot CLI, Crush, Droid, Junie, oh-my-pi and Qwen Code
  for an Ixway inference key, with the same preview, journal and undo, and
  writes assisted receipts for Cline, Roo Code, Kilo Code, Zed, goose and
  GitHub Copilot in VS Code. Subscription sign-ins of these clients are not
  configured. The [coverage table](sdk/connect/README.md#client-coverage)
  lists each client's source, evidence level, and the clients that cannot
  reach a gateway or need a public one (Gemini CLI is not yet supported: Ixway
  has no Gemini ingress).
- **More `x-ixway-harness` values:** the gateway accepts `aider`, `cline`,
  `roo-code`, `kilo-code`, `continue`, `zed`, `goose`, `copilot-vscode`,
  `copilot-cli`, `crush`, `droid`, `qwen-code`, `junie` and `oh-my-pi`, and
  session, MCP and network pages label them. Other values are still ignored.
- Follow Nightly, Beta or Stable using the published channel tags. Settings now
  links the installed version to its changelog, and Notifications announces each
  installed version with a link to what changed.
- **Embeddings ingress:** `POST /v1/embeddings` (and bare `/embeddings`)
  reaches embedding models listed on an `openai_chat` backend, with the same
  key, budget, project model list, routing and failover checks as chat. It is
  passthrough-only. Request and response bytes are relayed unchanged, and a
  model that only a translating backend serves is refused with a 404. Usage
  is the provider's `prompt_tokens`, priced at the model's `input` rate. It
  is UNPRICED when no rate exists and unknown when the provider reports none.
  Bodies are captured and redacted like chat bodies. They are recorded as
  `utility` / `embedding` requests and never become turns or labels
  (ADR-0293).
- **Gemini API ingress:** Gemini CLI and the Google GenAI SDKs can point at
  Ixway. `/v1beta/models/{model}:generateContent`, `:streamGenerateContent`
  (SSE or JSON array) and `:countTokens` accept an Ixway key in
  `x-goog-api-key` or `?key=`. That key is never forwarded or captured.
  `GET /v1beta/models` lists the key's models. A provider-native Google
  backend gets the client's bytes unchanged. Other backends get the request
  translated, with the answer in Gemini's shape; images, thought signatures,
  built-in tools and structured output are not translated.
  `usageMetadata` settles thoughts as output and cached content as a cache
  read. Gemini turns thread like any other session. Connect configures
  Gemini CLI's API-key mode. Google login is not supported (ADR-0294).

## 0.6.0

- **Credential throttling:** failed admin-API credentials (including
  `IXWAY_ADMIN_TOKEN`) and unauthenticated management-API requests are budgeted
  per client source; an exhausted source receives `429` with `retry-after`.
  Successful calls spend nothing. Every surface accepts the `Bearer` scheme in
  any letter case.
- **Browser and API hardening:** the Content-Security-Policy adds
  `base-uri`, `form-action`, `object-src 'none'` and `frame-ancestors`. A
  failed query returns only its SQLSTATE condition, not the database message.
  Encrypted operator secrets are redacted from inspect output, the demo's
  read-only guard judges the path the router routes, and a session page
  ignores sort requests for columns it does not offer.
- **Control MCP and webhook hardening:** a raising MCP tool
  answers a generic internal error (the exception goes to the server log); a
  credential-entry page closes once the token that requested it is revoked or
  expired; retrieval looks up only well-formed markers. Signed webhooks add
  `X-Ixway-Signature-V2` (`t=<unix>,sha256=<hmac of "t.body">`) for replay
  checks, and an unresolvable `secret_env` logs a warning.
- **Container base:** the image moves to the current signed DHI
  OTP 29.1.3 base, which carries Debian's zlib fix, so the zlib overlay is
  retired. The glibc source rebuild moves to Debian `2.41-12+deb13u5`,
  fixing CVE-2026-5435 and CVE-2026-19499. Four unfixed OpenSSL findings
  have reviewed acceptances that expire on 2026-12-08.
- **Security decisions, with changes an operator will notice:**
  - **Routing policy header:** an ordinary key's `x-ixway-policy` can now only
    narrow routing (add the named policy's engine exclusions). It no longer
    leaves `default_policy` or a holdout, or opts a session out of
    compression. A key flagged **May switch routing policy** (Access ›
    Credentials, or `mix ixway.gen.key --policy-override`) keeps the old
    behaviour. Every existing key is ordinary after the migration, so a
    client that switched policy with the header needs its key flagged.
  - **Upstream forwarding:** a backend may declare `forwarding` to pin
    headers to the operator's value and deny headers (prefixes with `*`) or
    query parameters. Undeclared, self-hosted forwarding is unchanged. A
    managed install denies `openai-organization`, `openai-project`,
    `cf-aig-*` and the query string on operator-credential backends, and the
    field is the host's.
  - **Account changes:** changing a password, email or authenticator asks for
    the current password (accounts without one rely on their recent
    sign-in), and an email change notifies the previous address.
  - **Authenticators for authority roles:** the new setting
    `security.require_mfa_for_authority_roles` holds owners, operators and
    security admins to an enrolled, verified authenticator before any
    protected change. It is off for existing organizations and on for a
    deployment bootstrapped from now on (`mix ixway.accounts.bootstrap`, the
    release `bootstrap_owner`).
  - **Outputs:** a reader without content access no longer sees an output's
    locator, title or link on `/outputs`, in its pull-request views or in the
    work-product ledger's output column.
  - **Suspension:** a suspended person's personal keys, telemetry
    credentials and automation identities stop authenticating and return on
    reactivation; nothing is revoked. A service key now keeps working while
    its responsible person is suspended and is badged **Custodian suspended ·
    reassign** on Keys & connections; a closed custodian still stops it.
  - **Control MCP tool visibility:** a project-limited token no longer lists
    or calls the organization-wide reads (`setup_status`, `get_settings`,
    `list_providers`, `list_models`, `list_routing_profiles`,
    `list_subscription_pools`, `list_judges`, `list_experiments`,
    `list_prices`); use an all-projects token for them. One token may hold
    10 pending plans within the person's 20, and the refusal names the
    pending plans and when the oldest expires. The new `withdraw_plan` tool
    closes a proposed plan of the token's own.
- Filter and picker menus no longer cut option labels and definitions to the
  width of their field: a menu grows to its widest option (within the
  viewport) and definitions wrap under their labels.
- **Control MCP:** a harness can plan `routing.profile.delete` (Tier 2,
  approved in Ixway). It refuses subscription pools and a profile that an
  organization, team, person, project or key default still names; restore
  cannot undo a deletion, so re-create the profile with `routing.profile.put`.
- Application version `0.6.0` and local container version `0.6.0-local`.
  SDK package versions remain independent; source versioning does not publish
  a qualified container image or enable the release train, which is off by
  default.

## 0.5.0

- **Upgrading with the bundled Compose file:** its Postgres is now 19, and
  the 19 image refuses an existing PostgreSQL 18 cluster, so the database
  container restarts in a loop. Before upgrading, keep 18 with a
  `postgres:18-alpine` override, or move the data to 19 first. Both are
  described in
  [Upgrading the bundled Postgres](docs/deployment.md#upgrading-the-bundled-postgres).
- **Security hardening:**
  - Ixway's own environment variables can't be used as outbound credentials,
    and vault secrets must match their purpose (provider, export or webhook).
  - Readers without content access no longer see repository names, person
    filters or per-call summaries on aggregate, gateway and people pages.
  - Project admins can't change a project's status or retention, audit
    retention has a 30-day floor, and only gateway configurers issue
    `qualified` keys.
  - Sign-in: using a login link revokes the others, a known-device cookie
    protects the owner's budget, logout ends the whole session chain, and OIDC
    attempts are capped per source.
  - Outbound clients don't follow redirects and cap response bodies. Upstream
    cookie, CORS and CSP headers are dropped, and CSV exports neutralise
    formulas.
  - `/metrics` without a token refuses proxied requests, the release image
    generates a per-container Erlang cookie, and the placeholder admin token
    is refused at boot.
  - Control-MCP fields carrying user-written text return as
    `{"untrusted_text": ...}`.
- **Capture-off insight:**
  - What web calls asked for is kept without stored bodies.
  - Efficiency context, subagent titles and reviewer notes stay while the
    evidence's content window is open.
- **Sessions:** Network destinations and MCP servers drill into their calls in
  a drawer, and Codex subagents show on the session page.
- **Routing:** Live profiles can rank by output speed or completion time, from
  a recency-weighted speed baseline per model.
- Faster Efficiency, Repetition, Waste, Composition, Inference debt and
  Insights reads.
- Application version `0.5.0` and local container version `0.5.0-local`.
  SDK package versions remain independent; source versioning does not publish
  a qualified container image or enable the release train, which is off by
  default.

## 0.4.0

- Application version `0.4.0` and local container version `0.4.0-local`.
  SDK package versions remain independent; source versioning does not publish
  a qualified container image or enable the release train, which is off by
  default.

## 0.3.1

- **One table method:** about sixty more tables move onto the shared Masu
  table.
  - Rows that open highlight as a whole row, and can open an in-place editor by
    event.
  - Rows can carry state, and columns can be pinned.
  - Rows whose links change with a filter now redraw.
- **Efficiency and recurring work:**
  - Findings are evidence-first, with person and type filters.
  - Recurring work is classified by what its runs did.
  - Repetition gains quality floors, harness exclusions and people reach.
- **MCP and network:**
  - Per-server drilldowns, with on-demand definitions shown as such rather than
    0.
  - Network host and category drilldowns.
  - MCP server and network action insight in sessions.
- **Navigation and spend:**
  - Lossless drill-and-return: list sort, page and tab live in the URL.
  - Person-first spend and an owner-led budget burn-down.
  - A cost-spike path with period deltas.
- **Interface:**
  - Empty states say why they are empty.
  - Disclosure and fact-list components for prose behind the data.
- Session MCP usage leaves out nameless result-only tool calls.
- Application version `0.3.1` and local container version `0.3.1-local`.

## 0.3.0

- Unify the application around Telemetry components and Hattori engines, with
  improved navigation, layouts and preserved sidebar state.
- Manage scoped subscription pools and owner reserves, publish only shared
  member models, and support reviewed pool-management plans through control MCP.
- Publish conservative fast-service mode metadata in model discovery and preserve client `service_tier` through OpenAI/Codex translation.
- Preserve nullable Anthropic compaction usage and refuse incomplete sampling or
  cache costs, including custom tariffs.
- Reduce attribution SQL round trips during derivation and expose bounded SQL,
  background-work and observation-recovery diagnostics.
- Release query executor monitors and exact ownership correctly, preventing a
  completed caller from clearing another caller's active slot.
- Extend native workload experiments with isolated PgBouncer query-policy pools,
  independent query safeguards, cohort durability and bounded post-load recovery.
- Refine small-team self-hosting and define the inference-device identity,
  authority and lifecycle contract without enabling device placement.
- Update runtime libraries, native-build compatibility and fixed-package image
  review checks. SDK package versions remain independent.
- Application version `0.3.0` and local container version `0.3.0-local`.
- Keep library migration SQL on the selected dynamic Ecto repo and transaction.
  PhoenixMountable temporarily pins the immutable fix from upstream PR
  hattoriai/phoenix_mountable#27 until a qualified Hex release contains it.

Source versioning does not establish a sustainable workload envelope, production
recovery or qualified container promotion. See the [roadmap](docs/roadmap.md) and
[verified builds](docs/deployment.md#versions-and-verified-builds) for the separate acceptance gates.

## 0.2.0

First official versioned source release of Ixway, an open-source LLM gateway
on the BEAM. One installation serves one organization with multiple users and
projects.

- Byte-faithful proxying for matching provider dialects, with explicit
  cross-dialect translation boundaries.
- Keys, project access, budget preflight, routing policies and provider pools.
- Usage and spend reporting, request observation, session analysis and
  consent-controlled capture.
- Browser administration, management APIs, control MCP and independently
  versioned SDKs and harness integrations.
- Removal of unused internal helpers, stale test utilities and obsolete UI
  wrappers after Reach/Reacher call-site review; corrected Ecto query types.
- Application version `0.2.0` and local container version `0.2.0-local`.

See the [architecture](docs/architecture.md) for implemented behavior and
its limits, and the [roadmap](docs/roadmap.md) for unfinished work. Source
versioning does not establish live-provider, capacity, native-image or production
recovery qualification. The source tag is created after release-PR merge and
successful checks; qualified container publication follows its own release train.

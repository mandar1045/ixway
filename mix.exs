defmodule Ixway.MixProject do
  use Mix.Project

  @source_version "2026.12.2"

  def project do
    [
      app: :ixway,
      version: release_version(),
      elixir: "~> 1.17",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: compiled_source_alias() ++ aliases(),
      deps: deps(),
      test_ignore_filters: ["test/plumbline/standard.exs"],
      test_coverage: [output: System.get_env("MIX_TEST_COVERAGE_DIR", "cover")],
      releases: [ixway: [steps: [:assemble, &prune_catalog_caches/1]]],
      name: "ixway",
      docs: &docs/0,
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      listeners: [Phoenix.CodeReloader],
      dialyzer: [
        plt_file: {:no_warn, "priv/plts/dialyzer.plt"},
        # LLMDB is runtime-false because ReqLLM includes it in releases; ixway
        # still calls its public API directly, so retain its specs in the PLT.
        plt_add_apps: [:ex_unit, :mix, :llm_db],
        ignore_warnings: ".dialyzer_ignore.exs"
      ],
      usage_rules: [file: "AGENTS.md", usage_rules: [{~r/.*/, link: :markdown}]]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {Ixway.Application, []},
      env: [source_version: @source_version],
      extra_applications: [:logger, :runtime_tools, :os_mon]
    ]
  end

  def cli do
    [
      preferred_envs: [
        precommit: :test,
        "test.distributed": :test,
        "test.fast": :test,
        "test.property": :test,
        "test.regression": :test,
        "test.harness_timing": :test,
        "test.live": :test,
        "test.shaping_timing": :test,
        "test.parallel": :test,
        "test.plumbline": :test,
        "test.js": :test,
        "test.workload": :test,
        "test.actions": :test
      ]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # CI sets IXWAY_VERSION when it builds an immutable release image. Keeping a
  # normal development version makes local Mix commands pleasant, while
  # validating the override here prevents publishing an image Mix cannot name.
  defp release_version do
    version = System.get_env("IXWAY_VERSION", @source_version)

    case Version.parse(version) do
      {:ok, _parsed_version} -> version
      :error -> raise "IXWAY_VERSION must be a semantic version, got: #{inspect(version)}"
    end
  end

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:bcrypt_elixir, "~> 4.0"},
      {:qqr, "== 0.2.0"},
      {:hammer, "~> 7.6.0"},
      {:phoenix, "~> 1.8.17"},
      {:phoenix_ecto, "~> 4.5"},
      {:ecto_sql, "~> 3.13"},
      {:ecto_psql_extras, "~> 0.8"},
      {:postgrex, ">= 0.0.0"},
      {:phoenix_html, "~> 4.4"},
      {:phoenix_live_reload, "~> 1.2", only: :dev},
      {:webauthn_components, "~> 0.11.3"},
      {:phoenix_live_view, "~> 1.2.14"},
      # lazy_html 0.1.14 requires Fine 0.2, whose decoder API breaks EXLA 1.0.
      # Keep the shared native build dependency compatible in every environment.
      {:lazy_html, "~> 0.1.0 and < 0.1.14", only: :test},
      {:phoenix_live_dashboard, "~> 0.9.0"},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.5", runtime: Mix.env() == :dev},
      # Production static compression happens during `phx.digest`; neither
      # compressor is part of the running release application set.
      {:phoenix_bakery, "~> 1.0", runtime: false},
      {:brotli, "~> 0.3.0", runtime: false},
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1},
      {:daisyui,
       github: "saadeghi/daisyui",
       tag: "v5.8.3",
       sparse: "packages/bundle",
       app: false,
       compile: false,
       depth: 1},
      {:swoosh, "~> 1.30"},
      {:req, "~> 0.5"},
      {:tz, "~> 0.28.2"},

      # ReqLLM handles translated egress and typed evaluation. Return to Hex
      # once a release includes the catalogue transport and provider wire fixes.
      {:req_llm,
       github: "agentjido/req_llm",
       ref: "a02fe3e1e99bae3875a90dd73ad3428a1f5b134b",
       override: true},
      # Internal agent execution; proxy egress continues to use ReqLLM directly.
      # Public on Hex since 0.8.0 (Apache-2.0; ADR-0108).
      {:lemieux, "~> 1.6.0"},
      # ReqLLM includes LLMDB in its OTP application. Keeping this direct
      # dependency runtime-false lets ixway call its catalog API without
      # listing the same application both directly and as ReqLLM's included
      # application in an assembled OTP release.
      # This revision bundles the hosted endpoints and conditional Ollama Cloud rates.
      {:llm_db,
       github: "agentjido/llmdb",
       ref: "836b069f46839270b179386aa515dfcd196f67b1",
       override: true,
       runtime: false},
      # LLMDB requires Zoi 0.20. The pinned ReqLLM still declares 0.19.
      # Remove the override when their requirements overlap.
      {:zoi, "~> 0.20.0", override: true, runtime: false},
      # Finch also carries byte-faithful passthrough directly.
      {:finch, "~> 0.24"},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:gettext, "~> 1.0"},
      {:jason, "~> 1.2"},
      # Versioned external-management assertions use an audited JWS library,
      # never a symmetric service secret shared with customer installations.
      {:jose, "~> 1.11.13"},
      # The control MCP's protocol base (ADR-0281 decision 2). Pinned exactly:
      # it carries the wire contract harnesses depend on.
      {:phantom_mcp, "== 0.9.0"},
      {:ueberauth, "~> 0.11"},
      {:ueberauth_oidcc, "~> 0.5.0"},
      {:oidcc, "~> 3.9"},
      {:dns_cluster, "~> 0.3.0"},
      # Read-only routing-profile flow canvas (ADR-0288). Pre-1.0 and single
      # author: pinned to the 0.7 series; review every upgrade by hand.
      {:hakushi, "~> 0.7.0"},
      # UI engines stay behind Telemetry components and the existing scoped reads.
      {:erabi, "~> 0.3.0"},
      {:koyomi, "~> 0.3.0"},
      {:jumon, "~> 0.2.0"},
      {:masu, "~> 0.10.1"},
      {:narabe, "~> 0.2.0"},
      {:fude, "~> 0.9.0"},
      {:tayori, "~> 0.5.0"},
      # Dynamic-repo migration isolation: upstream PR hattoriai/phoenix_mountable#27.
      # Return this existing package to Hex after that fix is released.
      {:phoenix_mountable,
       git: "https://github.com/hattoriai/phoenix_mountable.git",
       ref: "ad0a042446ac3197530ad071729ca16b3a41cdf5",
       override: true},
      {:bandit, "~> 1.14"},

      # Observation plane: Broadway parallelizes settlement preparation while
      # the chain writer stays single (see Ixway.Observe.Pipeline).
      {:broadway, "~> 1.2"},

      # Local intelligence: the Nx ecosystem in-tree — ADR-0023.
      # EXLA is both the shipped and the tested backend (golden fixtures pin
      # quantized output to its arithmetic); axon is deliberately not declared
      # directly — Bumblebee brings it, and declaring it would claim we define
      # architectures here, which we don't yet.
      {:nx, "~> 1.0"},
      {:exla, "~> 1.0"},
      # EXLA 1.0's custom decoders require Fine's pre-0.2 native API.
      {:fine, "~> 0.1.6", runtime: false},
      {:bumblebee, "~> 0.8"},
      # Already here transitively (Bumblebee's), made explicit because
      # `Ixway.Observe.Tokenizer` calls it directly (ADR-0071). No new package
      # to audit — this adds a name to mix.exs, not a dependency to the tree.
      {:tokenizers, "~> 0.5"},
      {:scholar, "~> 0.4"},

      # Background jobs and clustering
      {:oban, "~> 2.23"},
      {:libcluster, "~> 3.5"},
      {:local_cluster, "~> 2.1", only: [:test]},
      # Property tests for the query surface: every generated spec compiles to
      # SQL over `ixq_*` views only (ADR-0068 clause D5).
      {:stream_data, "~> 1.1", only: :test},

      # Agent tooling and QA
      {:tidewave, "~> 0.8", only: :dev},
      {:temper, "~> 0.4.0", only: [:dev, :test], runtime: false},
      {:plumbline, "== 0.9.0", only: [:dev, :test], runtime: false},
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev, :test], runtime: false},
      {:mix_audit, "~> 2.1", only: [:dev, :test], runtime: false},
      {:ex_doc, "~> 0.40", only: [:dev, :test], runtime: false},
      {:usage_rules, "~> 1.2", only: [:dev, :test], runtime: false},
      {:sobelow, "~> 0.15", only: [:dev, :test], runtime: false},
      {:reach, "~> 2.8", only: [:dev, :test], runtime: false}
    ]
  end

  # Two ExDoc builds from one tree. `mix docs` is the contributor reference
  # that precommit checks: every maintained guide, the ADRs and the module
  # docs. `mix docs.site` is the public site (docs.ixway.ai): user and
  # operator guides only, no module reference, no contributor material. Both
  # render the configuration guide's own constructs (docs/site/markdown.exs)
  # and the generated reference pages (`mix ixway.docs.reference`).
  defp docs do
    Code.require_file("docs/site/markdown.exs")
    Code.require_file("docs/site/site.exs")

    common = [
      api_reference: false,
      markdown_processor: IxwayDocs.Markdown,
      logo: "design/telemetry/brand/icons/favicon.svg",
      favicon: "design/telemetry/brand/icons/favicon.svg",
      assets: %{"docs/site/static" => "static", "priv/static/fonts" => "fonts"},
      before_closing_head_tag: fn
        :html -> ~s(<link rel="stylesheet" href="static/telemetry-exdoc.css">)
        _format -> ""
      end
    ]

    profile =
      if System.get_env("DOCS_PROFILE") == "site", do: site_docs(), else: repo_docs()

    Keyword.merge(common, profile)
  end

  # Guides a self-hosting operator or a client integrator reads. Everything
  # else (architecture, ADRs, roadmap, test process and qualification notes)
  # stays on GitHub only.
  @public_guides ~w(
    team-self-hosting deployment organization-sign-in
    api api-keys execution-observability
    providers-openai-compatible providers-cloudflare providers-nvidia
    providers-ollama local-inference-fleet subscription-pooling codex-pooling claude-subscription-relay
    subscription-usage routing-and-batches route-economics
    operability metrics performance ask
  )

  # Generated by `mix ixway.docs.reference`; the `docs` alias runs it first.
  @generated_reference [
    {"_build/docs-src/settings-reference.md", [filename: "settings-reference"]},
    {"_build/docs-src/environment-variables.md", [filename: "environment-variables"]}
  ]

  defp configure_guide do
    "docs/configure/*.md"
    |> Path.wildcard()
    |> Enum.reject(&(Path.basename(&1) in ["README.md", "settings-reference.md"]))
  end

  # The site's own pages, in reading order. Each section is a sidebar group.
  @site_pages ~w(
    get-started/quickstart-homelab get-started/quickstart-team
    get-started/connect-a-provider get-started/get-a-key get-started/connect-your-tools
    get-started/bring-your-team get-started/troubleshooting
    concepts/how-ixway-works concepts/life-of-a-request concepts/people-projects-and-keys
    concepts/routing concepts/sessions-turns-and-threads concepts/capture-and-privacy
    concepts/deployment-and-clustering concepts/what-ixway-does-not-promise
    use/find-your-way-around use/your-own-usage use/review-a-session use/find-a-request
    use/watch-live-traffic use/what-spend-was-for use/what-ai-work-produced
    use/trace-an-application use/ask-about-your-usage use/build-a-query use/track-jobs
    use/notifications-and-help use/why-is-this-page-empty
    cost/how-ixway-computes-cost cost/see-what-you-spent cost/fix-unpriced-requests
    cost/watch-budgets cost/check-an-invoice cost/prompt-caching cost/measure-savings
    cost/find-waste cost/find-work-to-automate cost/efficiency-findings cost/see-who-spent-it
    agents/what-agents-are-made-of agents/skills agents/observed-mcp-servers
    agents/network-destinations agents/ai-bill-of-materials
    integrate/integrate integrate/call-the-gateway integrate/client-sdks
    operate/gateway-health operate/explain-a-routing-decision
    operate/provider-health-and-capacity operate/durable-work
    operate/upgrade-back-up-and-recover
  )

  # Site sidebar groups, matched against each extra's path.
  @site_groups [
    "Start here": ~r{^docs/site/overview\.md$},
    "Get started":
      ~r{^docs/(site/get-started/|team-self-hosting\.md$|deployment\.md$|organization-sign-in\.md$)},
    Concepts: ~r{^docs/site/concepts/},
    "Use Ixway": ~r{^docs/(site/use/|ask\.md$)},
    "Cost and efficiency": ~r{^docs/site/cost/},
    Agents: ~r{^docs/site/agents/},
    Integrate: ~r{^docs/(site/integrate/|api\.md$|api-keys\.md$|execution-observability\.md$)},
    "Configuration guide": ~r{^docs/configure/},
    "Providers and routing":
      ~r{^docs/(providers-.*|local-inference-fleet|subscription-.*|claude-subscription-relay|codex-pooling|routing-and-batches|route-economics)\.md$},
    Operate: ~r{^docs/(site/operate/|operability\.md$|metrics\.md$|performance\.md$)},
    Reference: ~r{^(_build/docs-src/|CHANGELOG\.md$)}
  ]

  # Every Mix task is classified here; test/mix/docs_site_mix_tasks_test.exs
  # fails on a task in neither list. Operator tasks are commands a published
  # guide (`site_guides/0`) tells the reader to run, and only they get a page
  # on the public site. ExDoc links a bare `mix name` code span to its task
  # page, so a published page that writes an internal task that way fails
  # `docs.site --warnings-as-errors` ("reference to a filtered module"):
  # point at the operator path instead, or name the task without `mix`.
  @operator_mix_tasks ~w(
    ixway.accounts.bootstrap ixway.audit ixway.gen.key ixway.org.import
    ixway.pricing.seed ixway.reconcile ixway.verify_chain
    ixway.models.expand ixway.models.observed ixway.local.plan ixway.fleet.calibrate
    ixway.capabilities.seed ixway.capabilities.alias ixway.capabilities.propose
    ixway.probe_capabilities ixway.switchyard.routes
    ixway.routing.eval ixway.classifier.forecast ixway.escalation.eval ixway.ask.eval
    ixway.system_one.eval ixway.system_one.export ixway.system_one.probe
    ixway.extract ixway.enrich ixway.tokenize ixway.reingest ixway.rollups.rebuild
  )

  # Contributor tooling, demos, research harnesses, and maintenance with no
  # operator guide (the release shell's `Ixway.Release` calls are the
  # documented path for owner recovery, automation and key rotation).
  @internal_mix_tasks ~w(
    test.parallel bench.overhead bench.capacity bench.page bench.routing_plan bench.system_one
    ixway.design.build ixway.docs.reference ixway.release.version ixway.release.notices ixway.export_fixtures
    ixway.demo ixway.demo.gateway ixway.demo.observed ixway.demo.reset ixway.org.demo_roster
    ixway.extract.pilot ixway.intel ixway.intel.eval ixway.latency.eval ixway.cache_truth
    ixway.accounts.recover ixway.automation ixway.encryption ixway.capture_compact
    ixway.call_signatures ixway.org.backfill ixway.outputs.backfill ixway.served_backfill
  )

  @doc false
  def site_groups, do: @site_groups

  @doc false
  def mix_tasks_by_audience, do: [operator: @operator_mix_tasks, internal: @internal_mix_tasks]

  # The site's hand-written Markdown after the overview, in sidebar order.
  @doc false
  def site_guides do
    Enum.map(@site_pages, &"docs/site/#{&1}.md") ++
      Enum.map(@public_guides, &"docs/#{&1}.md") ++
      configure_guide()
  end

  # Every page of the public site, in sidebar order.
  @doc false
  def site_extras do
    [{"docs/site/overview.md", [title: "Overview", filename: "overview"]}] ++
      site_guides() ++
      @generated_reference ++
      [{"CHANGELOG.md", [title: "Changelog"]}]
  end

  defp site_docs do
    extras = site_extras()

    # The generated reference stands in for the guide's own stub page.
    published =
      extras
      |> MapSet.new(fn
        {path, _opts} -> path
        path -> path
      end)
      |> MapSet.put("docs/configure/settings-reference.md")

    # ExDoc indexes an extra's raw file for search, so pages with review notes
    # are read from note-free copies (docs/site/site.exs).
    {extras, groups_for_extras} = IxwayDocs.Site.without_review_notes(extras, @site_groups)

    [
      main: "overview",
      markdown_processor: {IxwayDocs.Markdown, published: published},
      # Screenshots (scripts/docs_screenshots.mjs) are the site's own.
      assets: %{
        "docs/site/static" => "static",
        "priv/static/fonts" => "fonts",
        "docs/site/images" => "images"
      },
      output: "doc/site",
      canonical: "https://docs.ixway.ai/",
      # The footer's quick switch searches hexdocs.pm packages; this is not one.
      footer: false,
      formatters: ["html"],
      # The site documents the product, not its source, so no "View source" links.
      homepage_url: "https://ixway.ai",
      extras: extras,
      groups_for_extras: groups_for_extras,
      # The product, not its code: the only module pages are the mix tasks
      # the guides tell operators to run. Other module names stay as code.
      filter_modules: fn module, _meta ->
        String.starts_with?(inspect(module), "Mix.Tasks.") and
          Mix.Task.task_name(module) in @operator_mix_tasks
      end,
      groups_for_modules: ["Mix tasks": ~r/^Mix\.Tasks\./],
      skip_code_autolink_to: &String.starts_with?(&1, ["Ixway", "IxwayWeb", "Mix.", "mix "])
    ]
  end

  defp repo_docs do
    # Every card is a README.md, so each needs its own filename.
    design_cards =
      for path <- Path.wildcard("design/telemetry/components/*/README.md") do
        name = path |> Path.dirname() |> Path.basename()
        {path, [title: name, filename: "design-#{name}"]}
      end

    # Publish maintained guides deliberately. Dated plans and campaign output
    # are not part of every reader's default navigation.
    contributor_guides = ~w(
      documentation-map architecture roadmap
      local-benchmarks workload-qualification routing-qualification management
      demo testing design-system releasing
    )

    extras =
      [
        {"README.md", [title: "Overview", filename: "overview"]},
        {"CHANGELOG.md", [title: "Changelog"]}
      ] ++
        Enum.map(contributor_guides ++ @public_guides, &"docs/#{&1}.md") ++
        [
          "docs/adr/architecture-decisions.md",
          "docs/adr/core-and-authority.md",
          "docs/adr/gateway-and-protocols.md",
          "docs/adr/routing-and-capacity.md",
          "docs/adr/observation-and-storage.md",
          "docs/adr/usage-and-accounting.md",
          "docs/adr/intelligence-and-privacy.md",
          "docs/adr/configuration-and-experience.md",
          "docs/adr/operations-and-reliability.md"
        ] ++
        configure_guide() ++
        @generated_reference ++
        [
          {"docs/configure/README.md",
           [title: "Writing the configuration guide", filename: "configure-authoring"]},
          {"design/telemetry/README.md",
           [title: "Telemetry brand book", filename: "design-brand-book"]},
          {"design/telemetry/directions.md",
           [title: "Why Telemetry", filename: "design-why-telemetry"]}
          | design_cards
        ]

    [
      main: "overview",
      # Set here, not on the project: ExDoc lets the project's values win, and
      # the public site profile does not link to source.
      source_url: "https://github.com/Ixway-Labs/ixway",
      homepage_url: "https://github.com/Ixway-Labs/ixway",
      # The README's pictures, at the paths it names them by.
      assets: %{
        "docs/site/static" => "static",
        "priv/static/fonts" => "fonts",
        "docs/readme" => "docs/readme",
        "docs/site/images" => "docs/site/images",
        "design/telemetry/brand/svg" => "design/telemetry/brand/svg"
      },
      extras: extras,
      groups_for_extras: [
        "Start here": ~r{^(README\.md|docs/(documentation-map|architecture)\.md)$},
        "Status and decisions": ~r{^docs/(roadmap\.md|adr/)},
        "Configuration guide": ~r{^(docs/configure/|_build/docs-src/)},
        "Design system": ~r{^(docs/design-system\.md|design/)},
        "Operator and contributor guides": ~r{^docs/}
      ]
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  # The CI restore action sets this only after verifying the producer's archive.
  # Nested tasks and partition VMs use Mix's normal code loading and config checks.
  defp compiled_source_alias do
    if Mix.env() == :test and System.get_env("IXWAY_CI_COMPILED_WORKSPACE") == __DIR__,
      do: [compile: ["compile --no-compile"]],
      else: []
  end

  defp aliases do
    [
      setup: ["deps.get", "ecto.setup", "assets.setup", "assets.build"],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      # LocalCluster renames the node before the app tree boots, so the whole
      # suite runs with --no-start; test_helper.exs starts :ixway itself.
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test --no-start"],
      "test.fast": ["test --exclude browser"],
      "test.distributed": ["test --only distributed"],
      "test.property": [&test_segment("test_type:property", &1)],
      "test.regression": [&test_segment("regression", &1)],
      "test.harness_timing": ["test --only benchmark test/ixway/bench/sustained_test.exs"],
      # Real provider calls, each gated on its own LIVE_* credential variable
      # (`Ixway.Live.ProviderLiveTest`); excluded from every ordinary run.
      "test.live": ["test --only live_provider test/ixway/live/provider_live_test.exs"],
      "test.shaping_timing": [
        "test --only shaping_timing test/ixway/shape/shipped_families_test.exs"
      ],
      "test.plumbline": ["cmd env MIX_ENV=test mix run --no-start scripts/plumbline.exs"],
      "test.js": ["cmd node --test assets/js/*.test.mjs"],
      "test.workload": ["cmd python3 -B -m unittest discover -s scripts -p 'test_workload_*.py'"],
      "test.actions": ["cmd python3 -B -m unittest discover -s scripts -p 'test_actions_*.py'"],
      "assets.setup": ["tailwind.install --if-missing", "esbuild.install --if-missing"],
      "assets.build": ["compile", "tailwind ixway", "esbuild ixway"],
      "assets.deploy": [
        "tailwind ixway --minify",
        "esbuild ixway --minify",
        "phx.digest"
      ],
      # The reference pages are generated before ExDoc reads them.
      docs: ["ixway.docs.reference", "docs"],
      "docs.site": [&site_docs_profile/1, "docs", &check_site_output/1],
      precommit: [
        "deps.unlock --check-unused",
        # The audits read mix.lock only; they must precede compile, which drops
        # the Hex archive from the code path for the rest of the alias.
        "hex.audit",
        "deps.audit",
        "compile --warnings-as-errors",
        "format",
        "credo --strict",
        # Structural policy from .reach.exs — chiefly the iron rule that
        # nothing on the request path touches Postgres. Smells stay advisory:
        # `mix reach.check --smells`.
        "reach.check --arch",
        "usage_rules.sync --yes",
        "xref graph --label compile-connected --fail-above 0",
        "sobelow --exit --skip",
        "docs --warnings-as-errors",
        "docs.site --warnings-as-errors",
        "test.js",
        "test.workload",
        "test.actions",
        &precommit_tests/1
      ]
    ]
  end

  # Not IXWAY_-prefixed: priv/runtime.exs clears those in the test env.
  # Precommit has already run `docs` for the contributor build, and Mix runs
  # a task once per invocation unless it is re-enabled.
  # LLMDB reads only its packaged snapshot and history at run time. Its
  # upstream/ and remote/ directories are the raw source dumps its build-time
  # ETL merged into that snapshot, which the release has no right or need to
  # redistribute.
  defp prune_catalog_caches(release) do
    for catalog <- Path.wildcard(Path.join([release.path, "lib", "llm_db-*", "priv", "llm_db"])),
        cache <- ~w(upstream remote),
        do: File.rm_rf!(Path.join(catalog, cache))

    release
  end

  defp site_docs_profile(_args) do
    System.put_env("DOCS_PROFILE", "site")
    Mix.Task.reenable("docs")
  end

  # Review notes, internal tasks and development commands must not reach the
  # built pages or their search index.
  defp check_site_output(_args) do
    Code.require_file("docs/site/site.exs")
    IxwayDocs.Site.check!("doc/site", @internal_mix_tasks)
  end

  defp test_segment(tag, args) do
    # A bare --only still compiles every test file. For the common invocation,
    # shortlist files containing the declaration, then let ExUnit select cases.
    # Paths and other native options retain Mix's own argument handling.
    paths =
      case OptionParser.parse(args,
             strict: [
               seed: :integer,
               trace: :boolean,
               dry_run: :boolean,
               formatter: :keep,
               warnings_as_errors: :boolean
             ]
           ) do
        {_opts, [], []} ->
          marker =
            if tag == "test_type:property",
              do: ~r/\bExUnitProperties\b|^\s*property[ \t(]/m,
              else: tag

          files =
            Enum.filter(Path.wildcard("test/**/*_test.exs"), fn path ->
              File.read!(path) =~ marker
            end)

          if files == [], do: Mix.raise("No test files declare #{tag}")
          files

        _other ->
          []
      end

    Mix.Task.run("test", ["--only", tag] ++ args ++ paths)
  end

  defp precommit_tests(args) do
    # Plumbline owns the ordinary suite and its combined coverage. A focused
    # selection must never replace the measurements of a full run.
    {_opts, paths, unsupported} =
      OptionParser.parse(args, strict: [seed: :integer, warnings_as_errors: :boolean])

    if paths != [] or unsupported != [] do
      # In a single VM the synchronous harness already runs after the async tests.
      # Explicit filters and file selections keep their ordinary Mix semantics.
      include_timing? =
        paths == [] and
          not Enum.any?(args, &String.starts_with?(&1, ["--only", "--include", "--exclude"]))

      filters = if include_timing?, do: ["--include", "benchmark"], else: []
      Mix.Task.run("test", ["--warnings-as-errors" | filters ++ args])
    else
      Mix.Task.run("test.plumbline", ["--with-harness-timing" | args])
    end
  end
end

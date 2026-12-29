# ixway logo: Shortest x

The ixway mark is an x with its waste removed. Two crossed diagonals join four corners using 85.0 units of line. The mark joins the same four corners with 80.5 units: two short arms meet at each end of a bridge, and every joint sits at 120°. That is the shortest possible network between those points (a Steiner tree), so the efficiency claim is literally true of the drawing. The same shape also describes the product: tools come in on one side, share one path through ixway, and fan out to models on the other.

The wordmark is drawn, not typeset. Its five letters are built from the mark's own parts: straight strokes, one circle, round ends. No font contains it. Never retype "ixway" in a font where the logo belongs.

`ixway-logo-sheet.png` shows every variant at a glance.

## Files

All SVGs are filled outlines (no strokes) with tight bounding boxes. Each comes in four colours: `-ink`, `-paper`, `-lime`, and `-current` (`fill="currentColor"`, for inline use in HTML). `ixway-lockup-tile.svg` is the exception: one file, with its own ground and clear space.

| File | Use |
| --- | --- |
| `svg/ixway-lockup-*.svg` | Primary logo: mark + wordmark, horizontal. |
| `svg/ixway-lockup-tile.svg` | The horizontal lockup in ink on a rounded lime tile. Use where the page may be light or dark and you can't tell which, such as the repository README. |
| `svg/ixway-lockup-stacked-*.svg` | Square-ish spaces: covers, splash, social cards. |
| `svg/ixway-mark-*.svg` | The mark alone, 24px and up. |
| `svg/ixway-mark-small-*.svg` | The mark below 24px (heavier stroke, 6.4 vs 5.4 on the 48 grid). Use in the sidebar chip and favicons. |
| `svg/ixway-wordmark-*.svg` | The name alone, where the mark already appears nearby. |
| `png/…-{512,1024,2048}w.png` | Transparent PNGs of the lockups; marks at 256/512/1024 wide. |
| `icons/favicon.svg`, `favicon.ico` (16/32/48), `favicon-{16,32,48}.png` | Browser tab. Lime tile, ink mark. Works on light and dark tab bars. |
| `icons/apple-touch-icon.png` (180) | iOS home screen. Full-bleed; iOS rounds the corners. |
| `icons/icon-192.png`, `icon-512.png` | Web app manifest, `purpose: any` (rounded lime tile). |
| `icons/icon-maskable-512.png` | Manifest, `purpose: maskable` (full bleed, mark inside the 80% safe zone). |
| `icons/icon-dark-512.png`, `icon-dark.svg` | Alternate tile: lime mark on night, for dark contexts. |
| `icons/avatar-1024.png` | GitHub / social avatar. |
| `source/` | The scripts that generate everything here from the stroke geometry. |

## Colour

The logo is always one colour. Use the Telemetry tokens:

| Token | Hex | Where |
| --- | --- | --- |
| ink (`primary-content`, light `base-content`) | `#0a0d12` | Logo on light grounds and on lime. |
| paper (dark `base-content`) | `#f2f5f8` | Logo on dark grounds. |
| lime (`primary`) | `#c8f031` | The brand tile, or the mark alone on night. Never lime on white. |
| night (dark `base-200`) | `#07090d` | Dark tile ground. |

## Rules

- **Clear space:** keep half the mark's height clear on every side of the mark or lockup.
- **Minimum size:** mark 16px tall (use `mark-small` below 24px); horizontal lockup 96px wide; stacked lockup 64px wide.
- **One colour.** Never colour the two halves of the mark differently: each half then reads as a chevron (`>` `<`).
- **Don't redraw the x as crossed diagonals,** rotate the mark, outline it, or add gradients, shadows or glows.
- **Don't retype the wordmark,** and don't change its letter spacing or its spacing to the mark.

## Construction

- 48-unit grid. Arm ends at (8,10), (8,38), (40,10), (40,38); junctions at (16.083, 24) and (31.917, 24), with 120° between every pair of branches.
- Mark stroke 5.4, round caps and joins. `mark-small` stroke 6.4.
- Wordmark: stroke 4.4 on its own grid (x-height 22 units), round caps. In the horizontal lockup it is scaled 0.92 and starts 64 units from the mark's grid origin.
- The mark's outline is exact lines and arcs. The wordmark's curves are cubic Béziers, checked against the stroked source at 1600px wide: 260 edge pixels differ, none by more than half a pixel's coverage.

## In the app

- **Interface:** `IxwayWeb.Logo` renders the chip mark (`brand_mark/1`, the small mark at 72% of the lime `ix-brand-mark` chip) and the wordmark (`wordmark/1`, 1.1em tall), which `Layouts.brand/1` puts in the sidebar and top bar, and the stacked lockup (`lockup_stacked/1`, 96px wide), which the sign-in and error pages use. All are inline SVG in `currentColor`. The release image has no `design/`, so the module carries a copy of the path data in `svg/ixway-mark-small-current.svg`, `svg/ixway-mark-current.svg`, `svg/ixway-wordmark-current.svg` and `svg/ixway-lockup-stacked-current.svg`. `IxwayWeb.LogoTest` fails when the copy drifts.
- **Static files:** `priv/static/favicon.ico`, `priv/static/images/icons/` (favicon.svg, apple-touch-icon, 192/512 and maskable icons) and `priv/static/manifest.json`, linked from the root layout. `manifest.json` is in `IxwayWeb.static_paths/0`, and `LogoTest` checks that every one of these files is served.
- **Flowing mark:** `flowing_mark/1` is the standard mark with packets cut out of it by the `FlowMark` hook: they enter the left arms, shrink from dashes to dots on the bridge, and leave by the right arms. It stays one colour and never leaves the silhouette. It animates only at an observed request rate, and today only in the Traffic hub (ADR-0219). The marketing site runs the same animation in its hero and closing marks, in its own palette.
- **Changing the logo:**
  1. Edit `source/build.py` and regenerate the kit.
  2. Copy the four `d`/`viewBox` pairs into `IxwayWeb.Logo`.
  3. Copy the icons into `priv/static`.
  4. Update the card previews that show the brand (Sidebar, AuthCard, ErrorPage, Cover, AskPanel, MobileShell, PageOverview, PageSession, PageLiveTail, TrafficMap, FlowingMark).

## Typefaces

Decided 2026-10-16 (ADR-0218). ADR-0211 chose Outfit for display on 2026-10-14; ADR-0218 replaced the interface and data faces beside it. There are three fonts, each with one job:

| Role | Font | Telemetry token | Covers |
| --- | --- | --- | --- |
| Headings, figures and the brand line | **Outfit** | `--font-display` | Page titles, panel and dialog titles, section heads, the typeset brand name, stat values, the hero figure, the donut centre, error codes, step numbers. |
| Interface text | **Figtree** | `--font-sans` | Body, nav, buttons, badges, inputs, and every phrase, including meta lines and counts in a sentence. |
| Data | **JetBrains Mono** | `--font-mono` | Values a reader could copy: ids, models, timestamps, table numbers, code, keys. Also eyebrow labels and status glyphs. |

**Why Outfit.** It shares the drawn wordmark's single-storey a and straight y, and its square ends and compact texture suit an instrument. It runs from weight 100 to 900. Its default digits are proportional, but under `tabular-nums` (the `tnum` feature) every digit is the same width, so one face carries headings and live numbers alike. That was checked against the font file, not a spec sheet.

**Why Figtree.** It is built on the same geometric construction as Outfit, so the text under a heading agrees with it. Archivo, a grotesque, did not. It has `tnum`.

**Why JetBrains Mono.** Its letterforms are conventional, so ids read as data rather than as costume, and its tall x-height holds up at 12px. It carries `→ ↓ ↑ ≈ ✕ ◌`.

**The rule.** If a reader could copy it into a terminal or a filter, it is mono. If it is a sentence or part of one, it is Figtree with `tabular-nums`. "ollama · 640 ms first byte" is Figtree with `ollama` in mono.

In Telemetry:

- `tokens.json` lists the three files under `type.fonts`, and `mix ixway.design.build` writes their `@font-face` rules and `--font-display`. `--font-sans` and `--font-mono` are set in `app.css`'s `@theme`.
- Titles, section heads, the brand line and figures are weight 800; panel, empty-state and group titles are 700.
- `.ix-stat-value` and `.ix-step-num::before` set `tabular-nums`. Anything new that shows a live or column-aligned number in the display face must too.
- Everything reads `var(--font-mono)`; no rule names a system mono.
- **The fonts are built, not downloaded.** `design/telemetry/fonts/build.py` subsets all three from a pinned google/fonts commit to Google's latin set plus `→ ↓ ↑ ≈ ✓ ✕ ↷ ◌`. It copies the two glyphs JetBrains Mono lacks: `✓` from Source Code Pro and `↷` from IBM Plex Mono. The Google Fonts CSS API's subsets carry no `→`, so a file downloaded from it would drop the arrows again. See that directory's README.
- **Glyph gaps.** Outfit lacks `✕ ↷ ◌ ≈`, and Figtree lacks `✓ ✕ ↷ ◌ ≈`. Set status glyphs in mono, where all of them exist.

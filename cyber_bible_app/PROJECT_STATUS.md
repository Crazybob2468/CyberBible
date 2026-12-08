# Cyber Bible — Project Status & Roadmap

> **AI agents and new developers: start here.** This file contains the full project
> context, architecture decisions, current progress, and step-by-step roadmap.
> For the public-facing project overview, see the root [README.md](../README.md).
> For the complete design vision, see [docs/design-document.md](docs/design-document.md).
>
> **Step completion checklist:** After every step (1.1, 1.2, etc.), work through the
> full checklist defined in [../.github/copilot-instructions.md](../.github/copilot-instructions.md).
> Do not start the next step until all items are confirmed.

A free/libre and open source software (FLOSS) Bible study app built with Flutter & Dart.  
Licensed under **GPL 3.0**. Cross-platform: Android, iOS, Windows, macOS, Linux, and Web.

---

## Project Overview

Cyber Bible aims to be a high-quality, privacy-respecting Bible study app that can display and play any of the 1,535+ Bible translations available on [eBible.org](https://ebible.org). It prioritizes offline use, attractive text formatting, easy navigation, and support for every real-world Bible versification scheme and Unicode writing system.

**Key differentiators from existing apps:**
- Fully open source (GPL 3.0) — not just free-as-in-beer
- Privacy-first: no user tracking, personal data stays on user's device/cloud
- Supports any Bible versification (no force-fitting into a few schemes)
- Sources Bibles directly from eBible.org (USFX format)
- Cross-platform from a single Flutter codebase

## Tech Stack

| Component | Technology |
|-----------|-----------|
| Framework | Flutter (Dart) |
| Bible data format | USFX (XML) from eBible.org |
| Local storage | SQLite via `sqflite_common_ffi` with bundled FTS5 on native and WASM/IndexedDB on Web |
| Bible text display | USFX → HTML at runtime (via `flutter_widget_from_html` or WebView) |
| USFX parsing (build-time) | `package:xml` |
| State management | TBD (likely Provider or Riverpod) |
| Internationalization | Flutter l10n (ARB files) |
| Audio playback | TBD (for Phase 5) |

## Bible Data Pipeline

```
eBible.org
  └── usfx.xml + metadata.xml (per translation)
        └── Parse & index → SQLite database (one DB per Bible module)
              └── App reads SQLite → USFX rendered to HTML at runtime → displays in Flutter
```

Chapters are stored as raw USFX XML fragments in SQLite so the app can apply user
preferences (red letters, verse numbers, footnotes, section headings) dynamically
without re-downloading or re-processing. The entire reading experience works fully
offline — no network calls after the Bible module is downloaded.

The **World English Bible (WEB)** will be the first and default bundled translation.

## Project Structure (Planned)

```
cyber_bible_app/
├── docs/                     # Design documents and references
│   └── design-document.md    # Full design document (from original PDF)
├── lib/
│   ├── main.dart             # App entry point
│   ├── app.dart              # MaterialApp setup, routing, theme
│   ├── models/               # Data classes (Bible, Book, Chapter, Verse, Bookmark, etc.)
│   ├── services/             # Business logic (Bible parsing, DB access, search)
│   ├── screens/              # Full-page UI screens
│   ├── widgets/              # Reusable UI components
│   └── l10n/                 # Localization (ARB files for UI translations)
├── assets/
│   └── bibles/               # Bundled Bible data (WEB)
├── tools/                    # Offline scripts (USFX parser, DB builder, etc.)
├── test/                     # Unit and widget tests
├── android/                  # Android platform code
├── ios/                      # iOS platform code
├── windows/                  # Windows platform code
├── macos/                    # macOS platform code
├── linux/                    # Linux platform code
└── web/                      # Web platform code
```

## Current Status

**Phase 2 — Step 2.3 Search indexing (implementation complete; merge pending)**

Step 2.2 (Footnotes UI) was merged to `main` in PR #24. Step 2.3 is
implemented on the current branch and is marked complete in the roadmap to
reflect the state it will have when this change is merged into `main`.

Footnote markers are static, compact alphabetic superscripts (A, B, ... Z, AA)
in the scripture, distinct from verse numbers. The matching lettered note list
appears after the chapter text and identifies each note's source verse, avoiding
oversized inline hit areas and preserving natural paragraph flow. The rendered
scripture and its headings are exposed to accessibility services, with inline
note markers announced as "Footnote A" and so on. Reading units follow rendered
paragraphs and poetry lines rather than providing separate per-verse nodes.
Structurally identified
scripture references inside a note are separate, full-width buttons with at
least 48 dp height. Before
navigating, the reader confirms the referenced book, chapter, and exact verse
exist in the active translation; reference-like prose remains ordinary text.
Opening a target passage pushes a reading route so Back returns to the source.
General cross-reference UI and history remain out of scope.

Search retains the external-content `verses_fts` index for word-delimited
scripts and adds a contentless `verses_ngram_fts` index for supported scripts
that commonly omit spaces between words. The initial metadata labels cover
Han/Hani/Hans/Hant (including DBL's "Han (Simplified variant)" and "Han
(Traditional variant)"), Chinese variants, Japanese/Jpan, Thai, Lao/Laoo,
Khmer/Khmr, Myanmar/Mymr (including "Myanmar (Burmese)"), Burmese, and
Tibetan/Tibt. Bigram tokens come only from canonical verse plain text;
punctuation and whitespace split token runs, and notes, headings,
superscriptions, and cross-references remain excluded. Search query APIs,
ranking, UI, and the two-code-point minimum-length message remain Step 2.4
work; that UI must not fall back to a one-character full-table scan.
FTS5 is required on every platform, including databases that do not need a
bigram index; setup probes the active SQLite connection and displays a clear
error instead of launching with incomplete search support. Bigram phrase
encoding includes a separator token between searchable runs so matches cannot
cross punctuation or whitespace boundaries.
On Web, the existing home-screen loading and Retry flow shows the specific
FTS5 setup error if the later IndexedDB database open fails that probe.
The FTS5 diagnostic remains English, like the native startup error; translating
and reviewing it is deferred to the broader Phase 2 localization work in 2.8.
Review follow-up tests simulate missing FTS5 and unrelated SQLite errors,
verify migration stops before reading the schema, and exercise the home
screen's loading, error, and retry states, including keyboard retry at 200%
text scale. The focused tests also pass in Chrome.

The Bible schema is now version 3. Existing local databases build the new index
during migration before read-only access. The bundled WEB asset remains at
schema version 2, uses the Latin script, and contains 1,854 footnote records;
its normal open path upgrades it to version 3 with an empty bigram index.
No actual no-space-script module is bundled, and synthetic storage estimates
vary substantially with bigram repetition; measure a real module before broad
distribution.

The Phase 1.17 localization foundation is complete. Its searchable catalog contains
226 language codes; 185 modules are selectable and 41 incomplete, duplicated,
or otherwise unverified bundles remain pending. All 225 AOSP base-language
codes are represented, while regional/script variants remain future work. See
the [Phase 1.17 localization report](docs/phase-1.17-localization-report.md)
for decisions and detailed coverage.

For the three new Step 2.2 messages, 13 non-English selectable catalogs have
best-effort translations (Spanish, French, German, Italian, Portuguese, Arabic,
Chinese, Japanese, Korean, Russian, Dutch, Ukrainian, and Polish). These
translations need human review. The other 171 selectable catalogs and all 41
pending drafts currently use English for at least one of these messages; the
pending drafts are not selectable. The developer elected to defer further
translation to Step 2.8. Downloadable Bibles planned for a future phase can supply their
own native-language footnote text, but these three app interface messages still
need separate translation for complete UI coverage.

Validation: all 318 Flutter tests pass, `flutter analyze` and `dart analyze`
report no issues, and the Web build succeeds (with an existing Cupertino font
warning). An earlier version of the Step 2.3 IndexedDB migration integration
test passed using official Chrome for Testing and matching ChromeDriver
158.0.8127.88 on macOS ARM64. Regression tests cover footnote markers in Psalm-style headings,
ordinal alignment when headings are hidden, and heading notes after a verse
ends in both paragraph and verse-list modes. The prior browser accessibility
snapshot exposed neither scripture nor verse labels because the invisible verse
nodes had zero size. The reader now exposes the actual formatted text and
headings instead. Database-backed widget tests cover scripture and note
semantics, 200% text scaling on a 390-dp screen, reference target size,
keyboard activation, navigation, and return. Browser accessibility snapshots
expose Psalm 23's heading and poetry lines and Genesis 1's "Footnote A" marker.
On an Android 15 Pixel emulator, the updated app built and launched, and Android's
accessibility tree exposed Genesis 1 and "Footnote A" in reading order with
TalkBack enabled. TalkBack was subsequently disabled at the developer's request.
The developer confirmed that TalkBack reads Genesis 1's
inline marker and chapter-end heading and note, and that the Deuteronomy 33:16
reference button announces and opens Exodus 3. The developer reported an odd
readout after navigation; its exact cause is not yet established and should be
investigated in Step 2.8. Physical-device checks, VoiceOver checks, and a
broader accessibility audit remain outstanding; full accessibility compliance
is not yet confirmed. The prior browser-backed IndexedDB footnote migration
test passed using Chrome and ChromeDriver 158.0.8127.38 on macOS ARM64. The
earlier Step 2.3 migration test also passed in Chrome for Testing
158.0.8127.88 with its exactly matched ChromeDriver, exercising the persisted
IndexedDB migration and read-only reopen. See `docs/web-integration-testing.md`
for the repeatable browser-test command.

Review follow-up validation: the full Flutter suite passes (318 tests), both
Dart and Flutter analysis report no issues, and the Web build succeeds.
Bigram FTS regressions verify that punctuation- and whitespace-separated text
cannot match as a contiguous phrase. The Android 15/API 35 emulator's system
SQLite does not provide FTS5 (`no such module: fts5`), confirming that relying
on the OS library would block setup on this device. Native setup now uses the
app-bundled `sqflite_common_ffi` SQLite engine; the Android integration test
passes using that factory and covers the schema-v2-to-v3 migration plus
punctuation/whitespace boundary matching. The updated browser test adds the
same punctuation-boundary regression but could not be rerun in this
environment because a ChromeDriver matching installed Chrome 158.0.8127.38
was not available. After the latest error-handling changes, a Flutter Web
debug run reached the home screen in a browser. The error-state widget tests
cover keyboard retry and 200% text scaling; a screen-reader check of that
error state remains outstanding, alongside the broader accessibility audit.

The rest of this status document retains the previous step-by-step completion
history and the development roadmap so prior implementation context remains
available.

Step 1.16 ✅ COMPLETE. The session after Step 1.16 resolved four user-reported issues and completed the paragraph-mode rendering overhaul across multiple sessions.

### Issues resolved

1. **Gear icon on home screen was unreachable** — The `Positioned` gear icon was Stack child #4, but the full-screen `SingleChildScrollView` was child #5. In Flutter Stacks, later children paint (and receive events) on top, so the scroll view swallowed every tap. Fixed by moving the gear icon's `Positioned` widget to the *last* child in the Stack.

2. **Paragraph mode and verse-list mode looked identical (ROOT CAUSE fixed)** — Root cause: `flutter_widget_from_html_core`'s `customWidgetBuilder` unconditionally calls `tree.prepareFor(StyleType.block)`, making every returned widget a block-level element regardless of CSS. Any inline marker (`<span data-cbv>`) inside a `<p>` therefore forced an implicit paragraph close, putting every verse on its own line. **Fix**: The renderer now emits `<div data-cbv="N">` block markers as siblings *before* each `<p>` (never inside it). The `_proseBlock` helper orchestrates this: in paragraph mode it emits one marker + one `<p>` per USFX paragraph (multi-verse flow); in verse-list mode it calls `_splitByVerse` to emit one marker + one `<p>` per verse. `_renderInlineChildren` no longer has a `breakBeforeVerse` parameter. `customWidgetBuilder` and `customStylesBuilder` in `reading_screen.dart` now match `div` with `data-cbv`.

3. **Only light customizable themes existed** — Added three dark-base customizable themes: Night Sky (`0xFF1A2232`, sky-blue accent), Dark Forest (`0xFF0C1E10`, gold accent), and Charcoal (`0xFF1C1E24`, warm-gold accent). Added `isDarkBase` getter to `AppThemeDefinition`. Added `_customizableDark` builder in `AppThemeBuilder`.

4. **All set theme reading backgrounds looked near-identical** — Updated each of the 6 set-theme `scaffoldBackgroundColor` to be distinctively colored: Forest Cathedral → `0xFF092410`, Midnight Ocean → `0xFF060E28`, Desert Sunrise → `0xFF1C1004`, Royal Amethyst → `0xFF120038`, Crimson Covenant → `0xFF1A0408`, Aurora → `0xFF050F22`.

### Files changed in this combined session

- **`lib/screens/home_screen.dart`** — Gear icon `Positioned` moved to last Stack child.
- **`lib/utils/usfx_renderer.dart`** — Major rewrite: new helpers `_firstVerseId`, `_splitByVerse`, `_proseBlock`; `_renderParagraph` uses `_proseBlock` throughout; `_renderInlineChildren` has no `breakBeforeVerse` param; `_renderInline` case `'v'` emits only the `<sup>` number (no inline marker).
- **`lib/screens/reading_screen.dart`** — `customWidgetBuilder` now handles `<div data-cbv="N">`; `customStylesBuilder` zeroes out height/margin/padding on those divs; file comment updated.
- **`lib/models/app_theme_definition.dart`** — `isDarkBase` getter; 3 new dark customizable theme constants; `_customizableDark` builder; all 6 set-theme scaffold backgrounds made more distinctive.
- **`lib/services/settings_service.dart`** — `_defaultAccentColors` + `_customizableThemeIds` extended with `night_sky`, `dark_forest`, `charcoal`.
- **`test/utils/usfx_renderer_test.dart`** — Updated marker test to check `<div data-cbv>` before `<p>`; updated cross-paragraph highlight count test; updated `<p>` style tests to reflect styled output.

### Key architectural fact (for future agents)
`customWidgetBuilder` in `flutter_widget_from_html_core` ALWAYS creates `WidgetBit.block()` — no CSS override is possible. The only correct approach for verse-position markers is `<div data-cbv="N">` placed as a **block sibling before** each `<p>`, never inside one.

### Key numbers
- **Step 1.16 validation:** 273 tests passed and `flutter analyze` reported no issues.

Step 1.17 localization foundation is complete. Remaining localization follow-up
is tracked in the report above. Phase 2, Step 2.1 (footnotes data layer) is
complete. Step 2.2's
chapter-end footnotes are implemented and the IndexedDB regression passes;
its remaining accessibility checks are recorded above and broader polish is
scheduled for Step 2.8. Step 2.2 is merged. Step 2.3 indexing is implemented
on the current branch; after its Web migration test passes and the change is
merged into `main`, proceed to Step 2.4 (search query API and UI).

---

**Step 1.16.5 ✅ COMPLETE — Verse-jump accuracy fix + icon-first UI + OS language**

This step addresses an off-by-verse bug reported by a field tester, establishes an icon-first UI design principle, and lays the groundwork for runtime OS locale detection ahead of the full internationalization work in Step 1.17.

### Implementation progress (current)

- Verse jump/current-verse tracking in `reading_screen.dart` is now stable in field validation, including bookmark deep-link jumps and larger-font scenarios.
- Temporary debug instrumentation used during field triage has been fully removed.
- Icon-first controls are now implemented on high-traffic surfaces:
  - `settings_screen.dart`: verse-format segmented control converted to icon-first with tooltips.
  - `theme_selection_screen.dart`: brightness segmented control converted to icon-first with tooltips and selected-mode caption.
  - `book_selection_screen.dart`: book order tabs converted to icon-only tabs with `Tooltip` + `Semantics`.
  - `reading_screen.dart`: quick-nav controls tightened to icon-first labels, with explicit tooltip and semantics metadata.
  - `reading_screen.dart`: book/chapter quick-nav sheet order tabs (traditional/alphabetical) converted to icon-only tabs with `Tooltip` + `Semantics`.
  - `bookmarks_screen.dart`: sort toggle converted to icon-first control with tooltip and semantics label.
- New regression coverage added: `test/screens/icon_first_controls_test.dart` validates icon-first controls and accessibility metadata: book-selection tab tooltips + semantics labels, settings verse-format icon options + segment tooltips, and theme accent-sheet brightness icon options + segment tooltips.
- Validation after these updates: `flutter analyze` reported no issues and `flutter test` passed all **245 tests**.

### Bug fix: Verse navigation lands on wrong verse

**Reported device:** Google Pixel 10, Android 16 (security update May 5, 2026).

**Steps to reproduce:**
1. Select Matthew → Chapter 20 → tap verse 11 in the quick-nav → lands on verse 13.
2. Select John → Chapter 3 → tap verse 16 → lands on John 3:1 (top of chapter).
3. Acts 14:21 navigates correctly — the bug is inconsistent.

**Root cause hypothesis:** `_collectVerseMarkerOffsets()` accumulates `<div data-cbv="N">` render-object positions asynchronously as `HtmlWidget` lays out. If the user triggers a verse jump before all markers have been committed, or if a theme/settings rebuild clears markers mid-animation, `_jumpToVerse()` finds a partial or stale `_verseMarkerOffsets` map and scrolls to the nearest available offset (which may be the wrong verse). The "falls back to verse 1" symptom suggests the map is sometimes empty at jump time.

**Fix plan:**
- In `reading_screen.dart` → `_jumpToVerse()`: add a guard that checks whether the target verse ID exists in `_verseMarkerOffsets`. If not, wait for one additional post-frame callback to allow layout to settle, then retry (up to a small maximum). Log a `debugPrint` when a retry fires so the fix can be confirmed on device.
- Ensure a `_rebuildHtml()` call (from theme or settings change) resets `_verseMarkerOffsets` and replays any pending jump target after the next collection cycle completes.
- Add tests or a detailed code comment with a test plan for the retry logic.

### Design principle: Icon-first UI

Based on early tester feedback, the UI should minimize text labels in favour of internationally understood icons wherever meaning is clear. Text labels should still be used when an icon alone would be ambiguous, or when a label significantly aids discoverability.

**Benefits:**
- Reduces the number of strings that need translation (directly reduces localization effort across ~100+ target languages).
- Makes the app immediately usable for speakers of any language without waiting for their UI language module to be downloaded.
- Produces a cleaner, less cluttered visual design.

**Accessibility requirement:** Every icon-only interactive control MUST have a `tooltip:` parameter or `Semantics(label: …)` wrapper so screen readers and hover text can explain the control. The gear icon already complies; verify all other controls added in this step.

**Audit scope:** Review all existing screens (home, book selection, chapter selection, reading, settings, theme selection, bookmarks) and replace any text-only controls with icons where the action is internationally clear. Implement the highest-impact substitutions.

### Architecture decision: OS default language detection

**Decision:** The default Cyber Bible UI language is the OS locale, not hardcoded English.

**Implementation in this step (foundation only — full ARB extraction is Step 1.17):**
- At app startup, read the device locale via `WidgetsBinding.instance.platformDispatcher.locale` (available before a `BuildContext` exists) or `Localizations.localeOf(context)` after MaterialApp initializes.
- If a UI language module matching the device locale is available, use it; otherwise fall back to English.
- English ARB files are compiled in at build time and serve as the permanent fallback.
- This step records the architectural decision and ensures `MaterialApp` is configured for locale-driven string resolution so Step 1.17 does not require restructuring the app.

**Language module architecture (future — Phase 3 implementation):**
- Target approximately the 100+ languages supported by the Android OS.
- UI language modules for non-English locales are downloadable on demand (not compiled into the APK) to keep initial install size manageable.
- Module pairing strategy: a UI language module can be bundled or suggested alongside a Bible translation in the same language, or alongside the appropriate language of wider communication for the region.
- On first launch, if the OS locale is not English, the app offers to download (or auto-begins downloading) the matching UI language module.
- Audio Bible caching (Phase 5 planning note): audio follows the same philosophy — chapter-by-chapter downloads with cache management that can offload stored chapters when device storage is low.

---

**Previous: Step 1.16 ✅ COMPLETE — Settings Screen + Theme Selection**

Step 1.16 ✅ COMPLETE. Built the full user preferences system: a persistent `SettingsService`, an 11-theme catalog with hand-crafted set themes, a settings screen, and an ornate theme-selection screen featuring custom-painted preview cards.

### What was built

- **`pubspec.yaml`** (updated) — Added `shared_preferences: ^2.5.3` and `flex_color_picker: ^3.5.1`.
- **`lib/services/settings_service.dart`** (new) — Singleton `ChangeNotifier` backed by `SharedPreferences`. Exposes 8 settings: `selectedThemeId`, `accentColor(themeId)`, `themeMode`, `fontSizePx` (12–28, clamped), `showVerseNumbers`, `showSectionHeadings`, `wordsOfChristRed`, `paragraphMode`. `@visibleForTesting resetForTesting()` allows unit tests to reinitialise without a real device.
- **`lib/models/app_theme_definition.dart`** (new) — `AppThemeDefinition`, `AppThemeCatalog` (11 themes: 5 customisable + 6 set), and `AppThemeBuilder` (static helpers: `buildLight`, `buildDark`, `resolveFromSettings`). Each of the 6 set themes (`forestCathedral`, `midnightOcean`, `desertSunrise`, `royalAmethyst`, `crimsonCovenant`, `aurora`) has a fully hand-crafted `ColorScheme` + `ThemeData`.
- **`lib/app.dart`** (updated) — `StatelessWidget` → `StatefulWidget`; listens to `SettingsService` and passes live `ThemeData` to `MaterialApp`.
- **`lib/main.dart`** (updated) — Calls `await SettingsService.ensureLoaded()` before `runApp`.
- **`lib/utils/usfx_renderer.dart`** (updated) — `renderChapterToHtml` gains 4 new named parameters: `wjColorCss`, `showSectionHeadings`, `showVerseNumbers`, `paragraphMode` (default `true`). Paragraph mode renders prose `<p>` as `<p style="margin:0;text-indent:1.5em;">`.
- **`lib/screens/reading_screen.dart`** (updated) — Listens to `SettingsService`; `_rebuildHtml` reads all 5 rendering settings; gear icon added to `SliverAppBar.actions`.
- **`lib/screens/settings_screen.dart`** (new) — Font-size slider (with live preview sentence), verse-format segmented button (Paragraph / Verse-List), Words of Christ switch, Section Headings switch, Verse Numbers switch, and a Theme tile that navigates to `AppRoutes.themeSelection`.
- **`lib/screens/theme_selection_screen.dart`** (new) — Horizontally scrollable rows of theme cards. Customisable cards show base colour + accent swatch; Set theme cards are custom-painted (`CustomPainter`). Forest Cathedral card mirrors home-screen brand filigree/gold ornaments. Tapping a customisable card opens `_AccentPickerSheet` with 8 curated swatches + `flex_color_picker` custom wheel + L/D/S toggle (classic_white only).
- **`lib/app_routes.dart`** (updated) — Added `AppRoutes.settings` (`'/settings'`) and `AppRoutes.themeSelection` (`'/theme'`).
- **`lib/routes.dart`** (updated) — Route cases for `settings` and `themeSelection`.
- **`lib/screens/home_screen.dart`** (updated) — Gear `IconButton` overlay added to `_buildReadyState` Stack (top-right, cream-gold colour to match home screen palette).
- **`test/services/settings_service_test.dart`** (new) — 31 unit tests: defaults, all 8 setters (persist + notify), accent-per-theme isolation, font-size clamping, `ensureLoaded` idempotency, persistence round-trip.
- **`test/utils/usfx_renderer_test.dart`** (updated) — 3 existing tests updated to pass `paragraphMode: false` where they expected plain `<p>` output (verse-list mode).

### Key numbers
- **240 tests passing** (209 pre-existing + 31 new Step 1.16 + some merged/updated).
- `dart analyze` → No issues.

### PR self-review fixes applied
- `settings_screen.dart` `_ThemeNavigationTile` — replaced manual string-split/title-case with canonical `AppThemeCatalog.byId(themeId).name`; added `app_theme_definition.dart` import.
- `theme_selection_screen.dart` `_AccentPickerSheet` — wrapped inner `Column` in `SingleChildScrollView` to prevent overflow on small screens when the brightness toggle is also displayed.
- `theme_selection_screen.dart` — all three tappable circle widgets (`_ThemeCard`, `_SwatchButton`, `_CustomPickerButton`) migrated from `GestureDetector` to `InkWell` (keyboard Tab/Enter operability + ripple feedback).
- `theme_selection_screen.dart` — `_SwatchButton` and `_CustomPickerButton` visual circles wrapped in `SizedBox(width:48, height:48)` to meet the 48 dp Material tap-target minimum.

### Accessibility checklist
- All new `IconButton`s have `tooltip:` (accessible label for screen readers).
- `_SwatchButton` uses `Semantics(label: ..., button: true, selected: isSelected)`.
- `SegmentedButton` targets have `minimumSize: Size(0, 48)` (≥ 48 dp tap targets).
- `Slider` wrapped in `Semantics` with label, value, hint.
- Theme cards: full card described via `Semantics(label: ..., button: true, selected: ...)`.
- Gear icon on home screen: `Semantics(label: 'Settings', button: true)` wrapper.

---

**Previous: Step 1.15 ✅ COMPLETE — Bookmarks UI**

Step 1.15 ✅ COMPLETE. Built the full Bookmarks UI on top of the Step 1.14 data layer: an Add Bookmark sheet in the reading screen, an inline bookmark glyph indicator in rendered chapter HTML, a card-based Bookmarks list tab in the book-selection screen, and verse-level deep navigation from bookmarks back to the reading screen.

- **`lib/models/bookmark.dart`** (updated) — Added optional `notes` (free-text annotation) field. `copyWith`, `toMap`, `fromMap` all updated. `reference` getter now returns `"GEN 1"` (no colon) for chapter-level bookmarks (`verse = ''`).
- **`lib/services/user_data_service.dart`** (updated) — Schema bumped to **v2**; migration adds `notes TEXT` column to existing `user_data.db` installations. New `getBookmarkedVerses(bookCode, chapter) → Future<Set<String>>` method returns all verse IDs with bookmarks in a chapter (empty string `''` included for chapter-level bookmarks).
- **`lib/utils/usfx_renderer.dart`** (updated) — `renderChapterToHtml` now accepts `Set<String> bookmarkedVerses = const {}`. For each bookmarked verse a small 🔖 glyph (styled to match `verseNumColorCss`) is injected after the superscript verse number. Chapter-level bookmarks (`''` in the set) render the glyph on verse 1 as a stand-in for the whole chapter.
- **`lib/screens/bookmarks_screen.dart`** (new) — `BookmarksTab` widget embedded in the book-selection screen's third tab. Card-based list with filter chips (All / label chips / Unlabeled), sort toggle (recent-first ↔ canonical order), and confirmation-dialog delete. Tapping a card navigates to the reading screen at the exact chapter and verse via `ReadingArgs.initialVerse`.
- **`lib/screens/book_selection_screen.dart`** (updated) — `TabController` expanded from 2 → 3 tabs; "Bookmarks" tab added with `const BookmarksTab()`.
- **`lib/screens/reading_screen.dart`** (updated):
  - `Set<String> _bookmarkedVerses` state field loaded alongside `_loadChapter`.
  - `bookmarkedVerses: _bookmarkedVerses` passed to `renderChapterToHtml`.
  - Bookmark `IconButton` (`Icons.bookmark_add_rounded`) added to `SliverAppBar.actions`.
  - `_openAddBookmarkSheet()` method shows `AddBookmarkSheet` as `showModalBottomSheet`.
  - `AddBookmarkSheet` class (new, in same file) — bottom sheet with verse selector (reuses `_VerseListPickerSheet`), label field, notes field, Cancel/Save buttons.
  - `widget.initialVerse` constructor parameter added; used to jump to a specific verse after chapter loads.
- **`lib/app_routes.dart`** (updated) — `ReadingArgs` gains optional `String? initialVerse` field; `routes.dart` passes it through to `ReadingScreen`.

### Schema (`user_data.db`)

| Version | Change | When |
|---------|--------|------|
| v1 | Initial schema (Step 1.14) | Fresh installs up to Step 1.14 |
| v2 | `ALTER TABLE bookmarks ADD COLUMN notes TEXT` | Upgrade for v1 installs; included in fresh installs from Step 1.15 |

### Key numbers
- **209 tests passing** (200 pre-existing + 9 new Step 1.15 tests).
- New tests cover: `notes` round-trip (model + DB), `copyWith(notes:)`, chapter-level `reference` getter (`verse = ''`), `getBookmarkedVerses` pre-open guard, empty-chapter result, multi-verse result, chapter-level bookmark in result, deduplication.
- `flutter analyze` → No issues.

### Accessibility checklist
- Bookmark card: full card content announced as a single `Semantics` node with a descriptive concatenated label; delete icon has `excludeSemantics: true` inside the card's `Semantics` wrapper but has its own `Semantics(label: 'Delete bookmark …')` node so the action is still reachable.
- Filter chips: `materialTapTargetSize: MaterialTapTargetSize.padded` ensures ≥ 48 dp tap targets.
- Sort toggle: `Semantics(label: 'Sort order: … Tap to toggle.')` announced for screen readers.
- `AddBookmarkSheet` action buttons: `Semantics(label: '…', button: true)` on Cancel and Save.
- Bookmark AppBar icon: `tooltip: 'Add bookmark'` provides the accessible label.

At the time of this Step 1.15 status entry, Step 1.17 — Internationalization
setup — was the next planned step.

---

**Previous: Step 1.14 ✅ COMPLETE — Bookmarks data layer**



### What was built

- **`lib/models/bookmark.dart`** — Immutable `Bookmark` data class with 9 fields plus `fromMap` / `toMap` / `copyWith` methods and a `reference` convenience getter. `BookmarkSortOrder` enum (`recentFirst` / `canonicalOrder`) in the same file.
- **`lib/models/models.dart`** — Added `export 'bookmark.dart'` to the barrel export.
- **`lib/services/user_data_service.dart`** — Static singleton service. Opens / creates `user_data.db` using the same concurrent-safe `ensureOpen()` / `_openFuture ??=` pattern as `BibleService`. Uses conditional import to handle web vs. native. Public API: `addBookmark`, `removeBookmark`, `getBookmarks`, `isBookmarked`. `@visibleForTesting` hooks (`testDbPath`, `closeForTesting`) allow real CRUD tests without platform plugins.
- **`lib/services/user_data_service_io.dart`** — Native stub: `platformSetupUserDatabaseFactory()` is a no-op because sqflite uses its native factory by default.
- **`lib/services/user_data_service_web.dart`** — Web implementation: sets `databaseFactory = databaseFactoryFfiWebNoWebWorker` (same factory as BibleService; idempotent if set twice).
- **`pubspec.yaml`** — Added `sqflite_common_ffi: ^2.3.4` to `dev_dependencies` for in-memory SQLite in unit tests.
- **`test/services/user_data_service_test.dart`** — 31 tests covering pre-open guards, `Bookmark` model (round-trip, nullable fields, sort enum, `copyWith`, `reference`, equality), and full CRUD (add, remove, both sort orders, `isBookmarked`, edge cases including string verse IDs like `"1a"` and null optional fields).

### Schema (`user_data.db`, version 1)

```sql
CREATE TABLE bookmarks (
  id              INTEGER PRIMARY KEY AUTOINCREMENT,
  book_code       TEXT    NOT NULL,
  book_sort_order INTEGER NOT NULL,   -- denormalised for canonical-order queries
  chapter         INTEGER NOT NULL,
  verse           TEXT    NOT NULL,   -- string to handle "1a", "1-2", etc.
  verse_end       TEXT,               -- nullable; reserved for Phase 8 ranges
  verse_text      TEXT,               -- plain-text snapshot for list preview
  label           TEXT,               -- optional user-written title
  created_at      INTEGER NOT NULL    -- Unix milliseconds
);
CREATE INDEX idx_bm_created   ON bookmarks(created_at DESC);
CREATE INDEX idx_bm_canonical ON bookmarks(book_sort_order ASC, chapter ASC);
```

### Key numbers
- Validation: `flutter analyze` → No issues. `flutter test` → **200 passed** (168 pre-existing + 32 new).

### PR review fixes (PR #17)
- **Verse numeric sort bug fixed** (`user_data_service.dart`): `canonicalOrder` ORDER BY changed from `verse ASC` (lexicographic) to `CAST(verse AS INTEGER) ASC, verse ASC` (numeric primary, text tiebreaker). Plain `TEXT` sort placed `"10"` before `"2"`. New regression test added.
- **`Bookmark.==` edge case documented** (`bookmark.dart`): two unsaved bookmarks (`id == null`) at the same location compare equal; doc comment now warns callers building a `Set<Bookmark>` of pending inserts.

Next: Step 1.15 — Bookmarks UI. Add a bookmark icon to the reading screen and a Bookmarks list screen accessible from the nav drawer.

---

**Previous: Maintenance update (post-Step 1.12 QA polish round 4) — USFM style coverage hardened**

A comprehensive USFM style audit confirmed the WEB Bible's element set is fully covered. To support the full eBible.org catalogue (1,535+ translations) without silent content loss, the renderer has been expanded with all remaining USFM/USFX styles documented in the USFM specification.

Changes in this pass:
- **`lib/utils/usfx_renderer.dart` — 30+ new style cases added**:
  - *Block elements*: `<tr>` table rows (new `_renderTableRow()` helper renders cells as inline spans with en-space separators; full `<table>` layout deferred to Phase 2); `<ms>` major section heading as a standalone element; `<mr>` major section range reference; `<sr>` section cross-reference range.
  - *Poetry variants*: `qc` centred line; `qr` right-aligned line; `qa` acrostic heading (italic, centred, heading colour); `qm1`/`qm2` margin poetry lines (already handled via level-based indent default path).
  - *Paragraph variants*: `pr` right-aligned; `ph1`/`ph2` hanging-indent (CSS `margin` + `text-indent`); `sig` italic epistle signature; `lit` right-aligned italic liturgical note (text-only extraction).
  - *Introduction paragraph styles*: `ib` blank-line spacer; `is1`/`is2` section heading; `imt1`/`imt2` main title; all other `i`-prefixed styles (`ip`, `im`, `ipi`, `io`, etc.) fall through to plain paragraph.
  - *Semantic division*: `sd1`–`sd4` produce increasing-size top-margin spacers.
  - *Inline styles*: `qt` OT quotation (italic); `tl` transliteration (italic); `sls` secondary-language source (italic); `ord` ordinal suffix (superscript); `wh`/`wg`/`wa` language-specific word wrappers (transparent); `bk` book title reference (transparent); `pn`/`png` proper name wrappers (transparent); `cp` published chapter marker (suppressed).
  - Updated doc-comment coverage table to document every style.
- **`test/utils/usfx_renderer_test.dart` — 31 new tests added** (81 renderer-specific tests, 151 total):
  - `qc`, `qr`, `qa`, `qm1` poetry variants.
  - `tr`/`th`/`tc`/`tcr` table rows, including empty row edge-case.
  - `ms`, `mr`, `sr` block headings.
  - `pr`, `ph1`, `sig`, `lit` paragraph variants.
  - `ib`, `is1`, `imt1`, `ip` introduction styles.
  - `sd1`, `sd2` semantic division spacers.
  - `qt`, `tl`, `sls`, `ord` inline character styles.
  - `wh`, `wg`, `wa`, `bk`, `pn`, `png` transparent pass-throughs.
  - `cp` suppression.

Validation:
- `dart analyze lib/utils/usfx_renderer.dart` → No issues.
- `flutter test` → **151 passed** (up from 120 before this session).

PR review follow-up (PR #15, Copilot comments):
- **iOS project build settings corrected** (`ios/Runner.xcodeproj/project.pbxproj`):
  - Fixed `ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS` values in Debug and Release from `AppIcon` to `YES` (boolean expected by Xcode).
- **USFX table-row rendering hardened** (`lib/utils/usfx_renderer.dart`):
  - Kept existing right-cell float behavior for `<thr>`/`<tcr>` but added `overflow:auto` to row paragraph wrappers to establish a block formatting context and prevent float leakage into subsequent paragraphs.
- **Renderer doc-comment coverage table synced to implementation** (`lib/utils/usfx_renderer.dart`):
  - Updated style-family wording from narrow examples (`pi1|pi2`, `li1|li2`, `ms1`) to generalized families (`piN`, `liN`, `msN`) and normalized the standalone `<ms>` entry.
- **Windows metadata placeholders replaced** (`windows/runner/Runner.rc`):
  - Updated `CompanyName` to `Cyber Bible Contributors`.
  - Updated `LegalCopyright` to `Copyright (C) 2026 Cyber Bible Contributors. Licensed under GPL-3.0.`

Validation after PR review follow-up fixes:
- `flutter analyze` → No issues.
- `flutter test` → **151 passed**.

Second PR review follow-up (PR #15, Copilot comments):
- **Traditional quick-nav auto-scroll stabilized for off-screen books** (`lib/screens/reading_screen.dart`):
  - Final behavior now uses fixed Traditional-tab row/header extents plus deterministic offset targeting, ensuring current-book auto-scroll works even when destination rows are not mounted yet.
  - Section headers and rows are height-constrained to keep index-to-offset math consistent under normal device scaling.
- **Android adaptive icon foreground reference finalized** (`android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`):
  - `@drawable/ic_launcher_foreground` reference retained (foreground assets exist in density-specific `drawable-*` folders); local `flutter build apk --debug` validates resource resolution.
- **Renderer docs/perf polish** (`lib/utils/usfx_renderer.dart`):
  - Updated poetry coverage wording from `q1|q2|q3` to generalized `qN`/`qmN` families.
  - Replaced per-call `_styleLevel` regex construction with a cached top-level `RegExp` to avoid repeated allocations in hot render paths.
- **Additional renderer perf cleanup** (`lib/utils/usfx_renderer.dart`):
  - `_renderParagraph()` now computes `_renderInlineChildren(el)` lazily to avoid redundant inline rendering for text-only style branches.
- **iOS AppIcon asset catalog JSON reformatted** (`ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json`):
  - Restored standard multi-line formatting for review/merge readability.
- **Verse quick-nav intermittent Android reset mitigation** (`lib/screens/reading_screen.dart`):
  - Highlight-triggered HTML rebuilds now preserve current scroll offset across async layout-settle frames, reducing sporadic jump-to-top behavior after manual verse jumps.
- **Home screen cleanup** (`lib/screens/home_screen.dart`):
  - Removed trailing whitespace noted in PR review.

Validation after second PR review follow-up fixes:
- `flutter analyze` → No issues.
- `flutter test` → **151 passed**.
- `flutter build apk --debug` → Build succeeded.

---

**Previous maintenance update (post-Step 1.12): quick-nav scroll fix + renderer hardening + app branding polish**

Completed a cross-cutting maintenance pass before Step 1.13 to address real-device QA findings and reduce future translation-onboarding risk.

Maintenance changes completed:
- **Quick-nav traditional tab overscroll fixed** (`lib/screens/reading_screen.dart`):
  - Replaced estimated fixed-row scroll math with key-based `Scrollable.ensureVisible(...)` for the current highlighted book in the Traditional tab.
  - Root cause: Traditional tab rows are variable height (section headers + `ListTile` metrics), so index × constant row-height could overshoot on tablets/phones.
  - Alphabetical tab logic unchanged (it uses fixed `itemExtent`, so index-to-offset remains deterministic).
- **USFX renderer support expanded now (not deferred)** (`lib/utils/usfx_renderer.dart`):
  - Added broader USFM-derived paragraph style handling: `liN`, `mtN/mteN`, `cl`, `cd`, `r`, `sp`, `pc`, `pmc`, `pmr`.
  - Generalised poetry indentation to support deeper levels (`q4+`) via parsed style/level rather than hard-capping at `q3`.
  - Added additional inline character-style support: `<it>`, `<em>`, `<bd>`, `<bdit>`, `<sc>`, `<sup>`.
  - Kept existing behavior for already-supported WEB styles/tags unchanged.
- **Renderer tests expanded** (`test/utils/usfx_renderer_test.dart`):
  - Added 10 focused tests for new paragraph/title/label/reference styles, deeper poetry levels, and newly supported inline character styles.
- **App naming and icon branding updated**:
  - Visible app name changed to **Cyber Bible** on key platform metadata surfaces (Android launcher label, iOS display name/name, web title/manifest, Windows/Linux window/product strings).
  - Added single-source launcher icon pipeline using `flutter_launcher_icons` and generated new green/gold Bible-themed icons from `assets/branding/cyber_bible_icon.png`.
- **Follow-up QA polish (physical-device feedback):**
  - Traditional quick-nav current-book auto-scroll now retries `Scrollable.ensureVisible(...)` across multiple frames when row contexts are not mounted on the first callback, fixing first-open cases that stayed at Old Testament start.
  - Home landing screen now uses the branded app icon asset (`assets/branding/cyber_bible_icon.png`) instead of a generic Material book glyph.
  - Icon artwork revised to reduce perspective ambiguity and use a clearer Christian-cross treatment on the right/front cover.

**Follow-up QA polish round 2 (physical-device + branding feedback):**
- **Traditional quick-nav scroll path hardened further** (`lib/screens/reading_screen.dart`):
  - Replaced nested-scrollable `ensureVisible` targeting with explicit offset calculation against the Traditional list viewport + its own `ScrollController`, avoiding no-op behavior in the bottom-sheet/tab hierarchy.
  - Added frame retries while waiting for row/list render objects to mount before computing offsets.
- **Alphabetical quick-nav animation softened** (`lib/screens/reading_screen.dart`):
  - Increased animation duration and switched to a smoother easing curve to reduce jarring perceived speed.
- **Landing screen visual rework** (`lib/screens/home_screen.dart`):
  - Replaced the circular badge treatment with a framed icon presentation and added a subtle gold-leaf style decorative overlay for a more traditional/elegant feel in the existing green/gold palette.
- **Icon revision round 2** (`assets/branding/cyber_bible_icon.png` + generated launcher assets):
  - Removed left-cover internal lines.
  - Removed the inner rectangular cross frame to preserve open-book perspective.
  - Strengthened cross silhouette and thickened outer gold frame to remain visually present on rounded icon masks.

**Follow-up QA polish round 3 (ongoing physical-device validation):**
- **Traditional quick-nav debug instrumentation + reveal-path update** (`lib/screens/reading_screen.dart`):
  - Added debug-only quick-nav scroll logs to surface attempts, current offset, reveal offset, and target offset during physical-device testing.
  - Switched Traditional current-book scrolling to viewport-based `getOffsetToReveal(...)` targeting to avoid nested-scrollable ambiguity.
- **Landing page redesign pass** (`lib/screens/home_screen.dart`):
  - Replaced the rounded-square icon container with an unframed icon presentation and ornamental flourishes.
  - Increased vertical spacing between icon and title/content for a calmer hero composition.
  - Added side filigree swirl decorations via custom painter while retaining the green/gold palette.

Maintenance validation:
- `flutter analyze lib/ test/ tools/` → No issues.
- `flutter test` → 120 passed.
- `test/utils/usfx_renderer_test.dart` (focused run) → 50 passed.

**Phase 1 — Step 1.12 Complete: Verse navigation + sticky quick nav**

Step 1.12 ✅ COMPLETE. Added exact verse navigation in `ReadingScreen` with always-visible sticky quick-nav controls.

Step 1.12 implementation:
- **Sticky dual quick-nav controls**: Added a persistent app-bar quick-nav row that stays visible in both expanded and collapsed header states:
  - Book/chapter quick nav button (always available)
  - Verse quick nav button showing the live current top verse (always available)
- **Book/chapter quick nav flow (2-step)**: Added a modal bottom sheet flow that starts at book selection every time, with the current book auto-scrolled into view and highlighted. Tapping any book (including the current one) moves to chapter selection; selecting a chapter pushes a new `/read` route.
- **Adaptive verse picker UI**:
  - Mobile/touch-centric layouts: wheel picker (`ListWheelScrollView`)
  - Web/desktop ergonomics: list picker with verse preview text
- **Exact top-verse tracking (no approximation)**:
  - `usfx_renderer.dart` now injects an internal marker tag before every verse number: `<cb-verse-marker data-verse="N"></cb-verse-marker>`
  - `ReadingScreen` maps those markers to keyed zero-sized widgets via `HtmlWidget.customWidgetBuilder`
  - After layout, marker render positions are converted to absolute scroll offsets
  - On every scroll event, the header verse label updates to the exact verse at the top of the viewport using those offsets
- **Smooth jump-to-verse animation**: Manual verse selections animate with a smooth curve/duration using `ScrollController.animateTo`.
- **Nearest-verse fallback**: If a selected verse marker is unavailable, navigation resolves to the nearest available verse by canonical order.
- **Temporary visual orientation highlight**: Added optional renderer support for a temporary inline highlight on the destination verse content (`highlightedVerseId` + `highlightedVerseBackgroundCss`) after jump. Highlighting applies at whole-verse level across all rendered blocks, not only the verse-number superscript.
- **Explicit a11y announcement**: Verse jumps now trigger an explicit screen-reader announcement (`SemanticsService.sendAnnouncement`) like “Moved to John 3:16”.
- **Browser history behavior**: Manual verse jumps write route information entries on web (`SystemNavigator.routeInformationUpdated(..., replace:false)`), preserving back/forward navigation history for reading trails.
- **Post-QA polish fixes (pre-PR)**:
  - Fixed expanded-header title overlap/cutoff by increasing expanded header height and reserving bottom space for the sticky quick-nav bar.
  - Stabilized live top-verse tracking after manual verse jumps by merging partial marker snapshots during async HtmlWidget layout instead of replacing the entire marker-offset map.
  - Restored book quick-nav tabs in the bottom sheet (`Traditional` / `Alphabetical`).
  - Traditional quick-nav ordering is now explicit `Old Testament` → `New Testament` → `Deuterocanon / Apocrypha`, independent of DB row order.
  - Replaced per-row testament subtitle text in quick-nav with section headers in the Traditional tab.
- **Post-QA regression fixes (manual QA validation pass 1 & 2)**:
  - Fixed verse tracker showing verse 1 after manual quick-nav selection: `_collectVerseMarkerOffsets()` now preserves and merges partial marker snapshots during async `HtmlWidget` layout, while `_syncTopVerseFromScroll()` continues to run on each pass with the best available offsets. `_syncTopVerseFromScroll()` also now prefers the first verse below viewport top (or current cached top verse) before falling back to verse 1, preventing transient snaps during highlight-triggered rebuilds.
  - Fixed alphabetical quick-nav tab not auto-scrolling to current book: retained `_tabController.addListener(_onBookTabChanged)` and kept controller-based alphabetical scrolling with `ScrollController.animateTo(...)` for deterministic index/extent positioning and reliable first-open behavior.
  - Refined top-verse header behavior to ignore barely peeking verses at the very top edge: verse selection now uses a small top-viewport threshold so the header better matches what users perceive as the current verse on screen.
  - Expanded quick-nav destination highlighting from verse-number-only to whole-verse highlighting, including verses that continue across multiple rendered blocks.

**Step 1.12 tests and validation:**
- `flutter analyze lib/ test/ tools/` → No issues.
- `flutter test` → 110 passed.
- Added 3 renderer unit tests in `test/utils/usfx_renderer_test.dart`:
  - internal `cb-verse-marker` output exists per verse
  - highlighted verse styling is emitted when `highlightedVerseId` is supplied
  - highlighted verses spanning multiple blocks produce balanced block-local HTML spans

**Step boundary confirmations:**
- Chapter-to-chapter gestures/buttons remain deferred to Step 1.13.
- Step 1.16 accessibility polish items remain tracked (focus rectangle alignment and non-verse content semantics).

Next: Step 1.13 — Chapter-to-chapter navigation. Add previous/next chapter buttons or swipe gestures for seamless chapter progression.

**Phase 1 — Step 1.11 Complete: Basic text formatting (PR review round 4 addressed)**

Step 1.11 ✅ COMPLETE. Replaced plain-text verse rendering with a full USFX → HTML pipeline using `flutter_widget_from_html_core`.

**PR review round 4 changes (applied on top of prior rounds):**
- **Neutral empty state**: `getChapter()` returning null now sets `_emptyMessage` (not `_errorMessage`). A new `_buildEmptyState()` shows a neutral book icon + grey text with no Retry button. Retrying a permanently absent chapter would never succeed, so the red error UI was wrong.
- **Theme re-render on system mode change**: Added `String? _contentUsfx` field to store the raw XML, extracted colour-to-HTML logic into `_rebuildHtml()`, and overrode `didChangeDependencies()` to call `_rebuildHtml()` whenever Flutter detects a theme change. The HTML now updates automatically when the device switches between light and dark mode without requiring navigation.
- **`find_element.dart` tagName injection fix**: Added alphanumeric-only validation (`^[a-zA-Z][a-zA-Z0-9]*$`) before using `tagName` in SQL LIKE patterns and RegExp. Added `RegExp.escape()` to the pattern builder as belt-and-suspenders. Inputs like `[`, `_`, `+` now produce a friendly error instead of corrupted queries.
- **PROJECT_STATUS doc fix**: Architecture note updated to point to `_rebuildHtml()` (not the old `_buildHtmlContent()`) as the site of `Color` → CSS conversion.

**Still deferred to Step 1.16 (documented in Known regression section below):**
- Accessibility regression — HtmlWidget drops per-verse Semantics labels.

**Analyzer warnings fixed (24 → 0):**
- `dispose()` → `close()` in all four tool files (`build_bible_db.dart`, `find_element.dart`, `peek_chapter.dart`, `scan_elements.dart`) — `sqlite3` deprecated `dispose()` in favour of `close()`.
- Angle-bracket doc comments in `find_element.dart` and `peek_chapter.dart` wrapped in backticks — prevents `unintended_html_in_doc_comment` lint.
- `avoid_print` suppressed with targeted `// ignore_for_file: avoid_print` directives at the top of each tool file that uses `print()` (`find_element.dart`, `peek_chapter.dart`, `scan_elements.dart`). `build_bible_db.dart` uses `stdout.writeln` and needs no suppression. This is more precise than an `analyzer.exclude` on the whole `tools/` folder, which would have hidden future type errors and deprecated-API warnings in the build scripts.

**`flutter analyze lib/ test/ tools/` → No issues found.**

**PR review round 5 changes:**
- **Verse anchor IDs**: `<sup id="v{N}">` — each verse number now carries a stable HTML anchor so Step 1.12 (jump-to-verse) can scroll directly to any verse using `#v1`, `#v2`, etc. without additional DOM queries. Test updated to assert `id="v1"`.
- **`find_element.dart` excerpt regex**: Changed from `[^<]{0,200}` (stopped at first nested tag, showing nothing useful for `<p>`, `<q>`, `<wj>`) to extracting a 300-char window from the match position and stripping inner tags — now shows surrounding verse text.
- **Bracket dartdoc links → backticks**: `[tagName]`/`[maxPerChapter]` in `find_element.dart` and `[bookCode]`/`[chapterNum]`/`[maxChars]` in `peek_chapter.dart` changed to backtick references — they are local variables, not resolvable dartdoc symbols.
- **`analysis_options.yaml`**: Removed broad `tools/**` analyzer exclude (was suppressing ALL diagnostics for tool scripts). Replaced with targeted `// ignore_for_file: avoid_print` in each tool that uses `print()`.
- **Stale test comments fixed**: "provides CSS classes" → "provides global defaults; per-element styling is inline"; "wrapped in span.wj" → "inline `style=\"color:#e53935;\"`".
- **Accessibility regression**: Same deferred comment — documented for Step 1.16 (see Known regression section).

**PR review round 6 changes:**
- **A11y overlay implemented**: Resolved the recurring per-verse semantics regression. `_loadChapter()` now calls `BibleService.getVerses()` alongside `getChapter()` and stores the result in `List<Verse>? _verses`. `_buildHtmlContent()` wraps `HtmlWidget` in `ExcludeSemantics` (removing its fragmented HTML nodes from the a11y tree) and adds a `Visibility(visible: false, maintainSize: true, maintainSemantics: true, child: Column([Semantics(label: 'Verse N: text')...]))` overlay. TalkBack/VoiceOver now navigate "Verse 1: In the beginning…" units instead of bare superscript numbers and mid-sentence fragments.
- **`_contentUsfx` cleared on load failure**: If `_rebuildHtml()` throws a parse error, the catch block now sets `_contentUsfx = null` (and `_verses = null`) so that a subsequent `didChangeDependencies()` call does not try to re-render the same bad XML outside the try/catch — which would throw an unhandled framework exception.
- **`renderChapterToHtml()` `langCode`/`scriptDirection` params**: Added two optional parameters (`String langCode = 'en'`, `String scriptDirection = 'ltr'`) so that non-English and RTL Bible translations can set the correct `<html lang="…" dir="…">` attributes. The existing call site in `reading_screen.dart` continues to use the defaults; future steps pass the `bible_info.language_code` and `bible_info.script_direction` values.
- **`find_element.dart` tagName lowercased**: USFX tags in the database are always lowercase. The input is now normalised to lowercase before validation so that typing `Q` or `S` finds the same chapters as `q` or `s`. (SQLite LIKE was already case-insensitive; the Dart RegExp was not.)
- **`sqlite3.open()` missing-file guard**: All three diagnostic tools (`find_element.dart`, `peek_chapter.dart`, `scan_elements.dart`) now check that `assets/bibles/eng-web.db` exists before calling `sqlite3.open()`. Without this check, SQLite silently creates an empty database when the file is absent, causing the tool to report zero results instead of an error. `dart:io` import added to `scan_elements.dart`.

Step 1.11 implementation:
- **New package**: `flutter_widget_from_html_core: ^0.17.2` added (renders HTML as native Flutter widgets — no WebView, no platform overhead, no transitive media plugins). The full `flutter_widget_from_html` package was considered but rejected: it pulls in video_player, just_audio, webview_flutter, and url_launcher as transitive dependencies, none of which the app uses.
- **CRITICAL constraint**: `flutter_widget_from_html_core` does NOT apply `<style>` block CSS class selectors (e.g., `span.wj { color: red }`). All per-element styling must use inline `style=` attributes. The `<style>` block only works for `body{}` and `p{}` (universal defaults the package does honour).
- **New utility**: `lib/utils/usfx_renderer.dart` — pure-Dart USFX XML → HTML converter using `_UsfxRenderer` class with inline `style=` attributes throughout. Entry point: `renderChapterToHtml(usfxFragment, {bodyColorCss, verseNumColorCss, headingColorCss, dHeadingColorCss, footnoteColorCss, baseFontSizePx})`. Handles all USFX elements encountered in the WEB database (confirmed by full DB scan):
  - `<p style="p/m">` — normal / continuation paragraph
  - `<p style="pi1/pi2">` — indented paragraphs (1.5/3.0em)
  - `<p style="ms1">` — major section heading (bold, centered)
  - `<q style="q1/q2/q3">` — poetry lines (1.5/3.0/4.5em indent)
  - `<s style="s1">` — section headings (italic, centered) — NOTE: only 4 chapters in WEB have these (Deuterocanonical: Baruch 6, Daniel 3/13/14)
  - `<d style="d">` — Psalm superscription (italic, de-emphasised) — 139 chapters
  - `<b style="b"/>` — blank stanza separator (1,070 uses) → spacer paragraph
  - `<qs>` — "Selah" / meditation marker (74 uses in Psalms) → right-aligned italic
  - `<v id="N">` — verse number → inline `<sup>` with colour/size inline styles
  - `<ve/>` — verse end milestone (no output)
  - `<wj>` — words of Jesus → `<span style="color:#e53935;">` (red, always on)
  - `<f>` — footnote → static alphabetic marker matching its chapter-end note (Step 2.2)
  - `<w s="...">` — Strong's words → strip tag, keep text (linking in Phase 4)
  - `<add>` — supplied text → `<em>` italic
  - `<nd>` — divine names → `<span style="font-variant:small-caps;">`
  - `<x>`, `<ref>` — cross-references → skipped (Phase 2)
- **Updated `ReadingScreen`**: `_loadVerses()` + `getVerses()` replaced by `_loadChapter()` + `getChapter()`. `HtmlWidget` renders the output HTML. `_colorToCss()` helper converts `Color` → CSS hex/rgba.
- **Section heading toggle**: always shown; toggle deferred to Step 1.16.
- **Words of Jesus toggle**: always red; deferred to Step 1.16.
- **Footnote presentation**: the Step 1.11 renderer initially showed only the caller marker. Step 2.1 added verse-associated storage; Step 2.2 uses static alphabetic markers, a chapter-end note list, and structurally targeted passage navigation.

**Tests (Step 1.11):**
- New `test/utils/usfx_renderer_test.dart` — 35 unit tests covering every USFX element type, HTML escaping, empty input, multi-block chapters, and colour/font passthrough (including `<b>` stanza separator and `<qs>` Selah marker added in inline-style fix pass).
- All 107 tests pass (`flutter test`): 70 pre-existing + 35 renderer tests (Step 1.11) + 2 `langCode`/`scriptDirection` tests (round 6).
- `flutter analyze lib/ test/` → No issues.

**PR review round 7 changes:**
- **`getVerses()` isolated from main load failure**: Wrapped `BibleService.getVerses()` in its own `try/catch` inside `_loadChapter()`. Previously, if the verses table query threw an exception, the outer catch block would replace the successfully-loaded chapter HTML with the red error state — an a11y-only failure becoming a complete reading failure. Now a `getVerses()` failure just sets `_verses = null`, which silently degrades to no a11y overlay while leaving the chapter text displayed normally.
- **`peek_chapter.dart` book_code normalised to uppercase**: Database `book_code` values are stored uppercase (`GEN`, `MAT`, etc.). The CLI arg is now normalised with `.toUpperCase()` before the SQL query, so `dart run tools/peek_chapter.dart mat 5` works identically to `MAT 5`.

**Deferred to Step 1.16 (a11y polish):**
- **Focus rectangle position**: The `SizedBox.shrink()` children in the a11y overlay are 0×0, so TalkBack/VoiceOver's focus highlight sits at the top of the content area instead of at the visible verse. Swipe-through navigation and announcements are correct; only the highlight position is cosmetically wrong. Fixing it requires each semantic node to occupy the same screen area as its verse — requires Step 1.12 scroll anchors or a custom render-object approach. Deferred to Step 1.16.
- **Non-verse content hidden from a11y tree**: `ExcludeSemantics` on the entire `HtmlWidget` also removes section headings, Psalm superscriptions (`<d>`), and any introductory prose before verse 1. The `_verses` overlay only covers numbered verses. Screen-reader users cannot reach those non-verse parts of the chapter at all. Fixing this requires extracting heading and superscription text from the USFX and injecting it into the overlay in the correct positions — deferred to Step 1.16 alongside the focus-rect fix.

**A11y status after round 7 — overlay functional, two Step 1.16 polish items logged:**
- **What works**: `ExcludeSemantics(HtmlWidget(...))` + `Visibility(maintainSemantics:true)` overlay of `Semantics(label:'Verse N: text')` widgets. TalkBack/VoiceOver navigate verse units correctly ("Verse 1: In the beginning…").
- **Deferred (1) — focus highlight position**: Zero-height `SizedBox.shrink()` children cause the TalkBack focus rectangle to appear at (0,0) instead of at the verse. Deferred to Step 1.16.
- **Deferred (2) — non-verse content absent from a11y tree**: Section headings and Psalm superscriptions are excluded along with `HtmlWidget`'s fragmented nodes. Deferred to Step 1.16.
- **Step 1.16 acceptance criteria**: (a) TalkBack focus rectangle follows the verse being announced; (b) headings and superscriptions are reachable by screen readers.

**Architecture decision recorded — colour passthrough pattern:**
`renderChapterToHtml` takes CSS color strings (not `Color` objects) so it has no dependency on `package:flutter`. The call site in `ReadingScreen._rebuildHtml()` converts `Color` → CSS via `_colorToCss()`. This keeps the renderer a pure-Dart utility (usable in build tools or tests without Flutter).

Next (historical): Step 1.12 — Verse navigation. Add ability to jump to a specific verse within a chapter (scroll to verse). Add a quick-nav control (book > chapter > verse).

Step 1.10 ✅ COMPLETE. Scripture reading screen — collapsible header + scrollable plain-text verse list with inline verse numbers.

Step 1.10 implementation:
- Replaced the `ReadingScreen` placeholder stub with a full `StatefulWidget` implementation.
- **Header**: `SliverAppBar` with `expandedHeight: 200` (taller than Step 1.9 to fit three lines). Expanded state shows the testament label (small caps, de-emphasised), the book name (32px, w800), and "Chapter N" (18px, w600) — all in `onPrimaryContainer` on a `primaryContainer` background. Collapses to a compact AppBar showing "{nameShort} {chapter}" (e.g. "Genesis 1") as the title.
- **Verse list**: `SliverList` of `_VerseItem` widgets. Each item is a `Row(crossAxisAlignment: CrossAxisAlignment.start)` with a verse number `Text` (11px, w700, `primary` color) and an `Expanded` verse text `Text` (17px, w400, 1.65 line height). The `Row` is wrapped in `Semantics(label: 'Verse N: ...')` + `ExcludeSemantics` so screen readers announce each verse as one coherent unit rather than two separate nodes. Side padding 16px, bottom padding 48px.
- **Empty state**: graceful fallback message for chapters with no indexed verse rows (rare in partial translations).
- **Loading state**: centred `CircularProgressIndicator` while verses are fetched.
- **Error state**: error icon + user-friendly message + `FilledButton` Retry; raw exception logged via `debugPrint` under `kDebugMode` only.
- `BibleService.ensureOpen()` called before `getVerses()` — defence-in-depth guard for any in-app navigation path that bypasses `HomeScreen`. Note: a raw browser refresh on `/read` redirects to `HomeScreen` via `onGenerateRoute` (the `ReadingArgs` type guard in `routes.dart` redirects when args are absent), so this is not a web deep-link fix.
- `_isCollapsed` scroll tracking (same pattern as `ChapterSelectionScreen`) prevents the book name appearing in both the toolbar and the expanded header simultaneously.
- `Testament.label` used for the testament label text — the single source of truth in `lib/models/book.dart`.
- All colours use `ColorScheme.*` — adapts to light/dark mode and Step 1.16 accent colour picker automatically.

**Plain text is intentional for Step 1.10 — formatting comes in Step 1.11:**
The screen uses `BibleService.getVerses()` (plain text from the `verses` table) rather than the raw USFX XML in the `chapters` table. This is a deliberate scope boundary: Step 1.10 completes end-to-end navigation; Step 1.11 adds proper text formatting. Both `reading_screen.dart` (top-of-file comment block + `_buildVerseList()` / `_VerseItem` inline TODOs) document exactly what Step 1.11 must do:
  1. Switch to `BibleService.getChapter()` for the raw USFX XML.
  2. Write a `lib/utils/usfx_renderer.dart` USFX → HTML converter covering paragraphs, poetry, section headings, verse numbers, words of Jesus, footnote markers, supplied-text italics, divine names small caps.
  3. Replace the `SliverList` with a `flutter_widget_from_html` or WebView HTML widget.
  4. Delete `_buildVerseList()` and `_VerseItem`.

**Tests (Step 1.10):**
- **New pure Dart logic**: none — the screen is pure UI over existing `BibleService` and `Verse` model, both already tested.
- **Deferred widget tests:** Widget tests for `ReadingScreen` (loading/error/verse-list/empty states) deferred to the integration-test scaffold step along with other deferred UI tests.

`flutter analyze lib/ test/` → No issues. `flutter test` → 70 passed.

Next: Step 1.11 — Basic text formatting. Replace plain-text verse rendering with a proper USFX → HTML converter and an HTML display widget. See the top-of-file comment in `lib/screens/reading_screen.dart` for the exact migration plan.

Step 1.9 ✅ MERGED (PR #11). Chapter selection screen with collapsible header + 4-column chapter grid.
Step 1.6 ✅ MERGED. `BibleSetupService` (DB copy on first launch), startup wiring, and unit tests.
Step 1.7 ✅ COMPLETE. `BibleService` reads books, chapters, and verses from the SQLite DB, with full Flutter Web support (IndexedDB-backed SQLite persistence via `sqflite_common_ffi_web`).
Step 1.8 ✅ MERGED. Book selection screen with Traditional/Alphabetical tabs. Full named-route architecture wired up.
Step 1.9 ✅ COMPLETE. Chapter selection screen — collapsible header + 4-column chapter grid.

Step 1.9 implementation:
- Replaced the `ChapterSelectionScreen` stub with a full `StatefulWidget` implementation.
- **Header**: `SliverAppBar` with a large collapsible header (`expandedHeight: 160`). Expanded state shows the testament label (Old Testament / New Testament / Deuterocanon / Apocrypha) in small caps above the book name in large bold text — both in `onPrimaryContainer` on a `primaryContainer` background. Collapses to a compact AppBar showing the book short name as the title.
- **Chapter grid**: `SliverGrid` with 4 fixed columns. Each tile is a `_ChapterTile` — rounded-square `Material` widget (`borderRadius: 14`) with `primaryContainer` background, `InkWell` ripple, and the chapter number in `w700` `onPrimaryContainer` text.
- **Loading state**: centred `CircularProgressIndicator` while chapters are fetched.
- **Error state**: error icon + user-friendly message + `FilledButton` Retry (raw exception logged via `debugPrint` under `kDebugMode` only).
- `BibleService.ensureOpen()` called before `getChapters()` — web deep-link / browser-refresh safety, consistent with `BookSelectionScreen`.
- `Testament.label` getter (see `lib/models/book.dart`) used for testament display strings — replaced by the PR #11 refactor described below.
- All colours use `ColorScheme.*` — adapts to light/dark mode and Step 1.16 accent colour picker automatically.
- **Theme seed updated** (`lib/app.dart`): seed changed from calm blue (`0xFF2E5A88`) to forest green (`0xFF2D6A4F`) to harmonise with the home screen's fixed brand gradient. Light/dark system-mode response unchanged. Step 1.16 will let users override this seed via the settings screen.

**Tests (Step 1.9):**
- **New pure Dart logic added**: `Testament.label` getter in `lib/models/book.dart` — single source of truth for testament display strings.
- **Unit tests written**: 4 new tests added to `test/models/models_test.dart` in a `Testament.label` group (ot/nt/dc correct strings + non-empty guard for all values).
- **Deferred widget tests:** Widget tests for `ChapterSelectionScreen` (loading/error/grid states) deferred to the integration-test scaffold step along with other deferred UI tests.

- **PR #11 review fixes**:
  - `Testament.label` getter added to `lib/models/book.dart` — single source of truth for "Old Testament" / "New Testament" / "Deuterocanon / Apocrypha" strings. Both `BookSelectionScreen` (removed `_labelOT`/`_labelNT`/`_labelDC` constants) and `ChapterSelectionScreen` (removed `_testamentLabel()` helper) now call `testament.label`.
  - `_isCollapsed` scroll tracking added to `ChapterSelectionScreen`: `ScrollController` listener hides the toolbar title when the expanded header is visible, preventing the book name from appearing twice.
  - `_ChapterTile` wrapped in `Semantics(label: 'Chapter N', button: true)` with `ExcludeSemantics` on the inner `Text` — screen readers now announce "Chapter 1" instead of bare "1".
  - 4 unit tests added for `Testament.label` in `test/models/models_test.dart`.

`flutter analyze lib/ test/` → No issues. `flutter test` → 70 passed.

Next: Step 1.10 — Scripture reading screen (display a full chapter of formatted Bible text with book name + chapter number header and scrolling). `ReadingScreen` is currently a placeholder stub.

Step 1.8 implementation:
- Added `lib/app_routes.dart` — `AppRoutes` constants (`/`, `/books`, `/chapters`, `/read`), `ChapterArgs` and `ReadingArgs` argument classes. Added `lib/routes.dart` — `onGenerateRoute()` function only; re-exports `app_routes.dart` so callers that import `routes.dart` get the constants for free. Screens import `app_routes.dart` directly to avoid a circular import chain.
- Added `lib/screens/book_selection_screen.dart` — `StatefulWidget` that calls `BibleService.getBooks()` on mount. Two tabs:
  - **Traditional**: books in canonical `sortOrder` under styled section headers (4 px left accent bar in `primary`, `primaryContainer` tinted background, icon, ALL-CAPS bold label). Each header: OT (`history_edu`), NT (`auto_stories`), DC (`library_books`, only if present). Each book tile has a rounded abbreviation badge (`primaryContainer`), `w500` title, compact chapter count + chevron. Thin indented `Divider` between tiles within each group.
  - **Alphabetical**: all books sorted by `nameShort`; letter-group headers (in `primary` color) inserted between groups like a contacts app. Same tile style as Traditional.
  - Loading spinner while books are fetched; error message + Retry button if the fetch fails.
  - All colors use `ColorScheme.*` — adapts to light/dark mode and future Step 1.16 accent color changes automatically.
- Added `lib/screens/chapter_selection_screen.dart` — placeholder stub for Step 1.9. Accepts a `Book` argument and shows the book name as the title.
- Added `lib/screens/reading_screen.dart` — placeholder stub for Step 1.10. Accepts a `Book` + chapter number and shows them as the title.
- Updated `lib/app.dart` — replaced `home: const HomeScreen()` with `initialRoute: AppRoutes.home` + `onGenerateRoute: onGenerateRoute`.
- Updated `lib/screens/home_screen.dart` — converted from `StatelessWidget` to `StatefulWidget`. Calls `BibleService.ensureOpen()` in `initState`. Three UI states: loading ("Loading Cyber Bible..." + gold-tinted spinner on dark green gradient), error (frosted-glass card + Retry), ready (branded full-bleed dark-forest-green + gold gradient; glowing gold-bordered book icon; "Cyber" white + "Bible" gold display title; Genesis 1:1 verse in frosted-glass card; gold gradient "Read the Bible" `_GoldButton`). Home screen uses fixed brand colors — not affected by system dark/light mode. All inner screens continue to follow the system theme. Status bar icons forced light so they contrast with the dark background.

**PR #10 review fixes (second pass):**
- `lib/screens/book_selection_screen.dart` — added `await BibleService.ensureOpen()` at the start of `_loadBooks()` so navigating directly to `/books` (Flutter Web refresh or deep link) opens the DB before querying, instead of throwing an unrecoverable `StateError`.
- `lib/screens/home_screen.dart` + `book_selection_screen.dart` — replaced raw `$e` in user-facing error strings with friendly messages ("Could not open the Bible database. Please try again." / "Could not load the books list. Please try again."). Raw exception details are now logged via `debugPrint` under `kDebugMode` only, keeping internal paths and SQL out of production UI.
- `lib/screens/book_selection_screen.dart` — removed trailing whitespace after `...[` in `_SectionHeader` widget.
- Added `import 'package:flutter/foundation.dart'` to both screen files for `kDebugMode` / `debugPrint`.

**PR #10 review fixes (third pass):**
- Created `lib/app_routes.dart` — extracted `AppRoutes`, `ChapterArgs`, and `ReadingArgs` from `routes.dart` into a standalone file. Screens import `app_routes.dart` directly; `routes.dart` re-exports it and contains only `onGenerateRoute`. This eliminates the circular import chain (screens → routes.dart → screens).
- `lib/routes.dart` — fallback `MaterialPageRoute` for missing `/chapters` and `/read` arguments now uses `const RouteSettings(name: AppRoutes.home)` so the browser URL and Navigator history match the `HomeScreen` that is actually displayed.
- `lib/screens/home_screen.dart` — `_GoldButton` docstring corrected from "full-width CTA style" to "larger CTA styling" (widget uses `mainAxisSize.min`, never expands to fill width).
- `lib/screens/chapter_selection_screen.dart` + `reading_screen.dart` — replaced unresolvable dartdoc bracket links (`[ChapterArgs]`, `[ReadingArgs]`) with backtick references to avoid `comment_references` lint warnings.
- `lib/screens/home_screen.dart` + `book_selection_screen.dart` — updated imports from `routes.dart` to `app_routes.dart`.

**Tests (Step 1.8):**
- This is a UI-only step. No new pure Dart logic was added (all data access goes through the already-tested `BibleService`).
- **Deferred widget tests:** Widget tests for `BookSelectionScreen`, `HomeScreen` (loading/error/ready states), `ChapterSelectionScreen`, and `ReadingScreen` are deferred to the integration-test scaffold step. Will be added then.

`flutter analyze lib/ test/` → No issues. `flutter test` → 66 passed.

Step 1.7 implementation:
- Added `sqflite_common_ffi_web: ^1.0.2` (resolves to 1.1.1), `sqflite_common: ^2.5.6+1`, as direct `dependencies`.
- Moved `sqlite3` back to `dev_dependencies` (no longer directly imported at runtime — `sqflite_common_ffi_web` loads its own WASM build of sqlite3 separately).
- Removed `typed_data` from direct dependencies (was only needed for the now-replaced in-memory VFS approach).
- Ran `dart run sqflite_common_ffi_web:setup` to copy `web/sqlite3.wasm` (730 KB) and `web/sqflite_sw.js` (253 KB) into the `web/` folder. `sqlite3.wasm` is required; `sqflite_sw.js` is generated but not used by the no-worker factory variant.
- Created `lib/services/bible_service.dart` — platform-neutral static class with lazy singleton `Database` and the following public API:
  - `ensureOpen()` — opens the DB once, concurrent-safe via `_openFuture ??= _doOpen().whenComplete(...)` guard. If the open fails, `_openFuture` is reset to `null` so callers can retry. (native: reads on-disk path from `BibleSetupService.dbPath`; web: seeds IndexedDB on first load, opens from there on subsequent loads)
  - `getBibleInfo()` → `Future<BibleInfo?>` — metadata row from `bible_info` table
  - `getBooks()` → `Future<List<Book>>` — all books in canonical order
  - `getChapters(bookCode)` → `Future<List<int>>` — sorted list of chapter numbers for a book
  - `getChapter(bookCode, chapterNumber)` → `Future<Chapter?>` — full chapter record (includes raw USFX XML)
  - `getVerses(bookCode, chapterNumber)` → `Future<List<Verse>>` — verses in canonical order (`ORDER BY rowid ASC`)
- Created `lib/services/bible_service_web.dart` — web implementation: sets `databaseFactory = databaseFactoryFfiWebNoWebWorker` (IndexedDB-backed), checks `databaseExists`, writes asset bytes via `writeDatabaseBytes` on first load, then opens read-only. The IndexedDB key is `p.basename(assetPath)` (e.g. `'eng-web.db'`), derived at call time so different Bible assets are stored under distinct keys.
- Created `lib/services/bible_service_io.dart` — thin native stub (throws `UnsupportedError`; the main `bible_service.dart` handles native opening directly).
- Uses the same conditional-import pattern as `BibleSetupService` to keep platform-specific packages out of cross-platform builds.

**Web implementation (IndexedDB-backed):** On the first page load, `eng-web.db` bytes are written into browser IndexedDB (takes ~1-3 seconds). On subsequent page loads the write is skipped — only WASM loading + IndexedDB open (~0.5s). Data persists across page reloads. The Phase 2.1 schema migrator upgrades existing copies, but the `databaseExists()` guard can still leave Web users with stale Bible content when a later release changes chapter data; Phase 3.2 will add versioned asset refresh.

**Tests:**
- `test/services/bible_service_test.dart` — unit tests verify query methods throw `StateError` when called before `ensureOpen()`.
- **Deferred integration tests:** Methods like `getBooks()` and `getVerses()` require an open sqflite database, which in turn requires `BibleSetupService.ensureReady()` and platform plugins. The browser integration-test scaffold now exists and covers the Web schema migration, but does not yet test `ensureReady()` or these query methods.
- **Deferred concurrency tests:** The `_openFuture` retry-on-failure behavior (reset when `_doOpen()` throws) requires either a `@visibleForTesting` reset hook or platform-plugin mocking to simulate a failed open. Deferred to the same integration-test step.

`flutter analyze lib/ test/` → No issues. `flutter test` → 66 passed.

---

## Development Roadmap

Each step is a small, focused unit of work designed to be completed one at a time.
Steps within a phase build on each other sequentially.

### Phase 1 — Minimum Viable Bible Reader

The goal: open the app, pick a book and chapter, and read formatted Bible text.

| Step | Task | Description |
|------|------|-------------|
| 1.1 ✅ | **Set up project structure** | Create the folder layout (`models/`, `services/`, `screens/`, `widgets/`, `l10n/`, `assets/`, `tools/`). Set up basic app shell with MaterialApp, theme, and a home screen placeholder. |
| 1.2 ✅ | **Acquire WEB Bible data** | Download the World English Bible USFX XML and metadata from eBible.org. Store raw files in `tools/data/` (not shipped with app — just for processing). Document where and how to download. |
| 1.3 ✅ | **Design Bible data models** | Create Dart data classes: `BibleInfo`, `Book`, `Chapter`, `Verse`. Define the SQLite schema for storing parsed Bible content with book/chapter/verse indexing. |
| 1.4 ✅ | **Build USFX parser** | Write a Dart script/tool that reads a USFX XML file and extracts books, chapters, verses, and basic formatting markup. Output structured data. |
| 1.5 ✅ | **Build SQLite Bible database** | Create a tool that takes parsed USFX data and writes it into a SQLite database file. This DB file becomes the Bible module that ships with the app. |
| 1.6 ✅ | **Bundle WEB Bible with app** | Add the generated SQLite database to `assets/bibles/`. Write a service to copy it to the app's local storage on first launch. |
| 1.7 ✅ | **Bible service layer** | Create `BibleService` — Dart class that reads from the SQLite DB. Methods: `getBooks()`, `getChapters(bookId)`, `getVerses(bookId, chapterId)`. |
| 1.8 ✅ | **Book selection screen** | Build a screen that lists all books of the Bible (OT and NT sections). Tapping a book navigates to chapter selection. |
| 1.9 ✅ | **Chapter selection screen** | Build a screen showing a grid of chapter numbers for the selected book. Tapping a chapter navigates to the reading screen. |
| 1.10 ✅ | **Scripture reading screen** | Build the main reading screen. Display a full chapter of Bible text (plain-text verse list for Step 1.10; full formatting in Step 1.11). Include the book name and chapter number as a collapsible header. Support scrolling. |
| 1.11 ✅ | **Basic text formatting** | Render Bible text with paragraph breaks, poetry indentation, section headers, and verse numbers. Use HTML rendering or rich text widgets. |
| 1.12 ✅ | **Verse navigation** | Add ability to jump to a specific verse within a chapter (scroll to verse). Add a quick-nav control (book > chapter > verse). |
| 1.13 ✅ | **Chapter-to-chapter navigation** | Add previous/next chapter buttons or swipe gestures to move between chapters seamlessly. |
| 1.14 ✅ | **Bookmarks — data layer** | Create a `Bookmark` model and SQLite table. Methods: `addBookmark(reference)`, `removeBookmark(id)`, `getBookmarks()`. |
| 1.15 ✅ | **Bookmarks — UI** | Add a way to bookmark the current location (long-press or button). Build a bookmarks list screen accessible from the home screen or menu. |
| 1.16 ✅ | **Settings screen (font & theme)** | Build a settings screen with: font size slider; light/dark/system theme toggle; accent color picker (let users choose from a curated palette of seed colors that drive the Material 3 `ColorScheme` — e.g. the default calm blue, forest green, crimson, gold, purple, etc.); words-of-Christ color toggle (red or black); section headings toggle (show/hide `<s>` and `<d>` noncanonical text, per design doc); verse numbers toggle (show/hide inline verse number superscripts); **verse format toggle** (paragraph/prose mode — text flows as natural paragraphs with inline verse superscripts — vs. verse-list mode — each verse begins on its own line; default is paragraph/prose mode). Persist all settings with `shared_preferences`. The home screen branded gradient is fixed and unaffected by theme changes; all inner screens (book selection, chapter selection, reading) respond to the chosen theme. |
| 1.16.5 ✅ | **Verse-jump accuracy + icon-first UI + OS language** | Fix the inconsistent scroll-to-verse bug (off-by-verse, reported on Pixel 10 / Android 16 for Matt 20:11, John 3:16). Audit existing screens and replace text-only controls with icons where meaning is universally clear (icon-first UI principle). Configure `MaterialApp` to use the OS locale as the default UI language (English compiled-in as fallback) — foundational plumbing for Step 1.17 full ARB extraction. |
| 1.17 ✅ | **UI localization foundation** | Set up Flutter l10n with ARB files, extract visible UI strings, add a searchable local language catalog and persisted manual override, resolve the system locale against installed modules, and retain English fallback. The catalog represents all 225 AOSP base-language codes; 185 modules are selectable and 41 incomplete, duplicated, or otherwise unverified bundles remain pending. Regional/script variants remain future work; see the [Phase 1.17 localization report](docs/phase-1.17-localization-report.md). |

### Phase 2 — Study Features

| Step | Task | Description |
|------|------|-------------|
| 2.1 ✅ | **Footnotes — data layer** | Extract one record per USFX `<f>` element and store it in the Bible database with its book, chapter, exact string verse ID, caller, order within the verse, and complete raw USFX fragment. Notes outside verse milestones use an unambiguous same-chapter `<fr>` label, preserving special verse ID `0`. Add runtime lookup by verse and upgrade older local databases. Keep this step data-only: do not change the reader UI or search-index behavior; footnote text remains excluded from searchable verse text. |
| 2.2 ✅ | **Footnotes — UI** | Show static alphabetic superscript markers (A–Z, AA onward) in scripture and list the matching notes after the chapter with their source verses. Present only structurally targeted `<ref>` destinations as separate, full-size buttons after confirming that the book, chapter, and exact verse exist in the active translation. Push the passage so Back returns to the source. General cross-reference data/UI remains Steps 2.5–2.6, and navigation history remains Step 2.7. |
| 2.3 ✅ | **Search — indexing** | Keep the external-content FTS5 `unicode61` word index and add a contentless adjacent-code-point bigram index for recognized no-space scripts. Index canonical verse plain text only, migrate existing DBs to schema v3, require two code points for bigram searches, and do not scan the whole verse table for one-character queries. Leave query APIs, ranking, UI, and minimum-length messaging to Step 2.4. |
| 2.4 | **Search — UI** | Build a search screen with a text input. Display results as a list of matching verses with context. Tapping a result navigates to that verse. |
| 2.5 | **Cross references — data layer** | Extract cross-reference data from USFX and store in the DB. |
| 2.6 | **Cross references — UI** | Display cross-reference markers inline. Tapping shows the referenced verse(s) with a link to navigate there. |
| 2.7 | **Navigation history** | Track visited locations in a stack. Add a back/forward navigation control. Build a history list screen. |
| 2.8 | **Testing, bug fixes, accessibility, and localization polish** | Audit and test the reader and Phase 2 study features across supported platforms, screen sizes, text scales, keyboard navigation, and screen readers (including Android TalkBack and iOS VoiceOver). Investigate and improve the reported odd TalkBack readout after following a footnote reference, as well as reading order, announcements, focus, and return navigation. Translate and review the new Phase 2 app interface labels, including all three footnote messages, for every selectable language; review the existing best-effort translations and ensure pending language drafts receive those translations before becoming selectable. Validate placeholders and generated localizations, and add regression coverage. Fix verified defects and document any remaining limitations. Address serious accessibility issues as they are found rather than waiting for this step. |

### Phase 3 — Parallel Bible Display

| Step | Task | Description |
|------|------|-------------|
| 3.1 | **Bible library — download list** | Fetch the list of available Bibles from eBible.org. Display them filterable by language, country, name. |
| 3.2 | **Bible library — download & install** | Download a selected Bible's USFX, parse it, and build a local SQLite DB. Show download progress. |
| 3.3 | **Bible picker** | Let users select which installed Bible(s) are active for reading. |
| 3.4 | **Versification mapping** | Implement the master versification map so different translations can be displayed side-by-side correctly. |
| 3.5 | **Parallel display UI** | Show two or more translations side-by-side (or stacked on narrow screens), synchronized by verse. |

### Phase 4 — Strong's Numbers
| Step | Task | Description |
|------|------|-------------|
| 4.1 | **Strong's data integration** | Obtain and integrate Strong's Concordance data. |
| 4.2 | **Strong's linking UI** | Display Strong's numbers inline with supporting translations. Tapping shows word definition and original language info. |

### Phase 5 — Audio Bible

| Step | Task | Description |
|------|------|-------------|
| 5.1 | **Audio file management** | Download and store audio Bible files (by chapter). |
| 5.2 | **Audio playback** | Play audio for the current chapter with play/pause/seek controls. |
| 5.3 | **Text-audio sync** | Highlight the current verse/phrase as audio plays (using timing marks). |

### Phases 6–8 — Sharing, Social, and Notes
_Detailed steps to be planned when earlier phases are complete._

- **Phase 6:** Copy/share scripture clips (text, audio, video)
- **Phase 7:** Scripture-on-a-picture creator
- **Phase 8:** Personal highlights and notes (stored locally or in user's cloud)

### Phases 9–12 — Future
- **Phase 9:** Peer-to-peer Bible sharing
- **Phase 10:** Dictionary lookup, parallel commentaries
- **Phase 11:** General book display
- **Phase 12:** Social media features (may be out of scope)

---

## Key Design Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Bible source format | USFX (XML) | Hub format used by eBible.org; converts easily to/from USFM and USX |
| Internal storage | SQLite | Fast indexed access, single-file distribution, searchable (FTS5) |
| Text rendering | HTML + CSS | USFX converts naturally to HTML; supports complex formatting, bidirectional text, poetry |
| Versification sync | Hub-and-spoke via master versification (NRSV-based) | Each translation maps to one master, avoiding N-to-N mapping |
| Privacy | No server-side user data | Bookmarks/notes via user's own cloud; only anonymized app metrics |
| License | GPL 3.0 | Strong copyleft; compatible with project goals |

## Getting Started (Developer Setup)

### Prerequisites
- [Flutter SDK](https://flutter.dev/docs/get-started/install) (latest stable)
- [Android Studio](https://developer.android.com/studio) or VS Code with Flutter extension
- An Android device or emulator for initial testing

### Run the app
```bash
cd cyber_bible_app
flutter pub get
flutter run
```

### Run tests
```bash
flutter test
```

## Team

Small team (2-5 people). Volunteer-driven, donor-funded.

## Related Domains

- cyber.Bible
- cyberbible.net
- cyberbible.org

## License

GPL 3.0 — See [LICENSE](LICENSE) for details.

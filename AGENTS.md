# RoboRef AI Agent Guidelines & Context (`AGENTS.md`)

Welcome! This file (`AGENTS.md`) contains primary guidelines and context for AI coding agents working on the RoboRef codebase.

---

## 1. Project Overview

**RoboRef** ([roboref.app](https://roboref.app)) is an offline-first match anomaly log and referee assistant for Head Referees at VEX Robotics competitions. It enables referees to quickly log incidents, view prior team incident histories before matches, and synchronize notes seamlessly across devices in real-time.

### Tech Stack & Architecture
- **Frontend (`app/`)**: Flutter & Dart (Android, iOS, and Web/PWA) using **Drift** (SQLite) for offline-first data persistence and **Riverpod** for state management.
- **Web Worker (`worker/`)**: Minimal zero-dependency Cloudflare Worker serving the Flutter Web PWA static assets (`app/build/web`) and the public `/privacy` page.
- **Sync & API Server**: Maintained separately in the **RoboApps Server** repository (`RoboAppsServer`), handling `/api/*` on Cloudflare Workers (D1) and local Raspberry Pi / Linux LAN servers (SQLite).

---

## 2. Crucial Guidelines for AI Agents

When assisting with code modifications or feature implementations, AI agents **MUST** follow these core guidelines:

### A. User-Facing Changes & Change Log
- **Changelog Requirement**: Whenever making a change that affects the end user (UI modifications, new features, bug fixes impacting user interaction, UX improvements), you **MUST** add a fragment file in `changelog.d/` named `YYYY.M.D-<4chars>.md` (current unpadded CalVer date matching the versioning system plus a hyphen and 4 random lowercase alphanumeric characters, e.g. `changelog.d/2026.12.19-a7k3.md`) — or create it with `npm run changelog:new -- "- **Topic**: Brief summary."` — containing `- **Topic**: Brief summary.` bullet line(s). **Never edit `app/assets/changeLog.md` directly** during feature or bugfix work. Do not include `## ` version headings in fragments. Validate with `npm run changelog:check`. Pending fragments are compiled into an `## Unreleased` section at the top of `app/assets/changeLog.md` via `npm run changelog:release` (or automatically on merge to `main`), and live Web and Android AAB builds automatically replace `## Unreleased` with `## YYYY.M.D+<buildNumber>` (iOS builds skip changelog checks since the in-app Change Log is not present on iOS).
- **Simple, Non-Technical Wording**: Keep changelog entries as short, simple, and non-technical as possible—written for referees, not developers. Describe only the user-visible change or fix in plain language and omit implementation details (e.g., `- Fixed bug: Sometimes icons wouldn't load correctly` instead of mentioning caching headers, content hashing, or internal components).

### B. Clean Slate & Zero Legacy Code Reuse
- Do not reuse or copy code from the legacy referee.fyi implementation. All models, widgets, and sync protocols must be written clean from scratch.

### C. Offline-First & Low-Bandwidth Constraints
- RoboRef is designed for mobile devices in event venues with poor or non-existent internet connectivity.
- All user actions must function offline and gracefully reconcile when connectivity returns.
- Support both local LAN sync (`roboref.local:8080`) and Cloudflare Workers cloud sync.

### D. Touch-Friendly & Mobile-First UI
- Prioritize touch-friendly, small-screen mobile layouts.
- All layouts should be adaptive and work well across different screen sizes.
- Ensure high contrast, clear visual feedback, and fast referee workflows on the field.

### E. Material Design 3 Principles
- Follow **Material Design 3 (M3)** principles and component guidelines across all UI implementations, styling, and navigation patterns unless specifically guided not to.

### F. Accessibility & Screen Reader Semantics
All new UI features, screens, modal sheets, and refactors **MUST** preserve and follow RoboRef's screen reader conventions:
- **Cohesive Tappable Summaries & Non-Color Redundancy**: Wrap multi-part tappable cards (e.g., match cards) in `Semantics(button: true, label: ..., excludeSemantics: true)` inside the `InkWell` so assistive technologies announce a single clear summary instead of fragmented fragments. Never rely on color alone for alliance or status meaning—expose explicit text or semantic labels.
- **Single Focusable Toggle Rows**: Never expose both a row `InkWell`/`ListTile` and a nested `Checkbox`/`Radio`/`Switch` as separate focus or tab targets. Wrap the row in `MergeSemantics` + `Semantics(checked: ...)` and wrap the nested control in `ExcludeSemantics(child: ExcludeFocus(child: IgnorePointer(...)))` (keeping `onChanged: (_) {}` non-null to preserve active styling).
- **TTS-Friendly Formatting**: Replace symbols, abbreviations, or diffs that text-to-speech engines mispronounce (`×2`, `-`, `1st`, `→`) with spoken semantic labels via `Semantics(label: ..., excludeSemantics: true)` (and `excludeFromSemantics: true` on `Tooltip` when its message repeats raw symbols).
- **Decorative Elements, Images & Icon Buttons**: Exclude decorative logos, icons, bullet separators, and bottom-sheet drag handles from semantics (`excludeFromSemantics: true`, `ExcludeSemantics`, or the shared `SheetDragHandle` widget). Wrap `QrImageView` and meaningful images in `Semantics(container: true, image: true, label: ..., excludeSemantics: true)` (or set `semanticLabel`), and give every `IconButton` a localized `tooltip`.
- **Live Regions**: Wrap dynamic status summaries, search result counts, inline errors, and progress indicators in `Semantics(container: true, liveRegion: true)`.
- **Localization & Verification**: Define all semantic labels and tooltips in `app/lib/l10n/app_en.arb` (regenerate via `flutter gen-l10n`; generated `app_localizations*.dart` files are gitignored) and verify changes pass `flutter test test/screen_reader_semantics_test.dart`.

### G. Environment & Deployment Guardrails
- **Test Environment Only**: AI agents may build, test, and deploy ONLY to the **Test** environment (e.g. `npm run deploy:test`, `npx cf deploy --mode test`, `.\scripts\deploy.ps1 test`, or `test.roboref.app`).
- **Live / Production Protection**: AI agents are strictly **PROHIBITED** from executing production deployment commands (e.g. `npm run deploy:live`, `npx cf deploy --mode live`, `.\scripts\deploy.ps1 live`) or modifying live production infrastructure directly. Production deployments must be executed or triggered manually by the maintainer.

---

## 3. Key Development Commands

```bash
# Flutter Client (in app/)
cd app
flutter pub get
flutter run -d chrome --web-renderer html
flutter run -d android
flutter test                                     # Runs aggregated test/all_test.dart + standalone screen_reader_semantics_test.dart
flutter test test/suites/<name>_suite.dart       # Run a single test suite individually
flutter test test/screen_reader_semantics_test.dart
flutter analyze

# Changelog Fragments (at repo root)
npm run changelog:new      # Create a new YYYY.M.D-<4chars>.md fragment in changelog.d/
npm run changelog:check    # Validate pending fragment filenames and contents in changelog.d/
npm run changelog:stage    # Stage pending fragments into gitignored Unreleased preview asset or stamp ## Unreleased on live web/AAB builds (auto-run by build scripts; skipped on iOS)
npm run changelog:stamp    # Replace a top ## Unreleased heading in app/assets/changeLog.md with YYYY.M.D+<build>
npm run changelog:preview  # Preview compiled release notes without modifying files
npm run changelog:release  # Compile fragments into ## Unreleased in app/assets/changeLog.md and remove them
npm run test:changelog     # Run changelog script unit tests

# Web Worker (/privacy & Static Assets, at repo root)
npm run test:worker     # Run lightweight /privacy worker tests
npm run dev:cf          # Run Cloudflare Worker + Web assets locally (cf)

# Deployments (Test Only)
npm run deploy:test     # Deploy Cloudflare Web assets & /privacy worker to test environment
```

# RoboRef

[![Platform - Flutter](https://img.shields.io/badge/Platform-Flutter%20%7C%20Dart-02569B?logo=flutter)](https://flutter.dev)
[![Backend - Hono](https://img.shields.io/badge/Backend-Hono%20%7C%20TypeScript-E36002?logo=typescript)](https://hono.dev)
[![Database - SQLite / Drift](https://img.shields.io/badge/Database-SQLite%20%7C%20Drift-003B57?logo=sqlite)](https://drift.simonbinder.eu)
[![UI - Material 3](https://img.shields.io/badge/UI-Material%20Design%203-7B1FA2)](https://m3.material.io)

**RoboRef** is a match anomaly log and referee assistant built specifically for Head Referees at VEX Robotics competitions (**V5RC**, **VIQRC**, **VEX U**, and **VEX AI**).

RoboRef enables referees to quickly log rule violations, check a team's information, and synchronise notes seamlessly across devices in real-time.

RoboRef is available for Android on [Google Play](https://play.google.com/store/apps/details?id=app.roboref), for Amazon Fire OS tablets on the [Amazon Appstore](https://www.amazon.com/dp/B0HX677CQG), and on the web at [roboref.app](https://roboref.app).

---

## 📑 Table of Contents

- [Key Features](#-key-features)
- [Architecture & Tech Stack](#-architecture--tech-stack)
- [Repository Structure](#-repository-structure)
- [Prerequisites](#-prerequisites)
- [Getting Started & Running Locally](#-getting-started--running-locally)
  - [1. Flutter Client (`app/`)](#1-flutter-client-app)
  - [2. Sync & API Server (`RoboAppsServer`)](#2-sync--api-server-roboappsserver)
- [Building for Production](#-building-for-production)
  - [Using Automated Build Scripts](#using-automated-build-scripts)
  - [Manual Flutter Builds](#manual-flutter-builds)
  - [Deploying the Web PWA to Cloudflare](#deploying-the-web-pwa-to-cloudflare)
- [Configuration & Environment Variables](#-configuration--environment-variables)
- [Testing & Code Quality](#-testing--code-quality)
- [Versioning & Changelog](#-versioning--changelog)
- [Scheduled Updates & Periodic Maintenance](#-scheduled-updates--periodic-maintenance)
- [Contributing & AI Agent Guidelines](#-contributing--ai-agent-guidelines)

---

## ✨ Key Features

- ⚡ **Offline-First Resilience**: Full local persistence using **Drift** (SQLite). Referees can log notes, search matches, and inspect team histories without any network connection.
- 📝 **Fast Incident Logging**: Rapidly record rule infractions with rule codes (e.g. `G1`, `G12`, `S1`, `SG6`, `R4`), severity classifications (*Minor*, *Major*, *Warning*, *DQ*), match linkage, and referee notes.
- 🔍 **Prior Infraction History**: View cumulative incident histories for every team on the field prior to match start to spot repeat warnings or escalating patterns.
- 🏆 **Tournament & Division Schedules**: Ingest complete tournament schedules, division assignments, alliance pairings, and match field allocations.
- 🌐 **VEX Events API & CSV Ingestion**:
  - Direct live search and schedule ingestion via the official **VEX Events API v2** (`events.vex.com`).
  - Offline Tournament Manager (TM) team and match schedule CSV import for venues without internet access.
- 🔄 **Dual Sync Protocol**:
  - **Venue LAN Sync**: Connect to a local venue Raspberry Pi or laptop (`http://roboref.local:8080`) over local Wi-Fi / Ethernet without WAN access.
  - **Cloud Sync**: Global replication powered by Cloudflare Workers and D1 database.
- 📱 **Mobile-First Material Design 3**: High-contrast, touch-friendly UI designed for rapid handheld operation on the competition field with full dark/light theme support.

---

## 🏗 Architecture & Tech Stack

| Component | Technology | Purpose |
| :--- | :--- | :--- |
| **Frontend Client** | **Flutter** (Dart ^3.5.0) | Cross-platform mobile (Android, iOS) & Web/PWA client |
| **State Management** | **Riverpod** 3.x | Reactive state and dependency injection |
| **Client Storage** | **Drift** (SQLite) | Embedded, high-performance offline database |
| **Web Hosting Worker** | **Cloudflare Workers** | Minimal static asset & `/privacy` endpoint wrapper (`worker/`) |
| **Sync & API Server** | **RoboApps Server** (separate repo) | Universal Hono/TypeScript backend on Cloudflare Workers (D1) & Node.js/Raspberry Pi (SQLite) |

---

## 📂 Repository Structure

```text
RoboRef/
├── app/                  # Flutter client application
│   ├── android/          # Android platform files & gradle configuration
│   ├── ios/              # iOS platform files & Xcode workspace
│   ├── web/              # Web platform assets, manifest, and service worker
│   ├── assets/           # Application icons, fonts, privacy.md, and changeLog.md
│   └── lib/
│       ├── core/         # Network clients, themes, constants, and utilities
│       ├── database/     # Drift SQLite schemas, DAOs, and connection logic
│       └── features/     # Feature-first modules (incidents, matches, teams, settings, home)
├── worker/               # Minimal Cloudflare Worker for Web PWA static assets & /privacy
│   ├── index.ts          # Request router (/privacy + ASSETS fallback)
│   ├── privacy.ts        # Markdown-to-HTML renderer for app/assets/privacy.md
│   └── privacy.test.ts   # Node built-in test suite for the /privacy worker
├── scripts/              # Build and utility scripts
│   ├── build.ps1         # Automated Windows / PowerShell Flutter build script (CalVer + commit count)
│   ├── build.sh          # Automated Bash / Linux Flutter build script
│   ├── deploy.ps1        # Automated Web PWA build + deploy script for Cloudflare (test/live)
│   ├── deploy.sh         # Automated Linux / Bash Web PWA deploy script for Cloudflare
│   └── generate_icons.py # Icon generation pipeline for Android, iOS, and Web assets
├── cloudflare.config.ts  # Root Cloudflare configuration (Web PWA Static Assets + /privacy worker)
└── wrangler.config.ts    # Wrangler bundler settings (assetsDirectory) for cf CLI
```

---

## 📋 Prerequisites

Before getting started, make sure you have installed:

- **[Flutter SDK](https://docs.flutter.dev/get-started/install)** (`^3.5.0` or higher) with Dart `^3.5.0`
- **[Node.js](https://nodejs.org/)** (`v22.19+` LTS) and `npm`
- **Platform Toolchains** (depending on your target build):
  - **Android**: Android Studio & Android SDK (API 34+)
  - **iOS/macOS**: Xcode (macOS only)
  - **Web**: Google Chrome / Chromium

---

## 🚀 Getting Started & Running Locally

### 1. Flutter Client (`app/`)

Navigate to the `app/` directory and install Flutter dependencies:

```bash
cd app
flutter pub get
```

#### Run on Web (Chrome)
```bash
flutter run -d chrome
```

#### Run on Android Device or Emulator
```bash
flutter run -d android
```

#### Run on iOS Simulator (macOS)
```bash
flutter run -d ios
```

#### Code Generation (Drift Database / Models)
If you update database tables, DAOs, or queries, re-generate the Drift code:
```bash
cd app
dart run build_runner build --delete-conflicting-outputs
```

---

### 2. Sync & API Server (`RoboAppsServer`)

The universal sync, share, and VEX Events proxy server lives in the separate **RoboApps Server** repository (`RoboAppsServer`), deployable both to Cloudflare Workers (`/api/*` routes on `roboref.app` / `test.roboref.app`) and as a local Node.js / Docker venue server (`http://roboref.local:8080`).

---

## 📦 Building for Production

### Using Automated Build Scripts

RoboRef uses Calendar Versioning (**CalVer**, formatted as `YYYY.M.D`) paired with the Git commit count as the build number. Helper scripts in `scripts/` automatically format these flags:

#### Windows (PowerShell)
```powershell
# Build Android APK (default target: apk)
.\scripts\build.ps1 apk

# Build other Flutter targets
.\scripts\build.ps1 appbundle
.\scripts\build.ps1 web
.\scripts\build.ps1 windows
```

#### Linux / macOS (Bash)
```bash
# Build Android APK (default target: apk)
./scripts/build.sh apk

# Build other Flutter targets
./scripts/build.sh appbundle
./scripts/build.sh web
```

---

### Manual Flutter Builds

You can also run Flutter build commands directly from the `app/` folder:

```bash
cd app

# Android APK
flutter build apk --release

# Android App Bundle
flutter build appbundle --release

# Web PWA (outputs to app/build/web)
flutter build web --release

# iOS (requires macOS and Xcode)
flutter build ipa --release
```

---

### Deploying the Web PWA to Cloudflare

RoboRef deploys its **Flutter Web PWA** via Cloudflare Workers Static Assets (`cloudflare.config.ts` and `wrangler.config.ts` at the repository root), paired with a minimal Worker in `worker/` solely to render `/privacy` from `app/assets/privacy.md`. Backend `/api/*` traffic is routed to the standalone **RoboApps Server** Worker.

Ensure you are logged into the Cloudflare CLI (`npx cf auth login`) before deploying.

#### 1. Automated Build & Deploy Scripts

##### Windows (PowerShell)
```powershell
# Build Web PWA and deploy to Test environment (test.roboref.app)
.\scripts\deploy.ps1 test

# Build Web PWA and deploy to Live environment (roboref.app)
.\scripts\deploy.ps1 live

# Deploy existing app/build/web artifacts without rebuilding
.\scripts\deploy.ps1 test -SkipBuild
```

##### Linux / macOS (Bash)
```bash
# Build Web PWA and deploy to Test
./scripts/deploy.sh test

# Build Web PWA and deploy to Live
./scripts/deploy.sh live

# Deploy existing build without rebuilding
./scripts/deploy.sh test --skip-build
```

#### 2. Direct Cloudflare CLI (`cf`) Commands
```bash
# Test environment
npx cf deploy --mode test

# Live / Production environment
npx cf deploy --mode live
```

---

## ⚙️ Configuration & Environment Variables

### In-App Client Settings

Inside the RoboRef app under **Settings**:
- **Referee Display Name**: Configure referee display name. Active tournaments are selected from the Event List on the Home screen.
- **Sync Server Address**: Configure the sync server host (e.g. `https://roboref.app`, or `http://roboref.local:8080`). All VEX Events queries proxy securely through the sync server.

---

## 🧪 Testing & Code Quality

### Flutter Client Tests
```bash
cd app
flutter test
flutter analyze
```

### Web Worker Tests (`/privacy`)
```bash
npm run test:worker
```

---

## 📅 Versioning & Changelog

- **CalVer Scheme**: Releases follow `YYYY.M.D+<commit_count>` (e.g. `2026.8.27+1`).
- **In-App Changelog**: RoboRef dynamically renders release notes directly from [app/assets/changeLog.md](app/assets/changeLog.md) inside the application.
- **Fragment Workflow (`changelog.d/`)**: To avoid merge conflicts, add a `.md` fragment named `YYYY.M.D-<4chars>.md` (current unpadded CalVer date + 4 random lowercase alphanumeric characters, e.g. `changelog.d/2026.12.19-a7k3.md`, or via `npm run changelog:new -- "- **Topic**: Brief summary."`) containing `- **Topic**: Brief summary.` bullet line(s) inside [changelog.d/](changelog.d/) instead of editing `app/assets/changeLog.md` directly. Pending fragments are validated on pull requests (`npm run changelog:check`) and compiled into an `## Unreleased` section at the top of `app/assets/changeLog.md` automatically on merge to `main` (or manually via `npm run changelog:release`). Local/test builds (`scripts/build.ps1` / `scripts/build.sh` with `APP_ENV=local|dev|test|staging` or `--debug`/`--profile`, or `npm run changelog:stage`) preview pending fragments under **Unreleased**, while live/default Web and Android AAB release builds automatically replace `## Unreleased` with `YYYY.M.D+<buildNumber>` and clear staged fragments (you can also run `npm run changelog:stamp` directly). iOS builds (`ipa`/`ios`) skip changelog checks because the in-app Change Log is not present on iOS, and `AppEnvironment.production` never renders unreleased entries.

---

## 🔄 Scheduled Updates & Periodic Maintenance

Use this checklist to keep RoboRef's SDKs, dependencies, runtime binaries, platform toolchains, and VEX season data healthy over time.

| Cadence | What to Check |
| :--- | :--- |
| **Monthly / Before Releases** | Flutter SDK, Dart/Flutter dependencies, `drift_worker.js` + `sqlite3.wasm` (whenever `drift` updates), `cf` / `wrangler` / `workerd`, `npm audit` |
| **Per VEX Manual Update** | Rule codes, summaries, and manual links in `app/lib/features/rules/data/default_rules.dart` |
| **Annually (Spring / Post-Worlds)** | VEX season rollover (rulesets + RobotEvents season IDs), Android/iOS SDK & Gradle/Xcode updates, store privacy declarations, Cloudflare `compatibilityDate`, GitHub Actions versions, and companion `RoboAppsServer` maintenance |

### 1. Flutter & Dart SDK

```bash
flutter upgrade
flutter --version
cd app && flutter pub get && flutter analyze && flutter test
```

SDK-pinned transitive packages (such as `material_color_utilities` and `test_api`) stay aligned with the installed Flutter SDK and update automatically when you run `flutter upgrade`. Re-running `flutter analyze` and `flutter test` catches new lint rules or deprecations across `flutter`, `material_ui`, and `cupertino_ui`.

### 2. Flutter & Dart Package Dependencies (`app/pubspec.yaml`)

```bash
cd app

# Inspect outdated packages
flutter pub outdated

# Apply compatible upgrades within current constraints
flutter pub upgrade

# Upgrade major versions (review each package's changelog for breaking changes)
flutter pub upgrade --major-versions
```

If `drift` or `drift_dev` code generation changes (or database tables/DAOs are updated), regenerate `app/lib/database/app_database.g.dart`:

```bash
cd app
dart run build_runner build --delete-conflicting-outputs
```

### 3. Drift Web Worker & SQLite Wasm Binaries (`app/web/`)

Native builds (Android, iOS, desktop) bundle SQLite automatically through `package:sqlite3` v3's Dart Native Assets build hooks. Web builds cannot use native build hooks and instead load `app/web/sqlite3.wasm` and `app/web/drift_worker.js` at runtime (see [app/lib/database/connection/web.dart](app/lib/database/connection/web.dart)).

Whenever you upgrade `drift`, download **both** files together from the matching [`simolus3/drift` GitHub release](https://github.com/simolus3/drift/releases) (`drift-<version>`) so their WebAssembly FFI imports/exports remain ABI-matched:

#### Windows (PowerShell)
```powershell
$driftVersion = "2.36.0" # Match the resolved drift version in app/pubspec.lock
Invoke-WebRequest -Uri "https://github.com/simolus3/drift/releases/download/drift-$driftVersion/drift_worker.js" -OutFile "app/web/drift_worker.js" -UseBasicParsing
Invoke-WebRequest -Uri "https://github.com/simolus3/drift/releases/download/drift-$driftVersion/sqlite3.wasm" -OutFile "app/web/sqlite3.wasm" -UseBasicParsing
node --check app/web/drift_worker.js
```

#### Linux / macOS (Bash)
```bash
DRIFT_VERSION="2.36.0" # Match the resolved drift version in app/pubspec.lock
curl -fsSL "https://github.com/simolus3/drift/releases/download/drift-${DRIFT_VERSION}/drift_worker.js" -o app/web/drift_worker.js
curl -fsSL "https://github.com/simolus3/drift/releases/download/drift-${DRIFT_VERSION}/sqlite3.wasm" -o app/web/sqlite3.wasm
node --check app/web/drift_worker.js
```

### 4. Node.js & Cloudflare Worker Tooling (`cf`, `wrangler`, `workerd`)

At the repository root:

```bash
npm outdated
npm audit
npm install --save-dev cf@latest wrangler@latest
```

After updating, review the `"allowScripts"` block in [package.json](package.json) so its `workerd@<version>` entries match the versions resolved in `package-lock.json` (and prune old `workerd@...` entries that are no longer present in `package-lock.json`). Periodically review `compatibilityDate` in [cloudflare.config.ts](cloudflare.config.ts) and keep Node.js on an active LTS release (`v22.19+`, matching [.github/workflows/changelog.yml](.github/workflows/changelog.yml)).

### 5. Platform Toolchains, Store Compliance & CI Workflows

- **Android (`app/android/`)**: Keep the Gradle wrapper ([app/android/gradle/wrapper/gradle-wrapper.properties](app/android/gradle/wrapper/gradle-wrapper.properties)), Android Gradle Plugin (`com.android.application`), and Kotlin plugin (`org.jetbrains.kotlin.android`) in [app/android/settings.gradle](app/android/settings.gradle) current, and confirm `compileSdk` / `targetSdk` ahead of annual Google Play target API deadlines.
- **iOS (`app/ios/`)**: Keep Xcode, `IPHONEOS_DEPLOYMENT_TARGET`, annual Apple App Store SDK requirements, and App Privacy declarations ([app/ios/Runner/PrivacyInfo.xcprivacy](app/ios/Runner/PrivacyInfo.xcprivacy) and [app/ios/APP_STORE_PRIVACY.md](app/ios/APP_STORE_PRIVACY.md)) up to date.
- **GitHub Actions**: Periodically bump action versions (e.g. `actions/checkout`, `actions/setup-node`) and runner `node-version` in [.github/workflows/changelog.yml](.github/workflows/changelog.yml).

### 6. VEX Game Manuals, Season Rollovers & Companion Server

- **In-Season Game Manual Revisions**: Update rule codes, summaries, and manual version links in [app/lib/features/rules/data/default_rules.dart](app/lib/features/rules/data/default_rules.dart) when official VEX Game Manual updates are published.
- **Annual Season Rollover (Post-VEX Worlds)**: Add new season rulesets in [app/lib/features/rules/data/default_rules.dart](app/lib/features/rules/data/default_rules.dart), update active RobotEvents season ID mappings in [app/lib/features/event_data/services/vex_events_client.dart](app/lib/features/event_data/services/vex_events_client.dart), and run a corresponding dependency/season update pass on the companion **RoboApps Server** (`RoboAppsServer`) repository.

### 7. Post-Update Verification Checklist

```bash
# Root script & worker tests
npm run test:changelog
npm run test:worker

# Flutter analysis & tests (includes screen reader semantics)
cd app && flutter analyze && flutter test
```

Then run non-production builds and verify on `test.roboref.app` before promoting to live:

- **Windows**: `.\scripts\build.ps1 apk "--dart-define=APP_ENV=test"` and `.\scripts\build.ps1 web "--dart-define=APP_ENV=test"`
- **iOS (macOS + Xcode)**: `cd app && flutter build ipa --release`
- **Test Web Deploy**: `npm run deploy:test` (verify app loads, database initializes, and offline notes persist)

---

## 🤝 Contributing & AI Agent Guidelines

When modifying or extending RoboRef:

1. **Clean-Slate Architecture**: All code is built fresh with Flutter/Dart and TypeScript/Hono. Do not use legacy referee.fyi code.
2. **Offline-First Constraint**: All user interactions must function completely offline and sync gracefully when connectivity is re-established.
3. **Changelog Requirement**: Any user-facing change (UI adjustments, features, bug fixes) must be documented by adding a `YYYY.M.D-<4chars>.md` fragment file in [changelog.d/](changelog.d/) via `npm run changelog:new` (never editing `app/assets/changeLog.md` directly); see [changelog.d/README.md](changelog.d/README.md).
4. **AI Guidelines**: Review [AGENTS.md](AGENTS.md) for full context and instructions when using AI coding assistants.

---

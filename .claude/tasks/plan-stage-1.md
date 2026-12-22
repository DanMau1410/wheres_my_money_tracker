# Implementation Plan: Stage 1, `app-foundation`

> Source: [SPEC-app-foundation.md](../specs/SPEC-app-foundation.md), [WORKFLOW.md](../specs/WORKFLOW.md)
> Status: **proposed 2026-12-22, waiting for the developer's approval (I-2).** Nothing here is built before that.
> It lives apart from [plan.md](plan.md) while Stage 0 is open. When `v0.0.0` is released, it becomes `plan.md` and `todo.md`.

## Overview

Replace the template app with the MVVM skeleton: configuration and Supabase start-up, dependency injection, a four-destination shell, theme, English and Spanish, money, date and section types, and the test harness. No tables, no sign-in, no user-visible feature. Ends at `v0.1.0`.

## Your decisions (the default applies if you only approve)

| Question | Default |
|---|---|
| Flutter 3.50.4 came out on 2026-12-21; the project pins 3.47.6 | **Stay on 3.47.6** for this stage. Upgrading needs you to upgrade Flutter on your laptop. Asked again in the Stage 2 plan |
| App name "Where's My Money" / "¿Dónde está mi dinero?" and the purple seed colour | **Keep both** |

## Decisions taken

- **Packages**, all already in SPEC.md's Tech Stack: `supabase_flutter`, `provider`, `go_router`, `flutter_localizations`, `intl`. Latest on 2026-12-22: 2.18.6, 6.1.6, 18.2.1 and 0.20.3, all inside the spec's ranges. There is no `supabase_flutter` 3 yet.
- **`cupertino_icons` is removed:** nothing uses it.
- **Release builds are HTTPS-only for Dart too:** `AppConfig` rejects a non-`https` URL in release. Android's network security config doesn't cover Dart's HTTP. The zone flag `#flutter.io.allow_http: false` is added only if a test shows it still blocks plain HTTP on 3.47.6. SPEC-app-foundation changes in the same PR.
- **Android gets `INTERNET` in the main manifest** (a release build has no network without it), in the same slice as the HTTPS check.
- **Merging:** work is built and reviewed on branches, but merges into `dev` only after the Stage 0 PR is merged ([WORKFLOW.md](../specs/WORKFLOW.md#2-the-stage-loop)).

## Tasks

Order: T1, then T2, T3 and T4 in parallel (one subagent and worktree each), then T5. Every PR needs `flutter` and `rules`, a review by a non-author, and a security review where noted.

### T1: Contract slice (orchestrator)
Packages, `l10n.yaml` with both arb files, `Result`, `Command`, `AccountSection`, `testing/app.dart`. Also: `distributionSha256Sum` for Gradle, and untrack the five `.idea/` files (they stay on disk).
- [ ] AC-FND-8 and AC-FND-10
- [ ] A wrong Gradle checksum fails the Android build (tried once, reverted)
- **Verify:** `docker build --target ci .` (dependencies and Android change)
- **Security:** yes (dependencies, Android). Check each new package's publisher and what it adds to the lockfile.
- **Files:** `pubspec.*`, `l10n.yaml`, `lib/l10n/`, `lib/utils/result.dart`, `lib/utils/command.dart`, `lib/domain/`, `testing/`, `android/gradle/`, tests · **Depends on:** approval · **Scope:** M

### T2: Lane A, values
`parseCents`, `formatCents`, the date helpers, `MoneyText`.
- [ ] AC-FND-6, AC-FND-7, AC-FND-9
- **Verify:** `flutter test test/utils`
- **Security:** yes (input parsing): the whole abuse table from the spec is a test.
- **Files:** `lib/utils/money.dart`, `lib/utils/dates.dart`, `lib/ui/core/money_text.dart`, tests · **Depends on:** T1 · **Scope:** S

### T3: Lane B, start-up
`AppConfig`, the missing-configuration screen, `dependencies.dart`, `main.dart`, the HTTPS rule and `INTERNET`. The template's counter test goes away with the counter.
- [ ] AC-FND-2
- [ ] In release, a non-`https` URL stops start-up with a developer-facing message, and no Supabase call is made
- **Verify:** `flutter test`; `docker build --target ci .`
- **Security:** yes (network, config). Only the publishable key is ever read.
- **Files:** `lib/config/`, `lib/main.dart`, `android/app/src/main/AndroidManifest.xml`, tests · **Depends on:** T1 · **Scope:** S

### T4: Lane C, shell
Router, shell, theme, `LoadingView`, `ErrorView`.
- [ ] AC-FND-3, AC-FND-4, AC-FND-5
- **Verify:** `flutter test test/ui test/routing`
- **Security:** no. `redirect` allows everything until `auth`, and the shell shows no data.
- **Files:** `lib/routing/`, `lib/ui/core/`, their arb keys, tests · **Depends on:** T1 · **Scope:** M

### T5: Integration
`main.dart` uses the real router.
- [ ] AC-FND-1 (web) and AC-FND-4 (browser back), checked in Chromium on port 3000
- [ ] The `web` image renders with no CSP violations
- [ ] AC-FND-12: coverage at least 80%
- **Verify:** `docker build --target web --build-arg APP_ENV=staging .` and `tool/smoke_web.sh`
- **Security:** yes (the first build that carries the staging URL and publishable key into the app).
- **Files:** `lib/main.dart`, tests · **Depends on:** T2, T3, T4 · **Scope:** S

### Checkpoint: stage close
Dependency check, security review of `git diff main...dev`, `version: 0.1.0+2`, stage PR, brief I-3 with the Stage 2 plan.

## What you'll need to do

- **Before building:** approve this plan. No accounts, secrets or settings.
- **At stage close:** merge, tag `v0.1.0`, approve, publish. Then on the phone, **in this order**:
  1. Install `v0.1.0` over `v0.0.0` without uninstalling. This is AC-OPS-11's upgrade install and AC-FND-11.
  2. Only then run the debug build (AC-FND-1). It's signed differently, so the release has to be uninstalled first.

## Risks

| Risk | Impact | Mitigation |
|---|---|---|
| A package needs a newer Android SDK or Gradle plugin than the image has | Medium | T1 runs the full Docker gate before any lane starts |
| The web app needs a CSP change for `supabase_flutter` | Low | T5 checks the console; every change is recorded with its reason |
| AC-FND-11 is only testable after the tag | Low | A failure is fixed and released as `v0.1.1` |

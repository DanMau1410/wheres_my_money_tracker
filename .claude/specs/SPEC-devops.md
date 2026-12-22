# Module Spec: `devops`

> Depends on: — · Used by: every module · Delivery: Stage 0 (`v0.0.0`), plus production at launch (`v1.0.0`)
> Status: approved 2026-12-22 · Slices 1 and 2 merged (PRs #3, #4, #5)

## Objective

Make the repo reproducible and gated before any feature code exists:
- one Docker toolchain shared by the laptop and CI
- required CI checks
- a local Supabase project
- a staging environment with automatic migration deploys, and production at launch
- tag-driven releases
- pinned supply chain

The app itself stays the `flutter create` template in this stage.

## Scope

**In**
- **Toolchain pin:**
  - `pubspec.yaml` `environment: flutter: 3.47.6`, so `flutter pub get` refuses any other Flutter version
  - the Dockerfile's `ARG FLUTTER_VERSION=3.47.6` must match; a mismatch fails `pub get` inside Docker, so the pin checks itself
  - `version: 0.0.0+1`
- **Docker:**
  - `Dockerfile` stages:
    - **`toolchain`:** `ubuntu:24.04` pinned by digest; OpenJDK 21 from apt; Flutter cloned at the `FLUTTER_VERSION` tag from `github.com/flutter/flutter` and checked against `FLUTTER_COMMIT`; Android command-line tools from `dl.google.com`, checked against a pinned SHA-256; platform and build-tools preinstalled; a non-root user whose UID/GID come from build args
    - **`ci`:** from `toolchain`; copies the repo and runs: `flutter pub get --enforce-lockfile` → `dart format --output=none --set-exit-if-changed .` → `flutter analyze --fatal-infos` → `flutter test --coverage --exclude-tags integration` → `tool/check_coverage.sh 80` → `flutter build web` → `flutter build apk --debug`
    - **`ci-report`:** `FROM scratch` holding `coverage/lcov.info`, so CI exports coverage from the same build
    - **`build-web`:** `flutter build web --release --no-web-resources-cdn --dart-define-from-file=config/APP_ENV.json` (`APP_ENV` = `staging` or `prod`); CanvasKit is served from the image, so the CSP can stay `'self'`
    - **`web`:** `nginxinc/nginx-unprivileged:stable-alpine` pinned by digest, port 8080; `docker/nginx.conf` falls back to `index.html` for unknown paths (go_router) and sends `Content-Security-Policy` (with `frame-ancestors 'none'`), `X-Content-Type-Options: nosniff` and `Referrer-Policy: strict-origin-when-cross-origin`
  - `.dockerignore` keeps secrets and machine-local files out, so the build context matches a fresh clone: `.git`, `.dart_tool/`, `build/`, `coverage/`, `.idea/`, `.claude/`, `config/local.json`, `**/.env`, `**/.env.*` (except `.env.example`), `supabase/.temp/`, `supabase/.branches/`, `**/key.properties`, `android/local.properties`, `android/.gradle/`, `android/gradlew`, `android/gradlew.bat`, `android/gradle/wrapper/gradle-wrapper.jar`, `**/*.jks`, `**/*.keystore`, `**/*.p12`, `**/*.pem`, `**/*.key`, `ios/`, `macos/`, `linux/`, `windows/`
- **Scripts** in `tool/` (the same scripts run locally and in CI):
  - `secret_scan.sh`: both scans for [SECURITY.md](SECURITY.md#secrets), and the only home of their patterns; exits non-zero on any hit and prints file names only
  - `check_coverage.sh MIN`: reads `coverage/lcov.info`, excludes generated l10n, fails below MIN%
  - `check_pins.sh`: fails if any workflow `uses:` isn't pinned to a 40-character SHA, any `FROM` isn't pinned by digest, or the Dockerfile's `FLUTTER_VERSION` differs from the pubspec pin
- **CI** `.github/workflows/ci.yml`:
  - triggers: `pull_request` to `dev`/`main`, plus pushes to them
  - `permissions: contents: read`, no secrets
  - **Job `flutter`:**
    - `docker buildx build --target ci-report`, with no layer cache; coverage exported as an artifact. A runner builds the toolchain in about 1.5 min, while uploading the GitHub Actions cache took 5–11 min per run (measured on PR #4, 2026-11-20), and the `ci` layers change with every commit
    - `tool/secret_scan.sh`, `tool/check_pins.sh`
    - PR-title Conventional Commits check, a shell regex on the title: `^(feat|fix|docs|style|refactor|perf|test|build|ci|chore|revert)(\([a-z0-9-]+\))?!?: .+`
    - `docker build --target web --build-arg APP_ENV=staging`, then a smoke test with `curl`: `/` and `/journal/42` return 200 with the headers above
  - **Job `rules`:**
    - Supabase CLI 3.7.0 on the runner → `supabase start` → `supabase db lint --fail-on warning --ignore '42883:extensions.grant_pg_net_api_access(name, regprocedure[])'` (a false positive in Supabase's own `extensions` function, which fails an empty database) → `supabase db advisors --fail-on warn` → `supabase test db` (both `--fail-on` flags default to `none`, which prints findings and passes)
    - when `test/integration/` exists: `flutter test --tags integration` inside the `toolchain` image with `--network host` (added by the first module that has integration tests)
- **Local Supabase project** from `supabase init`:
  - `supabase/config.jsonc` (what CLI 3.7.0 writes): project id `wheres-my-money-tracker`; auth `site_url` `http://localhost:3000`, with that URL in the redirect allow list; local emails go to `local_smtp` (the CLI v3 name); `api.auto_expose_new_tables` is `false`, so a table needs an explicit `grant`, as on hosted projects
  - `supabase/seed.sql` (empty for now)
  - `supabase/tests/000_rls_guard.test.sql`: in the schemas the Data API exposes (`public`, `graphql_public`), fails if any table has RLS disabled, any view lacks `security_invoker = true`, or any function is `security definer`
- **Environments and config:**
  - `config/local.example.json` (placeholders), `config/staging.json` and `config/prod.json` (public URL + publishable key, each filled once its project exists; `prod.json` keeps placeholders until launch)
  - keys: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` (`auth` adds `GOOGLE_WEB_CLIENT_ID`)
  - `.gitignore` is Flutter's app template plus:
    - `config/local.json`
    - `.env` and `.env.*`, except `.env.example` (the Supabase CLI v3 reads env files from both `supabase/` and the root)
    - `key.properties`, `*.jks`, `*.keystore`, `*.p12`, `*.pem`, `*.key`
    - `supabase/.temp/` and `supabase/.branches/`
- **CD** `.github/workflows/deploy-db.yml`:
  - push to `dev` → `supabase db push --remote=PROJECT_REF --password … --yes` with environment `staging` (CLI v3: no `link` step, and changes to a hosted project need `--yes`)
  - secrets are scoped to that environment
  - the `main` → production half is added at [launch](#launch-production)
- **Release** `.github/workflows/release.yml`, on a tag `v*` pushed by the developer, in the `toolchain` image. The job runs in environment `production`, so it waits for the developer's approval before the signing secrets are used:
  - `flutter build apk --release --build-number=RUN_NUMBER --dart-define-from-file=config/APP_ENV.json`, where `APP_ENV` is `staging` for `v0.*` and `-rc.N` tags and `prod` for every other tag; it fails if that file still has placeholders. Signed with the upload key passed as a BuildKit secret or step env, never a layer
  - the `build-web` output zipped
  - both attached to a **draft** GitHub Release for the developer to publish
- **Android:**
  - `android/app/build.gradle.kts` release `signingConfig` reads `key.properties` locally or env vars in CI; a debug build never needs them
  - `android/app/src/debug/` network security config allows cleartext only to `127.0.0.1` and `localhost`, for `adb reverse` to the local stack
  - nothing under `src/main` or `src/release` allows cleartext
- **Dependabot** `.github/dependabot.yml`: `pub`, `github-actions` and `docker`, weekly, one dependency per PR, with a 7-day cooldown.

**Developer setup** (interventions; agents write the brief with exact steps):

| What | Needed by |
|---|---|
| Staging is the free Supabase project `finance_tracker` (ref `quvwdefoeysoxhjpzxrw`, `us-east-1`), created 2026-12-22; its URL and publishable key are public | done |
| Create a scoped Supabase access token limited to that project, with Project Settings: Read and Connection Pooling: Read. `deploy-db` needs it to look up the pooler host. A full-access token is never used | `deploy-db` first run |
| GitHub environment `staging` (deployment branch `dev`) with `SUPABASE_ACCESS_TOKEN`, `SUPABASE_PROJECT_REF`, `SUPABASE_DB_PASSWORD` | `deploy-db` first run |
| Upload keystore made with `keytool`, kept outside the repo and backed up in a password manager. Losing it means phones must uninstall and reinstall; app data lives on the server | `release` first run |
| GitHub environment `production` (tags `v*`, required reviewer: the developer) with `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD` | `release` first run |
| Add `rules` to the required checks in both rulesets (`flutter` is there since 2026-11-20) | after the `rules` job is green |

The first five fit in one brief at the start of the stage. None of them blocks writing the workflows, the Supabase project files or the signing config.

<a id="launch-production"></a>
**Launch: production** (before `v1.0.0`, or before the first install on a family phone if that comes sooner)
- **Developer:**
  - make room for the project (SPEC.md, KI-4), then create `wmmt-production`
  - add deployment branch `main` and the three `SUPABASE_*` secrets to the `production` environment
- **Agents:**
  - fill `config/prod.json`
  - add the `main` trigger to `deploy-db.yml`, with environment `production` (waits for the developer's approval)
- Staging data isn't copied over: production starts empty, and the allowlist is entered again.

**Out:**
- app code beyond the template (`app-foundation`)
- tables and migrations other than the RLS guard
- Google, SMTP and auth hook config (`auth`)
- web hosting, publishing images to a registry, Play Store tracks

## Interface exposed to other modules

- **Check names:** `flutter` and `rules`. Rulesets depend on these names, so they never change.
- **Test tag:** `integration` marks repository tests that need the local stack; they run in `rules`.
- **Config contract:** `AppConfig` reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` (plus `GOOGLE_WEB_CLIENT_ID` from Stage 2, added by `auth`) from `--dart-define-from-file=config/ENV.json`. New keys are added to all three config files in the same slice.
- **Migrations:** every module adds SQL under `supabase/migrations/` and pgTAP under `supabase/tests/`. Merging to `dev` deploys to staging. From launch, merging to `main` deploys to production after approval.
- **Scripts:** `tool/secret_scan.sh` is the project's secret scan, and modules don't duplicate it.

## Security

- **Trust boundaries:** GitHub Actions (public repo, PRs from forks possible), GitHub environment secrets, the Supabase hosted projects, Docker images.
- **Controls:**
  - PR workflows use `pull_request`, never `pull_request_target`, and get no secrets
  - secrets exist only in the `staging` environment (branch `dev`) and the `production` environment (`v*` tags, plus `main` from launch); the release job runs in `production`
  - `production` needs the developer's approval. Agents share the developer's `gh` login, so not approving it themselves is a rule they follow, not something GitHub enforces
  - Actions are pinned by SHA and base images by digest
  - `.dockerignore` and BuildKit secrets keep secrets out of image layers
- **Abuse cases:**
  - a fork PR edits a workflow to print secrets → there are none to print
  - a moved Action tag or image tag brings in new code → SHA and digest pins, enforced by `check_pins.sh`
  - a key is committed or baked into an image → `secret_scan.sh` in CI, plus AC-OPS-8

## Acceptance criteria

1. **AC-OPS-1:** changing `environment: flutter` in `pubspec.yaml` to another version makes `flutter pub get` fail locally and in `docker build --target ci .`.
2. **AC-OPS-2:** `docker build --target ci .` passes on a clean checkout.
3. **AC-OPS-3:** a deliberately mis-formatted Dart file fails `docker build --target ci .` at the format step, locally and in CI (throwaway PR, closed unmerged).
4. **AC-OPS-4:** a PR to `dev` runs `flutter` and `rules`, and both are green.
5. **AC-OPS-5:** throwaway PRs (closed unmerged) prove three failures:
   - a canary file containing one of the first secret scan's plain-word patterns (`tool/secret_scan.sh`) fails `flutter` at the secret scan (a key-shaped fake could be blocked by GitHub push protection before CI sees it)
   - the PR title `update stuff` fails the title check
   - an unpinned `uses: actions/checkout@v4` fails `check_pins.sh`
6. **AC-OPS-6:** `supabase test db` passes locally and in `rules`. A local, uncommitted migration that creates a `public` table without RLS, a `public` view without `security_invoker`, or a `security definer` function in `public`, makes the guard test fail.
7. **AC-OPS-7:** the `web` image runs as a non-root user. `GET /` and `GET /journal/42` both return 200 with `index.html`, and both responses carry the three security headers (CI smoke test).
8. **AC-OPS-8:** with a dummy `config/local.json`, `android/key.properties` and `supabase/.env` in the working tree, none of them appears in any image stage (`find` inside the `ci` and `web` images), and `docker history` shows no secret values.
9. **AC-OPS-9:** the debug network security config allows cleartext only to `127.0.0.1` and `localhost`. `src/main` and `src/release` contain no cleartext permission and no `usesCleartextTraffic`.
10. **AC-OPS-10:** a push to `dev` runs `deploy-db` against staging and succeeds. **At launch:** a push to `main` waits for approval on `production`, then succeeds.
11. **AC-OPS-11:** pushing tag `v0.0.0` waits for approval on `production`, then creates a draft release with `app-release.apk` and `web.zip`. `apksigner verify --print-certs` shows the upload certificate. The APK installs on the phone; from `v0.1.0`, `adb install -r` upgrades over the previous build (`v0.0.0` is the first one signed with the upload key).
12. **AC-OPS-12:** every workflow declares `permissions: contents: read` (or narrower, except the release job's `contents: write`). No `pull_request` job references `secrets.`.
13. **AC-OPS-13:** GitHub shows Dependabot active for `pub`, `github-actions` and `docker`.
14. **AC-OPS-14:** a read-only `gh api repos/DanMau1410/wheres_my_money_tracker/rulesets` shows both rulesets with the required checks. `Main PR` allows merge commits.

## Tests

- CI itself: AC-OPS-2, AC-OPS-4, AC-OPS-7.
- Throwaway PRs, opened and closed by agents, linked from the slice's PR: AC-OPS-3, AC-OPS-5.
- `supabase/tests/000_rls_guard.test.sql`: AC-OPS-6.
- By agents, recorded in the PR: AC-OPS-1, AC-OPS-8, AC-OPS-9, AC-OPS-10, AC-OPS-13, and AC-OPS-11's signature check.
- By the developer at stage close: AC-OPS-11 (approval, publishing, phone install).
- Read-only `gh` calls: AC-OPS-12 (workflow files), AC-OPS-14.

## Delivery lanes

What's left of Stage 0. The three lanes share no files. AC-OPS-2, AC-OPS-7 and the laptop half of AC-OPS-1 were met in Slices 1 and 2 (evidence in `todo.md`).

| Lane | Work | Owns | ACs |
|---|---|---|---|
| Before the lanes | commit the new specs; replace the `dev_rules` references in `tool/secret_scan.sh`, `.gitignore` and `.dockerignore`; drop the `REVIEW.md` ignore; the Docker half of the version-pin check; the throwaway PR | those files | AC-OPS-1, AC-OPS-3, AC-OPS-5 |
| A: Supabase (migration lane) | `supabase init`, guard test, then the `rules` job | `supabase/`, `.github/workflows/ci.yml` | AC-OPS-4, AC-OPS-6 |
| B: Android | debug cleartext config, release signing, tested with a throwaway keystore made outside the repo | `android/` | AC-OPS-8 (key files), AC-OPS-9 |
| C: Delivery | `deploy-db.yml` and `release.yml`, written and reviewed before the secrets exist | those two files, `config/staging.json` | AC-OPS-10, AC-OPS-12 |
| Close | the first staging deploy, tag, release, Dependabot check | — | AC-OPS-11, AC-OPS-13, AC-OPS-14 |

C merges after B, because the release build needs B's signing config, and after the setup brief is done, because its first deploy runs on merge.

## Open questions

1. ~~Supabase CLI version to pin~~ **3.7.0**, the version installed on the laptop on 2026-12-22 (it was 3.2.0). Lane A checks every command here against `--help` before using it.
2. ~~Project names~~ Staging is `finance_tracker`. **Default** for production: `wmmt-production`. Any names work, since only the project refs go into secrets.

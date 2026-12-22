# Stage 0 Tasks: `devops`

> Plan: [plan.md](plan.md) · Spec: [SPEC-devops.md](../specs/SPEC-devops.md) · Developer's steps: [interventions.md](interventions.md)
> **Slices 1 and 2 are done. The rest was re-cut into lanes and approved on 2026-12-22 ([plan.md](plan.md)). Start at P1.**
> In the finished slices, `dev_rules §9` means [SECURITY.md](../specs/SECURITY.md), "you" is the developer, "Claude" is the agents, and REVIEW was the handoff file that PR descriptions replaced.

**Every task below also has to meet these,** so they aren't repeated in each one:
- the merge conditions in [WORKFLOW.md section 5](../specs/WORKFLOW.md#5-merging-into-dev): green CI on a head that contains `dev`, a code review and a security review by agents that didn't write it, and evidence per AC in the PR description
- `sh tool/secret_scan.sh` and `sh tool/check_pins.sh` pass before every push
- every throwaway file or migration is deleted once its failure is recorded

---

# To do

- [x] **Plan approved by the developer** (2026-12-22, in chat)

## Before the lanes (orchestrator)

### P1: Park the todo prototype

**Description:** The main checkout holds an uncommitted prototype and a running local stack that lane A needs out of the way ([plan.md, decision 1](plan.md#decisions)). In this order:
1. check that no other session is working in this folder
2. `supabase stop`, which keeps its data volumes
3. `supabase unlink`, so a bare `--remote` has no target
4. create the local branch `wip/todos-prototype` and commit only `lib/main.dart`, `pubspec.yaml`, `pubspec.lock` and `supabase/`
5. switch back to `dev`; the `.claude/` changes come along

**Acceptance criteria:**
- [x] `git show --stat wip/todos-prototype` lists the prototype's files and nothing from `.claude/`; the branch isn't on `origin`
- [x] On `dev`, `git status --short` shows only `.claude/` changes and leftover CLI state under `supabase/` (P2 ignores it)
- [x] No `supabase_*` container is running, and `supabase/.temp/project-ref` is gone

**Verification:**
- [x] `git status --short`, `git ls-remote --heads origin`, `docker ps`

**Dependencies:** plan approval
**Files:** none in `dev`
**Scope:** XS

### P2: Stale references, spec corrections, Docker half of the version pin

**Branch:** `fix/devops-prep`. It also carries this re-cut of `.claude/tasks/`.

**Description:**
- **`tool/secret_scan.sh`:** the comments point to SECURITY.md, and the exclusion for the deleted `.claude/dev_rules.md` goes. The patterns don't change.
- **`.gitignore`:** the comment points to SECURITY.md; the `REVIEW.md` block goes; add `supabase/.temp/` and `supabase/.branches/`.
- **`.dockerignore`:** the comment points to SECURITY.md.
- **Specs** ([plan.md, decisions 2, 3, 4 and 8](plan.md#decisions)):
  - SPEC-devops, SPEC-auth and SPEC.md: `supabase/config.toml` becomes `supabase/config.jsonc`
  - SPEC-devops: the `rules` job uses `supabase db lint --fail-on warning` and `supabase db advisors --fail-on warn`
  - SPEC-devops and SPEC.md: staging is `finance_tracker` (ref `quvwdefoeysoxhjpzxrw`); SPEC.md's current state is updated
  - SPEC-devops: AC-OPS-11's upgrade install is checked from `v0.1.0`
- **Version pin, Docker half:** in a scratch clone, set `environment: flutter: 3.48.0` and build the `ci` stage.

**Acceptance criteria:**
- [x] `grep -nE 'dev_rules|REVIEW' tool/*.sh .gitignore .dockerignore` prints nothing, and both scripts still pass
- [x] `docker build --target ci .` fails at `flutter pub get` with the wrong pin (AC-OPS-1, Docker half) and passes without it
- [x] The four spec corrections are in, and `grep -rn 'config\.toml' .claude/specs` prints nothing

**Verification:**
- [x] The commands above; CI green on the PR

**Dependencies:** P1
**Files:** `tool/secret_scan.sh`, `.gitignore`, `.dockerignore`, `.claude/specs/SPEC.md`, `.claude/specs/SPEC-devops.md`, `.claude/specs/SPEC-auth.md`, `.claude/tasks/`
**Scope:** M (small text edits)

### P3: Throwaway PR that proves four failures

**Description:** One PR into `dev`, cut from P2's branch so it tests the edited scan, closed unmerged. Wait for each run to finish before the next push, since a new push cancels the running one.

| Push | Change | Must fail at |
|---|---|---|
| 1 | a file with one of the scan's plain-word patterns | Secret scan |
| 2 | remove it; add a second workflow file, `workflow_dispatch` only, with `uses: actions/checkout@v4` | Pin check |
| 3 | remove it; set the PR title to `update stuff` before pushing | PR title |
| 4 | restore the title; mis-format a Dart file | Quality gate, at `dart format` |

**Acceptance criteria:**
- [x] Pushes 1–3 fail at their step (AC-OPS-5)
- [x] Push 4 fails at the format step (AC-OPS-3, CI half)
- [x] The PR is closed, its branch deleted, and the four run links are in P2's PR description, or in lane A's if P2 has already merged

**Verification:**
- [x] Read-only `gh run view` on each run

**Dependencies:** P2's branch pushed. Can run alongside the lanes
**Files:** none merged
**Scope:** XS

### Checkpoint: ready for lanes
- [x] P2 merged, and the push run on `dev` is green
- [x] Three worktrees cut from `origin/dev`, one per lane

---

## Lane A: Supabase (migration lane), `feat/devops-supabase`

> Read: SPEC-devops (local Supabase project, CI job `rules`), SECURITY.md (RLS policies) · Holds the local stack · One PR for A1 and A2

### A1: Local Supabase project and RLS guard test

**Description:**
- **`supabase init`** in the worktree. Don't copy anything from `wip/todos-prototype`.
- **`supabase/config.jsonc`:**
  - `project_id` is `wheres-my-money-tracker`, set by hand because `init` uses the folder name
  - `auth.site_url` is `http://localhost:3000`, and `additional_redirect_urls` holds that same URL
  - `local_smtp` stays as generated
  - remove the two refresh-token settings and their comment, which trip the secret scan; confirm the running auth container still has rotation on and a 10-second reuse interval
  - secrets only as `env()` references
- **`supabase/seed.sql`:** only a comment saying made-up data only.
- **`supabase/tests/000_rls_guard.test.sql`** (pgTAP), written first and seen failing. When it fails, the output names the table or view:
  - no table in `public` has RLS disabled
  - every view in `public` has `security_invoker = true`; a materialized view fails too, since it can't have it

**Acceptance criteria:**
- [x] `supabase test db` passes on a fresh stack. With a throwaway migration it fails and names the offender, once for a table without RLS and once for a plain view (AC-OPS-6, local half)
- [x] `supabase db lint --fail-on warning` and `supabase db advisors --fail-on warn` exit 0 on the fresh stack, and non-zero with a broken PL/pgSQL function and with that plain view
- [x] `sh tool/secret_scan.sh` passes with `supabase/config.jsonc` in the tree

**Verification:**
- [x] `flock /tmp/wmmt-stack.lock sh -c 'supabase db reset && supabase test db'`, with the output in the PR

**Dependencies:** P2
**Files:** `supabase/config.jsonc`, `supabase/seed.sql`, `supabase/tests/000_rls_guard.test.sql`, `supabase/.gitignore`, `supabase/README.md` (the last two generated)
**Scope:** S

### A2: CI job `rules`

**Description:** Add job `rules` to `ci.yml` (`ubuntu-latest`, `timeout-minutes: 20`). The name never changes, because the rulesets will depend on it.
1. checkout, pinned like the `flutter` job, with `persist-credentials: false`
2. `supabase/setup-cli` at the pinned SHA, `version: 3.7.0`
3. `supabase start`, excluding services the tests don't use (names from `--help`); keep `gotrue`, since it creates the `auth` tables
4. `supabase db lint --fail-on warning`
5. `supabase db advisors --fail-on warn`
6. `supabase test db`

**Acceptance criteria:**
- [x] The lane's PR shows `flutter` and `rules` green (AC-OPS-4; AC-OPS-6, CI half), with the `rules` job time recorded
- [x] `ci.yml` keeps `permissions: contents: read` and has no `secrets.` (AC-OPS-12)

**Verification:**
- [x] Read-only `gh pr checks`; `sh tool/check_pins.sh`

**Dependencies:** A1
**Files:** `.github/workflows/ci.yml`
**Scope:** XS

### Checkpoint A
- [x] Merged; the push run on `dev` is green with both jobs
- [x] The developer is told that I-1 step 6 (`rules` as a required check) is ready

---

## Lane B: Android, `feat/devops-android`

> Read: SPEC-devops (Android), SECURITY.md (App code, Secrets) · Contract: the four env vars in [plan.md](plan.md#lane-map) · Uses a throwaway keystore made outside the repo, never the developer's · One PR for B1 and B2

### B1: Debug-only cleartext to localhost

**Description:** `src/debug/res/xml/network_security_config.xml` allows cleartext only to `127.0.0.1` and `localhost`, and the debug manifest's `<application>` points at it. Nothing changes under `src/main`, and `src/release` isn't created.

**Acceptance criteria:**
- [x] The merged debug manifest references the config, and the config names only those two hosts
- [x] The merged release manifest has no `networkSecurityConfig` and no `usesCleartextTraffic` (AC-OPS-9)

**Verification:**
- [x] Both merged manifests under `build/app/intermediates/`, quoted in the PR
- [x] `grep -rn -i cleartext android/app/src/main` prints nothing

**Dependencies:** P2
**Files:** `android/app/src/debug/AndroidManifest.xml`, `android/app/src/debug/res/xml/network_security_config.xml`
**Scope:** XS

### B2: Release signing without a debug-key fallback

**Description:** In `android/app/build.gradle.kts`, the release `signingConfig`:
- reads `android/key.properties` if it exists, otherwise the four env vars from the contract
- stays unset when neither is there, so a release build is never signed with the debug key

Debug builds read neither. The template's signing `TODO` goes.

**Acceptance criteria:**
- [x] With the throwaway keystore, once through `key.properties` and once through env vars, `apksigner verify --print-certs` shows its certificate
- [x] With neither, no debug-signed release APK comes out
- [x] With dummy `android/key.properties`, `android/upload.jks`, `config/local.json` and `supabase/.env` in the tree, `find` in the `ci` and `web` images finds none of them, and `docker history --no-trunc` shows no secret value (AC-OPS-8)

**Verification:**
- [x] `flutter build apk --release`, then `~/Android/Sdk/build-tools/36.0.0/apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk`
- [x] `flock /tmp/wmmt-docker.lock docker build --target ci .` stays green with no key present

**Dependencies:** B1
**Files:** `android/app/build.gradle.kts`
**Scope:** S

### Checkpoint B
- [x] Merged; the push run on `dev` is green
- [x] The throwaway keystore and `key.properties` are deleted from the laptop

---

## Lane C: Delivery, `feat/devops-delivery`

> Read: SPEC-devops (CD, Release, Security) · Contract: the four env vars in [plan.md](plan.md#lane-map) · Both workflows are written and reviewed before any secret exists · One PR for C1 and C2, **merged last**

### C1: Staging config and `deploy-db.yml`

**Description:**
- **`config/staging.json`** (both values are public):
  - `SUPABASE_URL`: `https://quvwdefoeysoxhjpzxrw.supabase.co`
  - `SUPABASE_PUBLISHABLE_KEY`: `sb_publishable_lswUl30QHRGQ5awZ7sEXHQ_Qb1DF5rk`
- **`deploy-db.yml`:**
  - on `push` to `dev` only; `permissions: contents: read`; environment `staging`
  - `concurrency` for staging that never cancels a running deploy
  - checkout, `supabase/setup-cli` with `version: 3.7.0`, then `supabase db push --remote="$SUPABASE_PROJECT_REF" --password "$SUPABASE_DB_PASSWORD" --yes`, with the secrets passed as step env
  - if I-1 comes back with "no scoped tokens", or the token is refused: use the session-pooler connection string as `--remote`, with the pooler host from the dashboard's Connect panel, the ref and the URL-encoded password ([plan.md, decision 7](plan.md#decisions))

**Acceptance criteria:**
- [x] `deploy-db.yml` declares `contents: read`, runs only on `dev`, and names the project explicitly (AC-OPS-12)
- [x] `supabase db push --dry-run` against the local stack exits 0 with no migrations, which is what the first deploy will meet
- [ ] After the merge, `deploy-db` runs against staging and succeeds (AC-OPS-10, staging)

**Verification:**
- [x] The dry run under `flock /tmp/wmmt-stack.lock`, once lane A has merged
- [ ] Read-only `gh run view --log` on the first deploy

**Dependencies:** P2 to start; A, B and I-1 steps 1–5 to merge
**Files:** `config/staging.json`, `.github/workflows/deploy-db.yml`
**Scope:** S

### C2: `release.yml`

**Description:** On `push` of tags `v*`, one job in environment `production` with `permissions: contents: write`:
1. checkout and `setup-buildx`
2. pick `APP_ENV`: `staging` for `v0.*` and `-rc.N` tags, `prod` otherwise; stop if that config file still contains `REPLACE_WITH`
3. build the `toolchain` image with the runner's UID and GID
4. decode the keystore to `$RUNNER_TEMP/upload.jks`
5. in the toolchain container, with the keystore mounted read-only and the signing values as env vars: `flutter build apk --release --build-number="$GITHUB_RUN_NUMBER"` with that config file, then `apksigner verify`
6. build `build-web` with the same `APP_ENV` and zip its output to `web.zip`
7. `gh release create "$GITHUB_REF_NAME" --draft` with `app-release.apk` and `web.zip`
8. an `always()` step deletes the keystore

No step echoes a secret or uses `set -x`.

**Acceptance criteria:**
- [x] **Local rehearsal** after lane B merges: steps 2–6 run by hand in a scratch clone with a throwaway keystore give an APK that `apksigner verify --print-certs` ties to that keystore, and a `web.zip` with `index.html`
- [x] The placeholder check stops a `prod` build, since `config/prod.json` still has placeholders
- [x] `contents: write` is only on this job, `environment: production` is set, and the keystore cleanup runs even when the build fails (AC-OPS-12)

**Verification:**
- [x] Rehearsal output in the PR; `sh tool/check_pins.sh`
- [x] The first real run is S2, and the PR says so under "Not verified"

**Dependencies:** P2 to write; B merged to rehearse
**Files:** `.github/workflows/release.yml`
**Scope:** S

### Checkpoint C
- [x] I-1 steps 1–5 confirmed read-only before the merge: both environments with their branch and tag rules, the reviewer on `production`, and the names of the seven secrets
- [ ] Merged; the push run and the staging deploy on `dev` are green
- [x] Worktrees and lane branches removed

---

## Stage close

### S1: Evidence and the stage PR (orchestrator)

**Description:**
- `flutter pub outdated`, and the Flutter, base-image, Action and Supabase CLI pins against their latest releases; what isn't upgraded goes under Deferred findings with a reason and a review date
- a security review of `git diff main...dev` by an agent that built none of it
- both rulesets checked read-only for `flutter` and `rules` (AC-OPS-14)
- the stage PR `dev` → `main` with evidence for every AC, a rollback note and a title that passes the title check, such as `chore(devops): close stage 0`
- the Stage 1 (`app-foundation`) plan, so it goes out in the same brief
- brief I-2: merge, tag, approve, publish, install on the phone, confirm the keystore backup, decide on the Stage 1 plan

**Acceptance criteria:**
- [ ] The stage PR is green and lists AC-OPS-1 to AC-OPS-14, each with evidence or "after the tag"
- [ ] No critical or important security finding is open
- [ ] I-2 is in `interventions.md` and in chat

**Verification:**
- [ ] Read-only `gh pr checks` and `gh api repos/DanMau1410/wheres_my_money_tracker/rulesets/ID` for both rulesets

**Dependencies:** Checkpoints A, B and C; P3; I-1 step 6
**Files:** `.claude/`
**Scope:** S

### S2: Release `v0.0.0` (developer, through I-2)

**Description:** The developer merges the stage PR with a merge commit, pushes the tag `v0.0.0`, approves the `production` run, publishes the draft and installs the APK. A debug build already on the phone has to be uninstalled first, because its signature differs. Agents check the results read-only.

**Acceptance criteria:**
- [ ] The tag run waited for approval, then made a draft with `app-release.apk` and `web.zip`; agents confirm the upload certificate with `apksigner` before it's published (AC-OPS-11)
- [ ] The APK opens on the developer's phone
- [ ] GitHub shows Dependabot active for `pub`, `github-actions` and `docker` (AC-OPS-13)

**Verification:**
- [ ] Read-only `gh run view` and `gh release view v0.0.0`; the developer's reply for the phone

**Dependencies:** S1
**Files:** none
**Scope:** XS

### Checkpoint: Stage 0 done
- [ ] Every AC-OPS has its evidence, except AC-OPS-10's production half (launch) and AC-OPS-11's upgrade install (`v0.1.0`)
- [ ] `main` and `dev` both require `flutter` and `rules`
- [ ] SPEC.md's current state is updated

---

## Deferred findings

| Finding | Why it waits | Review |
|---|---|---|
| `INTERNET` permission is declared only in the debug and profile manifests, not in `src/main`. A release build may have no network access | The Stage 0 app makes no network calls. AC-FND-11 (release build against staging) needs it | Stage 1, T3 |
| The `flutter` job downloads Gradle plugins on every run and failed once on a Maven Central 429 (2026-12-22, PR #7). A re-run clears it | Seen once; a dependency cache costs more upload time than it saves (decision of 2026-11-20) | If it happens again |
| Android's network security config doesn't limit Dart's own HTTP, so HTTPS-only in release rests on the configured URL | Stage 0's app makes no network calls and release builds have no `INTERNET` permission | Stage 1, T3 |
| `gradle-wrapper.properties` has no `distributionSha256Sum` | The release build runs without the signing key (PR #9), so a tampered Gradle can't read it | Stage 1, T1 |
| The local auth defaults from `supabase init` are weak (no email confirmation, 6-character passwords, no re-check on password change, 1 s resend) | Local stack only; `auth` owns these settings and SPEC-auth sets the first two | Stage 2 plan, all four |
| The secret scan has no pattern for a literal SMTP password, SMS token or hook secret in `supabase/config.jsonc` | The config holds only `env()` references | Stage 2, before the SMTP settings land |
| `supabase db advisors` is marked for deprecation in favour of `supabase issues` | It works on the pinned 3.7.0 | Each stage's dependency check |
| The guard test can't see a `security_invoker` view built over a plain view in a private schema | No views exist yet, and it needs an explicit grant to leak | Stage 5, the first view |
| With auto-exposure off, `anon` and `authenticated` still get `truncate`, `references`, `trigger` and `maintain` on a new table, and `execute` on a new function through `PUBLIC`. `truncate` skips RLS. Staging's own default privileges weren't read either (the config only sets the local stack). And once `private` exists, a public `security_invoker` view or `begin atomic` function can wrap a `private` definer function past the guard, until `execute` is revoked from `public` by default | The Data API can't use the table leftovers, and no table or function exists yet | Stage 2 plan, before the first table: a default-privileges migration (ask first, it deploys to staging) |
| Five `.idea/` files are tracked although `.gitignore` lists the folder, `workspace.xml` among them | Harmless noise, outside this stage's lanes | Stage 1, T1 |
| Flutter 3.50.4 (stable since 2026-12-21) is newer than the pinned 3.47.6 | A day old at the stage close, and upgrading means upgrading the developer's laptop too | Stage 2 plan |
| `ubuntu:24.04` has a newer digest than the pin | Build container only. Dependabot proposes it once `dependabot.yml` is on `main` | Stage 1 close |
| Android command-line tools `15859902` are pinned; the newest archive listed is `17093898` (its channel wasn't checked) | Build tool, checksum-pinned, and Dependabot doesn't cover it | Stage 1 close |
| `cupertino_icons` 1.0.9 → 2.0.0, and the locked `meta` and `vector_math` are behind | Nothing uses `cupertino_icons`, so T1 removes it; T1 also re-resolves the lockfile | Stage 1, T1 |

---

# Done

## Before Slice 1 (developer), done

- Create the rulesets on GitHub:
  - `Dev PR`, targeting `dev`: PR required, squash only, block force-push and deletion
  - `Main PR`, targeting `main`: PR required, merge commits allowed, block force-push and deletion
- Commit `.claude/` on `docs/project-definition`, open a PR into `dev` and squash-merge it.
- Update your local `main` (it's behind `origin/main`).

Claude gives the exact commands, then checks both rulesets with a read-only `gh api` call.

---

## Slice 1: `feat/devops-gate`

> Before Task 1 (you): branch `feat/devops-gate` off the updated `dev`.

### Task 1: Spec corrections, Flutter pin, version, lockfile, `.gitignore`

**Description:**
- **Specs first** (plan.md › Architecture decisions):
  - SPEC.md: the Starting point lockfile line; Tech Stack gets the five Actions and Supabase CLI 3.2.0
  - SPEC-devops: CLI v3 forms (`db push --remote=REF --yes`, `[local_smtp]`, `db advisors`), config keys, AC-OPS-5's canary, the view guard, the release job's environment
  - SPEC-app-foundation and SPEC-auth: `GOOGLE_WEB_CLIENT_ID` moves to `auth`
- **pubspec.yaml:** `environment: flutter: 3.47.6`, `version: 0.0.0+1`, and a real `description`.
- **.gitignore:**
  - remove the `*.lock` line and the Flutter-framework-only entries (`/bin/cache/`, `/dev/…`, `/packages/…`)
  - add `config/local.json`, `supabase/.env` and `*.keystore` (`*.jks`, `key.properties` and `coverage/` are already there)
- `pubspec.lock` becomes tracked.

**Acceptance criteria:**
- [x] `flutter pub get` passes, and `git status` shows `pubspec.lock` as a new file
- [x] With the pin temporarily changed to `3.48.0`, `flutter pub get` fails (AC-OPS-1, local half), then the change is reverted
- [x] Each spec edit matches plan.md, and dev_rules §7/§8 still mirror SPEC.md's Boundaries

**Verification:**
- [x] `flutter pub get && flutter analyze --fatal-infos && flutter test`
- [x] Both secret scans print nothing
- [x] `git check-ignore -v pubspec.lock` prints nothing

**Dependencies:** none
**Files:** `pubspec.yaml`, `pubspec.lock`, `.gitignore`, `.claude/specs/SPEC.md`, `.claude/specs/SPEC-devops.md` (plus one-line edits in SPEC-app-foundation and SPEC-auth)
**Scope:** S

### Task 2: Dockerfile `toolchain` stage and `.dockerignore`

**Description:** `toolchain` stage:
- `FROM ubuntu:24.04@sha256:73b9…` (full digest from plan.md)
- `apt-get install --no-install-recommends` OpenJDK 21 (headless), git, curl, unzip, xz-utils, ca-certificates
- remove the image's `ubuntu` user and create `dev` from `ARG UID=1000` / `ARG GID=1000`
- Android command-line tools: Claude reads the current zip name and SHA-256 from developer.android.com, pins both in `ARG`s and checks them with `sha256sum -c`; `sdkmanager` accepts the licenses and installs `platform-tools`, `platforms;android-36`, `build-tools;36.0.0` and `ndk;28.2.13676358`
- Flutter: `ARG FLUTTER_VERSION=3.47.6` and `ARG FLUTTER_COMMIT=5fc346839b5d0eef006ed8404392afb4dfae428d`; a shallow clone at the tag, failing if `git rev-parse HEAD` differs
- analytics off for `flutter` and `dart`; `flutter precache --web --android`
- `USER dev`, `WORKDIR /app`

`.dockerignore` gets the spec's list.

**Acceptance criteria:**
- [x] The toolchain image builds, and `flutter --version` inside it prints 3.47.6 with commit `5fc3468`
- [x] `id -u` inside the image prints your UID (not 0), and `flutter doctor` shows the Android toolchain with licenses accepted
- [x] A wrong `FLUTTER_COMMIT` or SHA-256 fails the build (tried once each, then reverted)

**Verification:**
- [x] `docker build --target toolchain --build-arg UID=(id -u) --build-arg GID=(id -g) -t wmmt-toolchain .`
- [x] `docker run --rm wmmt-toolchain sh -c 'id -u && flutter --version && flutter doctor'`
- [x] Image size and first-build time recorded in REVIEW

**Dependencies:** Task 1
**Files:** `Dockerfile`, `.dockerignore`
**Scope:** S (but long-running)

### Task 3: `ci` stage, coverage script, `integration` tag

**Description:**
- **`ci` stage:** `FROM toolchain`; copy `pubspec.yaml` and `pubspec.lock`, then `flutter pub get --enforce-lockfile`; copy the rest. Then run, in order:
  1. `dart format --output=none --set-exit-if-changed .`
  2. `flutter analyze --fatal-infos`
  3. `flutter test --coverage --exclude-tags integration`
  4. `tool/check_coverage.sh 80`
  5. `flutter build web`
  6. `flutter build apk --debug`, with a BuildKit cache mount for `~/.gradle`
- **`tool/check_coverage.sh MIN`** (POSIX sh + awk):
  - sums `LF`/`LH` in `coverage/lcov.info`, skipping `lib/l10n/` files
  - prints the percentage, and exits 1 below MIN or when the file is missing
- **`dart_test.yaml`** declares the `integration` tag so `flutter test` doesn't warn about an unknown tag.

**Acceptance criteria:**
- [x] `docker build --target ci .` passes on a fresh clone (AC-OPS-2, local half)
- [x] A mis-formatted Dart file fails the build at the format step (AC-OPS-3, local half); reverted afterwards
- [x] `tool/check_coverage.sh` exits 1 on a missing file and when MIN is above the actual coverage, and 0 otherwise (tried with 101 and with 0)

**Verification:**
- [x] `git clone . SCRATCH/clone`, then `docker build --target ci SCRATCH/clone`
- [x] Both secret scans print nothing

**Dependencies:** Task 2
**Files:** `Dockerfile`, `tool/check_coverage.sh`, `dart_test.yaml`
**Scope:** S

### Checkpoint 1
- [x] Tasks 1–3 verified, and `git status` shows only the intended files
- [x] REVIEW written → you commit, open a PR into `dev` (no CI yet), squash-merge (PR #3, merged 2026-11-20)

---

## Slice 2: `feat/devops-ci`

### Task 4: `tool/secret_scan.sh` and `tool/check_pins.sh`

**Description:**
- **`secret_scan.sh`:** runs both dev_rules §9 scans exactly (file names only). Exits 1 if either prints anything.
- **`check_pins.sh`:** exits 1, naming the file and line, when:
  - a `uses:` in `.github/workflows/*.yml` isn't `@` followed by 40 hex characters (local `./` actions excepted)
  - a `FROM` in the Dockerfile has no `@sha256:` (stage references such as `FROM toolchain AS ci` excepted)
  - the Dockerfile's `FLUTTER_VERSION` differs from pubspec's `environment: flutter`

**Acceptance criteria:**
- [x] Both scripts exit 0 on the repo
- [x] Untracked throwaway files make them fail:
  - a canary with one of scan 1's plain-word patterns
  - a file named `x.keystore`
  - a workflow with `uses: actions/checkout@v4`
  - `FROM ubuntu:24.04`
  - a Flutter pin mismatch

  All throwaway files are deleted afterwards.

**Verification:**
- [x] `sh tool/secret_scan.sh; echo $status` and `sh tool/check_pins.sh; echo $status` (fish), before and after the throwaway files

**Dependencies:** Checkpoint 1
**Files:** `tool/secret_scan.sh`, `tool/check_pins.sh`
**Scope:** XS

### Task 5: `build-web` and `web` stages, `nginx.conf`, config placeholders, smoke script

**Description:**
- **`build-web` stage:** `FROM ci`, with `ARG APP_ENV`; refuses anything but `staging` or `prod`. Runs `flutter build web --release --no-web-resources-cdn --dart-define-from-file=config/$APP_ENV.json`.
- **`web` stage:** `FROM nginxinc/nginx-unprivileged:stable-alpine@sha256:f511…`; copies `build/web` and `docker/nginx.conf`; listens on 8080.
- **`docker/nginx.conf`:**
  - `try_files $uri $uri/ /index.html`
  - headers on every response (`always`):
    - CSP: `default-src 'self'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; connect-src 'self' https://*.supabase.co wss://*.supabase.co; frame-ancestors 'none'; base-uri 'self'; form-action 'self'`, tuned in the Chromium check below
    - `X-Content-Type-Options: nosniff`
    - `Referrer-Policy: strict-origin-when-cross-origin`
  - `server_tokens off`
- **Config:** `config/local.example.json`, `staging.json` and `prod.json` with placeholder values for `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Slice 5 fills in the real public values.
- **`tool/smoke_web.sh URL`:** `curl` checks that `/` and `/journal/42` return 200 with the three headers.

**Acceptance criteria:**
- [x] `docker run` of the `web` image, then `tool/smoke_web.sh http://localhost:8080`, passes (AC-OPS-7)
- [x] Chromium at `http://localhost:8080` (checked on :8088, since a local `flutter` dev server held :8080) renders the template app, and the console shows no CSP violations; every CSP change from the draft above is recorded in REVIEW with its reason
- [x] `docker run --rm wmmt-web id -u` is not 0
- [x] With dummy `config/local.json`, `android/key.properties` and `supabase/.env` present, `find` inside the `ci` and `web` images finds none of them (AC-OPS-8)

**Verification:**
- [x] `docker build --target web --build-arg APP_ENV=staging -t wmmt-web .`
- [x] `docker run --rm -d -p 8080:8080 --name wmmt-web wmmt-web`, then the smoke script, then `docker stop wmmt-web`
- [x] `docker build --target web --build-arg APP_ENV=nope .` fails

**Dependencies:** Checkpoint 1
**Files:** `Dockerfile`, `docker/nginx.conf`, `config/local.example.json`, `config/staging.json`, `config/prod.json`, `tool/smoke_web.sh`
**Scope:** M (6 small files)

### Task 6: `ci.yml` job `flutter`, plus `dependabot.yml`

**Description:**
- **`.github/workflows/ci.yml`:**
  - on `pull_request` and `push` to `dev` and `main`
  - `permissions: contents: read`; `concurrency` per ref, cancelling in-progress PR runs
  - **job `flutter`** (`ubuntu-latest`, `timeout-minutes: 30`):
    1. checkout
    2. `tool/secret_scan.sh` and `tool/check_pins.sh`
    3. on PRs only: the title check, with the title passed through `env: PR_TITLE`
    4. setup-buildx; build-push with `target: ci-report`, `outputs: type=local,dest=out`, the GHA cache (`mode=max`), and the runner's UID/GID as build args (cache, UID/GID and `out/` changed in the follow-up below)
    5. upload `out/lcov.info` as the `coverage` artifact
    6. build the `web` image (`APP_ENV=staging`, `load: true`), run it and run `tool/smoke_web.sh`
- **Dockerfile:** add the `ci-report` stage (`FROM scratch`, `COPY --from=ci /app/coverage/lcov.info /`).
- **`.github/dependabot.yml`:** `pub`, `github-actions` and `docker`, weekly, `target-branch: dev`, Conventional Commits prefixes (`build(deps)` for pub and docker, `ci(deps)` for github-actions).

**Acceptance criteria:**
- [x] The slice PR into `dev` shows `flutter` green; job time and cache hits recorded in REVIEW (AC-OPS-4, `flutter` half). PR #4: 17 min 11 s, all cold (first run). Push to `dev` after the merge: 15 min 16 s, also cold, since a push can't read a PR's cache. Of that, 8–13 min is uploading the layer cache (3.8 GB in use), and the web step re-runs the gate because `out/` lands in the build context. Fix proposed for the next PR
- [x] `ci.yml` meets AC-OPS-12: `contents: read`, and no `secrets.` anywhere
- Throwaway PRs that fail at the right step (AC-OPS-3, AC-OPS-5) → now P3
- GitHub lists the three Dependabot ecosystems (AC-OPS-13) → now S2: Dependabot reads `dependabot.yml` only from the default branch (`main`), so it starts when `dev` merges into `main` at the stage close, not after this slice's merge

**Verification:**
- Read-only `gh pr checks` / `gh run view` on each throwaway PR → now P3
- [x] `sh tool/check_pins.sh` passes locally

**Dependencies:** Tasks 4, 5
**Files:** `.github/workflows/ci.yml`, `.github/dependabot.yml`, `Dockerfile`
**Scope:** S

### Checkpoint 2
- Throwaway PRs closed → now P3
- [x] REVIEW → you commit, open the PR, squash-merge once green (PR #4, merged 2026-11-20)
- [x] You make `flutter` a required check in both rulesets (checked with `gh api`: both require `flutter` from GitHub Actions)

### Follow-up: `fix/devops-ci-speed`, drop the CI layer cache (approved 2026-11-20; merged as PR #5)

**Description:** PR #4's runs took 15–17 min. Most of that was uploading the GitHub Actions layer cache (5–11 min per run), while a runner builds the toolchain in about 1.5 min. Also, the gate wrote `out/lcov.info` into the checkout, so the web-image step's `COPY . .` missed the cache and the whole gate ran a second time.
- `ci.yml`:
  - remove `cache-from`/`cache-to` and the runner UID/GID step and build args
  - export `ci-report` to `${{ runner.temp }}`, outside the build context
- spec, decisions log and plan updated first

**Acceptance criteria:**
- [x] The fix PR's `flutter` run is green, and the web step shows the `ci` stage `CACHED` (no second gate run). Checked in the log of PR #5's run on 2026-12-22: `[ci 1/9]` to `[ci 9/9]` all `CACHED`
- [x] The job takes well under the old 15–17 min: 6 min 11 s on PR #5, 5 min 11 s on the push to `dev`
- [x] `check_pins.sh` and both secret scans pass; `ci.yml` still meets AC-OPS-12

**Files:** `.github/workflows/ci.yml`, `.claude/specs/SPEC-devops.md`, `.claude/specs/SPEC.md`, `.claude/tasks/plan.md`, `.claude/tasks/todo.md`
**Scope:** XS

### Carried over from Slice 2 (decided 2026-11-24)

- [x] **PR #5 double-check** (done 2026-12-22)**:** read-only `gh run view` on PR #5's `flutter` run. It's green, the web step shows `[ci 1/9]`–`[ci 9/9]` as `CACHED`, and the job time goes in the Follow-up above.
- The throwaway PR → now P3

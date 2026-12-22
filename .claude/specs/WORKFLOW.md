# Workflow: agents build, the developer decides

> Status: **approved 2026-12-22** · Replaces `.claude/dev_rules.md` (its security section is now [SECURITY.md](SECURITY.md); ask-first and never rules live only in [SPEC.md › Boundaries](SPEC.md#boundaries))
> Read this first in every building session.

"The developer" owns this repo. The **orchestrator** is the building session. A **lane agent** is a subagent the orchestrator starts for one slice.

## 1. Who does what

| Action | Agents | Developer |
|---|---|---|
| Write code, SQL, tests, specs, plans | ✔ | |
| Branches, worktrees, commits, pushes to feature branches | ✔ | |
| Open PRs; close their own PRs; delete their own merged branches | ✔ | |
| Squash-merge into `dev` when every [merge condition](#5-merging-into-dev) holds (this deploys migrations to staging through CD) | ✔ | |
| Open the stage PR `dev` → `main` | ✔ | |
| Start Docker Desktop and the local Supabase stack | ✔ | |
| Approve each stage's plan | | ✔ |
| Merge into `main`, push tags, approve `production` runs, publish releases | | ✔ |
| Rulesets, environments, secrets, repo settings | | ✔ |
| Accounts and dashboards (Supabase, Google Cloud, Gmail) | | ✔ |
| Anything on the phone; installs, `sudo` or `PATH` changes on the laptop | | ✔ |

**What enforces this:** the rulesets block direct pushes, force-pushes and deletion on `dev` and `main`, and any merge with a red check. The rest is a rule, not a lock: agents use the developer's own `gh` login, so GitHub can't tell them apart. Agents never merge into `main`, push a tag, or approve a deployment, even though the login could.

**Hosted Supabase:** agents may read this app's own project (migrations, advisors, logs, row counts). They never write to it through the connector, the CLI or the dashboard; the CD pipeline is the only path. The developer's account also holds an unrelated project: never query or change it.

## 2. The stage loop

One [stage](SPEC.md#stages) = one module. The aim is **one sitting for the developer per stage**, plus any account setup the module needs.

1. **Plan.** The orchestrator re-reads the module spec and writes `.claude/tasks/plan.md` and `todo.md`: slices, the lane map, a Security line per slice, and every intervention the stage will need. The developer approves once. Nothing is built before that.
2. **Setup brief.** Interventions known in advance go out right away in one brief, so they're done before a lane needs them.
3. **Contract slice.** The orchestrator alone lands what the lanes share: the module's "Interface" section as Dart (models, abstract repositories, failure enums), fakes in `testing/fakes/`, route paths, dependencies, known arb keys.
4. **Lanes.** Independent slices run in parallel (section 3).
5. **Integration slice.** Providers and routes wired to the real repositories, integration tests, and the web checks in Chromium.
6. **Stage close.** The orchestrator runs the dependency check and the security review of `git diff main...dev`, bumps `version:` to `0.STAGE.0+BUILD`, opens the stage PR with the evidence for every AC, and sends one brief: merge, tag, approve, phone checks. The next stage's plan goes in the same brief.

**While a brief is open,** agents continue with everything it doesn't block. The stage PR's head is `dev`, so work for the next stage may be built and reviewed on branches, but merges into `dev` only after the stage PR is merged.

**Specs first:** when a decision recorded in a spec changes, the spec changes in the same PR or earlier. An open question with a stated default isn't a blocker: agents use the default and list it in the plan.

## 3. Parallel lanes

**Go parallel when** two or more slices touch different files and neither needs the other's result. Each module spec has a **Delivery lanes** table to start from. Small or sequential work stays with the orchestrator, since a lane costs a cold start.

- **At most 3 lanes at once.** Merges are serial (about 6 minutes of CI each), so more lanes mostly wait.
- **One lane = one subagent, one git worktree, one branch** (`feat/MODULE-SLICE`, `fix/…`, `docs/…`) and one PR. Use a separate session instead only when the developer asks for one.
- **Every file has one owner** while lanes run. These belong to the orchestrator:
  - `.claude/`, `.github/`, `Dockerfile`, `tool/`
  - `pubspec.yaml`, `pubspec.lock`, `config/`
  - `lib/main.dart`, `lib/config/dependencies.dart`, `lib/routing/`
  - unless the plan gives one of them to a lane. Lanes may add arb keys, prefixed with their screen's name, to both arb files.
- **One migration lane at a time.** Only it writes `supabase/`. `supabase db push` rejects a migration older than the last one applied, so two lanes with migrations could break the staging deploy.

**Shared resources** have one holder at a time:

| Resource | Rule |
|---|---|
| Local Supabase stack (one project id, fixed ports) | the migration lane holds it; anyone else wraps the command in the lock below |
| Ports 3000 and 8080, the browser | the orchestrator, in the integration slice |
| `docker build --target ci .` | one at a time |
| Merging into `dev` | the orchestrator only |

```bash
flock /tmp/wmmt-stack.lock sh -c 'supabase db reset && supabase test db'
```

**A lane brief contains:** the goal and AC ids, the spec sections to read, the files it owns, the contract it builds against, the checks to run, and the Security line from the plan.

**A lane returns:** the branch, what it built, each AC with its evidence, the output of its checks, and anything it couldn't verify. If it's blocked or finds the contract wrong, it stops and reports. Lane agents never change a contract, merge, or contact the developer.

## 4. Checks

- **In a lane:** `dart format`, `flutter analyze --fatal-infos` and the tests for what it touched; `supabase db lint --fail-on warning --ignore '42883:extensions.grant_pg_net_api_access(name, regprocedure[])'` and `supabase test db` for SQL.
- **Before every push:** `sh tool/secret_scan.sh` and `sh tool/check_pins.sh`.
- **The full gate is CI** (`flutter`, `rules`), required on every PR. Run `docker build --target ci .` locally only when the Dockerfile, `tool/`, `android/` or dependencies change, or to reproduce a CI failure.
- **Tests come first:** an AC's test, or the abuse case, is written before the code that satisfies it.
- **Web ACs marked manual** are checked by the orchestrator in Chromium against the local stack, with the seed users. **Phone ACs** are batched into the stage-close brief.
- A box is ticked only after its check ran. What wasn't verified is said in the PR.

## 5. Merging into `dev`

The orchestrator squash-merges a PR when **all** of these hold:

1. `flutter` and `rules` (once Stage 0 adds that job) are green on a head that contains the current `dev` (`gh pr update-branch`, then wait for CI again).
2. An agent that didn't write the code reviewed the diff against the spec, and no critical or important finding is open.
3. A security review passed too, if the diff touches SQL, RLS, auth, workflows, Docker, Android config, dependencies or input parsing.
4. Every AC in the slice has evidence in the PR description.
5. Nothing in it is ask-first or outside the approved plan.

PRs merge one at a time. The orchestrator commits the slice's ticks in `todo.md` to that branch just before its final CI run. After the merge it checks that the push run on `dev` and the staging deploy are green, then removes the worktree and branch. If `dev` goes red, fixing or reverting it comes before any other merge.

**PR format**
- **Title:** Conventional Commits with the module id as scope, e.g. `feat(journal): add the entry editor`. It becomes the squash commit; no co-author trailer.
- **Description:** what and why (spec section, AC ids) · evidence per AC · a Security line · not verified · how to roll back. It ends with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- The PR description replaces the old `REVIEW.md` handoff.

## 6. Interventions

An intervention is the only way agents ask the developer for something. They ask **only** for:

- a plan approval or a stage close
- something from the developer's column in section 1
- an [ask-first](SPEC.md#boundaries) item
- a contradiction in the specs that has no default and changes what gets built
- a problem still failing after three different fixes
- **a security incident** (a secret in the repo, or one user's data visible to another): stop every lane and report at once

Before asking, agents finish what isn't blocked and combine open requests into one brief. The brief goes in chat **and** in `.claude/tasks/interventions.md`, open ones first.

**Format:** short enough to read in a minute, and complete without opening another file.

````markdown
## I-3 · Add the staging secrets

**Being built:** the workflow that applies database changes to staging after each merge (Stage 0, `devops`).
**Why you:** it needs your Supabase token and database password, which agents must never see.
**Blocked:** the first staging deploy. **Still running:** Android signing, the release workflow.

1. Store the token. The command asks for the value, so it never lands in your shell history.
   ```bash
   gh secret set SUPABASE_ACCESS_TOKEN --env staging
   ```
2. Store the database password the same way.
   ```bash
   gh secret set SUPABASE_DB_PASSWORD --env staging
   ```

**Expected:** `✓ Set Actions secret …` after each one.
**Then reply:** `I-3 done`. Agents check that both names exist, re-run the deploy and continue.
````

Rules for a brief:
- **Commands:** one per code block, in bash syntax that also works in the developer's fish shell (`"$(id -u)"` works in both). Real values, or UPPER_CASE names explained in the step; no `<placeholders>`.
- **Decisions:** give the options, a recommendation, and what happens with each.
- **Secrets** never go through chat, a file in the repo or a command's arguments.
- **After "done",** agents confirm it with a read-only check, say so if the result doesn't match, close the entry and resume.

## 7. Starting or resuming a session

1. Read this file, [SPEC.md](SPEC.md), [SECURITY.md](SECURITY.md) and the current module's spec, then `plan.md`, `todo.md` and `interventions.md`.
2. Compare them with reality: `git status`, `git worktree list`, `gh pr list`, the latest runs on `dev`. Where they disagree, reality wins; fix the files.
3. Check the tools: `flutter --version` matches the pin, Docker is running, `supabase --version` has the pinned major version.
4. Continue from the first unticked task whose dependencies are met. Never overwrite a plan that has unfinished tasks without asking.

The developer chooses the session's permission mode; agents never change it.

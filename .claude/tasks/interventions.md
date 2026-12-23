# Interventions

What agents need from the developer, open ones first. Format and rules: [WORKFLOW.md section 6](../specs/WORKFLOW.md#6-interventions).

## I-1 · Set the staging token, and require `rules`

**Being built:** the `rules` check, which runs the database lint, advisors and security tests on every PR (Stage 0, `devops`).
**Why you:** only you change secrets and rulesets.
**Blocked:** the first staging deploy (it failed on 2026-12-22) and the stage close. **Still running:** everything else.

**Do first: give the staging token a value.** The first deploy failed because `SUPABASE_ACCESS_TOKEN` reached the job empty. Nothing was changed on staging.

1. In [Access tokens](https://supabase.com/dashboard/account/tokens), delete `wmmt-staging-deploy` if it's there (its value can't be shown again). Generate a new one with that name, limited to the project `finance_tracker`, with **Project Settings: Read** and **Connection Pooling: Read**. Copy it, and note its expiry date.
2. In [Environments](https://github.com/DanMau1410/wheres_my_money_tracker/settings/environments), open **staging**, press the pencil next to `SUPABASE_ACCESS_TOKEN`, paste, and choose **Update secret**. Don't paste it into the chat.

**Then these** (numbered as in earlier messages):

6. **Do now: `rules` went green on `dev` on 2026-12-22.** Open [Dev PR](https://github.com/DanMau1410/wheres_my_money_tracker/settings/rules/27693808) and [Main PR](https://github.com/DanMau1410/wheres_my_money_tracker/settings/rules/27693785). In each, under "Require status checks to pass", add `rules` and save. In **Dev PR only**, also tick **Require branches to be up to date before merging**, so two changes that pass alone can't combine into a broken `dev`.

7. **Recommended, any time: close sign-ups on staging until Stage 2.** The URL and publishable key are public, and staging currently lets anyone create an account (read from its auth settings on 2026-12-22). In [Sign In / Providers](https://supabase.com/dashboard/project/quvwdefoeysoxhjpzxrw/auth/providers), turn off **Allow new users to sign up** and save. Stage 2 turns it back on together with the allowlist. Skipping this blocks nothing.

8. **Done and confirmed 2026-12-22** (a later push got no Supabase check). **Disconnect Supabase's GitHub integration.** Its app started posting "Supabase Preview" checks on this repo on 2026-12-22 (first seen on `0fa4b31`), so it's connected, and it could apply migrations or config to staging outside the deploy workflow. In [Project Settings › Integrations](https://supabase.com/dashboard/project/quvwdefoeysoxhjpzxrw/settings/integrations), find **GitHub** and disconnect `DanMau1410/wheres_my_money_tracker`.

9. **Before the tag `v0.0.0`: stop admins skipping the release approval.** Open [Environments](https://github.com/DanMau1410/wheres_my_money_tracker/settings/environments), choose **production**, untick **Allow administrators to bypass configured protection rules**, and save. Leave **Prevent self-review** unticked, or you couldn't approve your own tag.

10. **Before the tag `v0.0.0`: lock release tags.** Open [Rulesets](https://github.com/DanMau1410/wheres_my_money_tracker/settings/rules), then **New ruleset › New tag ruleset**. Name `Release tags`, enforcement **Active**, target **Include by pattern** `v*`, rules **Restrict updates** and **Restrict deletions** only, empty bypass list. Create it.

12. **Done 2026-12-23:** the todo prototype (PR 12) was merged into `dev`, and [PR 14](https://github.com/DanMau1410/wheres_my_money_tracker/pull/14) reverted it at your request. Staging never got its table.

13. **Recommended: delete one old deploy run.** [Run 51350773824](https://github.com/DanMau1410/wheres_my_money_tracker/actions/runs/51350773824) is from before the revert, so **re-running it would create the `todos` table on staging**. Open it, choose **⋯ › Delete workflow run**. GitHub keeps re-run available for 30 days. Don't press re-run on it.

**Then reply:** `token set` and `rules added`. Agents re-run the newest deploy (never one from before the revert) and check both rulesets.

**Steps 1–5, done 2026-12-22** (confirmed read-only): environment `staging` (branch `dev` only) with `SUPABASE_PROJECT_REF`, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`; environment `production` (`v*` tags only, your approval required) with the four `ANDROID_*` secrets; no repository-level secrets.

---

## Closed

None yet.

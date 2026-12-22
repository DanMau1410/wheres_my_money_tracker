# Interventions

What agents need from the developer, open ones first. Format and rules: [WORKFLOW.md section 6](../specs/WORKFLOW.md#6-interventions).

## I-1 · Set up staging, the signing key and the GitHub environments

**Being built:** the workflow that applies database changes to staging, and the one that builds the signed Android app (Stage 0, `devops`).
**Why you:** it needs your Supabase account, passwords agents must never see, and GitHub settings only you change.
**Blocked:** merging those two workflows, then the first release. **Still running:** the cleanup, local Supabase with the `rules` check, Android signing, and writing both workflows.

Run the commands from the repo folder and keep your password manager open. Do steps 1–5 now; step 6 comes later.

1. **Database password.** Staging is `finance_tracker`, the project you created on 2026-12-22. If you didn't save its database password, reset it at https://supabase.com/dashboard/project/quvwdefoeysoxhjpzxrw/database/settings and save it. Leave Supabase's own GitHub integration disconnected, or it could deploy migrations as well.

2. **Access token.** At https://supabase.com/dashboard/account/tokens, generate a token named `wmmt-staging-deploy`, limited to the project `finance_tracker`, with two permissions: **Project Settings: Read** and **Connection Pooling: Read**. If the page doesn't let you choose permissions, skip the token. A full-access one would also reach your other project, and agents have a way to deploy without it.

3. **Environment `staging`,** usable only from the `dev` branch. The last two commands ask for the value: the token from step 2 (skip that command if you have none), then the password from step 1.
   ```bash
   gh api -X PUT repos/DanMau1410/wheres_my_money_tracker/environments/staging -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
   ```
   ```bash
   gh api -X POST repos/DanMau1410/wheres_my_money_tracker/environments/staging/deployment-branch-policies -f name=dev
   ```
   ```bash
   gh secret set SUPABASE_PROJECT_REF --env staging --body quvwdefoeysoxhjpzxrw
   ```
   ```bash
   gh secret set SUPABASE_ACCESS_TOKEN --env staging
   ```
   ```bash
   gh secret set SUPABASE_DB_PASSWORD --env staging
   ```

4. **Upload key,** which signs every release. The command asks for a new password twice. Save that password **and** the file `wmmt-upload.jks` from your home folder in your password manager: if you lose either, every phone has to uninstall the app to get the next update.
   ```bash
   keytool -genkeypair -keystore "$HOME/wmmt-upload.jks" -alias upload -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Wheres My Money Tracker"
   ```

5. **Environment `production`,** usable only from `v*` tags and only after you approve (`111515316` is your GitHub user id). The last two commands both ask for the password from step 4.
   ```bash
   gh api -X PUT repos/DanMau1410/wheres_my_money_tracker/environments/production -F 'reviewers[][type]=User' -F 'reviewers[][id]=111515316' -F 'deployment_branch_policy[protected_branches]=false' -F 'deployment_branch_policy[custom_branch_policies]=true'
   ```
   ```bash
   gh api -X POST repos/DanMau1410/wheres_my_money_tracker/environments/production/deployment-branch-policies -f name='v*' -f type=tag
   ```
   ```bash
   base64 -w0 "$HOME/wmmt-upload.jks" | gh secret set ANDROID_KEYSTORE_BASE64 --env production
   ```
   ```bash
   gh secret set ANDROID_KEY_ALIAS --env production --body upload
   ```
   ```bash
   gh secret set ANDROID_KEYSTORE_PASSWORD --env production
   ```
   ```bash
   gh secret set ANDROID_KEY_PASSWORD --env production
   ```

6. **Later, when agents tell you `rules` is green:** open [Dev PR](https://github.com/DanMau1410/wheres_my_money_tracker/settings/rules/27693808) and [Main PR](https://github.com/DanMau1410/wheres_my_money_tracker/settings/rules/27693785). In each, under "Require status checks to pass", add `rules` and save. Any earlier, and every PR would wait for a check that doesn't exist yet.

7. **Recommended, any time: close sign-ups on staging until Stage 2.** The URL and publishable key are public, and staging currently lets anyone create an account (read from its auth settings on 2026-12-22). In [Sign In / Providers](https://supabase.com/dashboard/project/quvwdefoeysoxhjpzxrw/auth/providers), turn off **Allow new users to sign up** and save. Stage 2 turns it back on together with the allowlist. Skipping this blocks nothing.

**Expected:** each `gh api` command prints JSON with the name `staging`, `dev`, `production` or `v*`. Each `gh secret set` prints `✓ Set Actions secret …`, seven in all (six without the token).
**Then reply:** `I-1 done`, or `I-1 done, no scoped tokens` if you skipped step 2. After step 6: `rules added`. Agents check the environments, their rules and the secret names (never the values), then continue.

---

## Closed

None yet.

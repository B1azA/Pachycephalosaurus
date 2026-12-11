---
name: onboarding
description: >-
  Bootstrap a new image from this template: rename the project, enable
  Actions and Renovate, protect the branch, and reach a first green build.
  Use when forking the template or when setup has stalled.
---

# Onboarding

Take a fresh fork from "Use this template" to a green build on `main`.

Every step has two routes: a `gh` command and a by-hand walkthrough through the
GitHub website (or `git`). They do the same thing, so use whichever suits you —
the by-hand route is written for someone who has never opened these settings
before. Substitute your own `{owner}/{repo}` throughout.

This template is a **single-branch** fork. `main` is the only branch and the
production branch: a push to `main` publishes `:stable` and `:latest` directly.
There is no `stable` branch, no candidate channel and no promotion step.

## Before you start

- You need **admin** on the repository for every step below.
- For the `gh` route, run `gh auth login` and authenticate as that admin.
- **Two different Settings pages are involved.** Most steps are in the
  *repository's* settings — open your repository and click **Settings** in the
  top bar. The token in step 4 is in your *account's* settings — click your
  profile picture, top right. They look similar; check the sidebar heading.
- Only step 4 has no shortcut, because only you can mint a personal access
  token.

## 1. Rename the project

See the Quick start in [README.md](../../../README.md#quick-start). Three identity
sites, and `just test-contract` fails when they disagree.

## 2. Enable Actions

Without this no workflow runs at all, including the first build.

- **`gh`** — `gh api -X PUT repos/{owner}/{repo}/actions/permissions -F enabled=true -f allowed_actions=all`
- **By hand:**
  1. Open your repository and click the **Actions** tab.
  2. GitHub shows "Workflows aren't being run on this repository" with a green
     button. Click **I understand my workflows, go ahead and enable them**.
  3. To set the broader permission, go to **Settings → Actions → General**. Under
     **Actions permissions**, select **Allow all actions and reusable
     workflows**, then click **Save**.

## 3. Allow auto-merge

Renovate merges low-risk updates on its own, and it cannot without this.

- **`gh`** — `gh api -X PATCH repos/{owner}/{repo} -F allow_auto_merge=true`
- **By hand:**
  1. In your repository, click **Settings**.
  2. In the left sidebar, click **General**.
  3. Scroll down to **Pull Requests**.
  4. Tick **Allow auto-merge**. This section has no Save button; it applies
     immediately.
  5. **Automatically delete head branches** is optional. The template does not
     depend on it.

## 4. Create the Renovate token

The one step with no shortcut. Renovate uses this token to push branches and
open pull requests, so it needs to act as you.

Skip this step if you do not want Renovate. Without the secret the workflow logs
a skip and the run stays green; nothing else in the image depends on it.

### Create the token

1. On any GitHub page, click your profile picture in the top right, then
   **Settings**.
2. In the left sidebar, click **Developer settings**.
3. Under **Personal access tokens**, click **Tokens (classic)**.
4. Click **Generate new token**, then **Generate new token (classic)**.
5. Give it a **Note**, for example `renovate-your-repo`.
6. Set an **Expiration**. The default is 30 days. When it lapses, Renovate stops
   opening pull requests until you replace the secret, so pick a date you will
   notice.
7. Under **Select scopes**, tick:

   - **`repo`** — read and write the repository
   - **`workflow`** — update the files under `.github/workflows/`

8. Click **Generate token**.
9. **Copy the token now.** GitHub shows it once. If you lose it, generate
   another and replace the secret.

> A classic token carries every permission you have, on every repository you can
> reach. If you would rather not, create a fine-grained token instead, scoped to
> this repository, with **Contents: Read and write** and **Workflows: Write**.

### Store it as a secret

- **`gh`** — `gh secret set RENOVATE_TOKEN --repo {owner}/{repo}`, then paste the
  token when prompted.
- **By hand:**
  1. Back in your repository, go to **Settings → Secrets and variables →
     Actions**.
  2. Click **New repository secret**.
  3. Name it exactly **`RENOVATE_TOKEN`**.
  4. Paste the token into **Secret**, then click **Add secret**.

## 5. Protect `main`

Require the `validate` check, so nothing lands without passing shellcheck and
hadolint.

- **`gh`**:

  ```bash
  gh api -X PUT repos/{owner}/{repo}/branches/main/protection --input - <<'JSON'
  {
    "required_status_checks": {"strict": false, "contexts": ["validate"]},
    "enforce_admins": false,
    "required_pull_request_reviews": null,
    "restrictions": null
  }
  JSON
  ```

- **By hand:**
  1. **Settings → Branches** (newer repositories keep this under **Rules**).
  2. Click **Add branch protection rule**, or **Add classic branch protection
     rule**.
  3. **Branch name pattern**: `main`.
  4. Tick **Require status checks to pass before merging**.
  5. In the search box, type `validate` and select the **validate** check. It
     must be exactly `validate`. A check that has never run does not appear in
     the list — push something first if it is missing.
  6. **Require a pull request before merging** is optional. The template's
     convention is that `main` takes no direct pushes, but the setting is what
     enforces it.
  7. Click **Create**, or **Save changes**.

## 6. Create the labels

The shared label workflow uses the lifecycle set. When a label is missing, the
step that applies it fails, and the failure is easy to miss.

- **`gh`** — one call per label:
  `gh label create <name> --repo {owner}/{repo} --color <hex> --force`
  (`--force` updates a label that already exists, so the block is safe to
  re-run.)
- **By hand** — **Issues → Labels → New label**, then name, colour, and
  description, one at a time. Nine labels is tedious; the `gh` route is worth
  it here even if you did everything else by hand.

Required:

| Label | Colour |
|---|---|
| `1-triage` | `FBCA04` |
| `2-discussing` | `D876E3` |
| `3-human-queue` | `1D76DB` |
| `3-clanker-queue` | `0E8A16` |
| `4-review` | `0052CC` |
| `blocked` | `B60205` |
| `hold` | `6E7781` |

Optional: `area/ci`, `kind/bug`, `priority/p1` (all `ededed`), and GitHub's
defaults.

## 7. Enable issues

The issue templates in `.github/ISSUE_TEMPLATE/` only appear when issues are on.

- **`gh`** — `gh api -X PATCH repos/{owner}/{repo} -F has_issues=true`
- **By hand:**
  1. **Settings → General**.
  2. Scroll to **Features**.
  3. Tick **Issues**.
  4. Click **Save**.

## Verify

Run every check and compare against the values in this skill:

```bash
gh api repos/{owner}/{repo} --jq '{auto_merge: .allow_auto_merge, issues: .has_issues}'
gh api repos/{owner}/{repo}/actions/permissions
gh api repos/{owner}/{repo}/actions/permissions/workflow
gh api repos/{owner}/{repo}/branches --jq '.[].name'
gh api repos/{owner}/{repo}/branches/main/protection --jq '.required_status_checks.contexts'
gh secret list --repo {owner}/{repo}
```

Done when `main` exists and requires `validate`, `RENOVATE_TOKEN` is set, and a
push to `main` that changes more than documentation produces a green
`Build and Push Image` run and a `:stable` image. Documentation-only pushes are
skipped by `paths-ignore`.

## Failure modes

- **The first build never starts** — Actions were never enabled (step 2).
- **`validate` is not offered as a check** — it has never run. Push something
  that is not documentation-only and try again.
- **Renovate opens no pull requests** — the token is missing, expired, or lacks
  the `workflow` scope (step 4).

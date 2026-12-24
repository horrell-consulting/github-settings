# AGENTS.md

Terraform for the settings and rulesets of the repositories owned by the `horrell-consulting` organization. See [README.md](README.md) for the
baseline every repository gets and for day-to-day usage.

## Structure

```text
├── repos.yaml                  # Every managed repository and its per-repo options (plain data)
├── main.tf                     # yamldecode(repos.yaml) into local.repos; one module.repository per entry
├── imports.tf                  # for_each import block: adopts existing repositories on apply
├── providers.tf                # integrations/github, token from var.github_token (minted from the settings App in CI)
├── variables.tf                # owner (defaults to horrell-consulting), github_token (required, sensitive)
├── versions.tf                 # Terraform >= 1.16, integrations/github ~> 6.13; s3 backend on R2
├── .terraform-version          # Terraform version for CI and for local version managers
├── digger.yml                  # OpenTaco: one project at the root, its plan and apply steps
├── policy/                     # Deletion guard (Conftest), its tests, and allowed_deletes.json
├── MIGRATION.md                # How state moved from HCP Terraform to R2
├── outputs.tf                  # Managed repositories and their URLs; fails the plan on unknown options
├── modules/repository/         # The baseline: repository settings, security, Actions permissions, ruleset
├── scripts/new_repos.py        # Adds entries to repos.yaml for repositories that aren't managed yet
└── .github/workflows/
    ├── terraform.yml           # Shared terraform-validate and the deletion policy tests, gated by the `validate` job
    ├── opentaco.yml            # Plan on PRs, apply on merge (chorrell/workflows opentaco)
    ├── opentaco-drift.yml      # Nightly drift detection, and a keep-alive for the scheduled workflows
    ├── markdownlint.yml        # chorrell/workflows reusable markdownlint
    └── new-repos.yml           # Daily: runs new_repos.py and opens a PR on bot/new-repos (GitHub App auth);
                                # a failed scheduled run opens an issue (chorrell/workflows scheduled-failure-issue)
```

## Rules

- **Generate new entries with `scripts/new_repos.py`, don't write them by hand.** `description`, `homepage_url`,
  `topics`, `has_issues` and `has_discussions` are managed, so leaving one out resets it on the repository. The
  script copies the current values from GitHub and sets only what differs from the defaults in
  `modules/repository/variables.tf`. It can't know about CI, so add `required_status_checks` by hand.
- **Keep `repos.yaml` as plain data.** Quote strings that aren't simple words (the script uses JSON-style double
  quotes, which are valid YAML). A new option needs a variable in the module, a `try()` in `main.tf`, and an entry in
  `local.repo_options` and the script's `OPTIONS`.
- **The `new-repos` workflow proposes new repositories daily** as a PR from `bot/new-repos`. While that PR is open,
  later runs skip, so push edits (such as required checks) straight to its branch.
  The workflow is skipped until the GitHub App variable and secret exist; see the README's "Setup".
- **This repository is public and a portfolio piece.** Keep the history, issues and PRs free of secrets and of
  anything about private repositories. Those are managed separately, by `chorrell/github-settings`.
- **Managed repositories must be public.** The organization is on GitHub Free, which doesn't allow rulesets on private
  repositories, so an apply fails on a private entry.
- **Don't turn on `merge_queue` for this repository.** `opentaco.yml` has no `merge_group` trigger, so queued PRs
  would wait forever for the required `OpenTaco` check. Use it only where every required check runs in GitHub Actions with a `merge_group` trigger.
- **To keep a repository out, archive it.** The bot skips archived repositories and forks, and proposes anything else
  that isn't in `repos.yaml`, so dropping an entry from its PR only lasts until the next run.
- **Removing an entry never deletes a repository.** `prevent_destroy` makes the PR's plan fail instead. To stop
  managing one, open the PR that drops the entry, then run `terraform state rm 'module.repository["<name>"]'` from a
  laptop (it edits the state in R2) and re-run the PR's plan, which should show no changes. Merge it right away: until
  then, a run on `main` would import the repository again. A `removed` block can't target one `for_each` instance.
- **Archived repositories and forks are not managed.** Archived repositories are read-only, so an apply fails on them.
  Archive a repository only after removing it from `repos.yaml` and the state.
- **To make a private repository public, flip it first, then merge.** The provider sends `visibility` and
  `security_and_analysis` in one PATCH, and GitHub rejects it with `422 Secret scanning is not available for this
  repository` while the repository is still private. Open the `visibility: public` PR and check its plan, then run
  `gh repo edit horrell-consulting/<name> --visibility public --accept-visibility-change-consequences` and merge the PR right
  away. The merge's apply then only turns on secret scanning and push protection. Until the PR merges, any apply here
  makes the repository private again, so don't flip it while another PR is about to merge.
  - If the PR was merged first, its apply fails with that 422. Flip the repository, then re-run the apply (re-run the failed
    `opentaco` run from the Actions tab).
- **Every repository gets exactly one ruleset, `default-branch`, owned by Terraform.** Don't add rulesets or branch
  protection in the GitHub UI; put required checks in `required_status_checks` instead.
- **`zizmor / zizmor` is required on every repository** (`local.baseline_status_checks` in `main.tf`). Don't list it in
  `repos.yaml`. Before applying a new entry, make sure the repository has the zizmor stub from `chorrell/template-repo`,
  or its pull requests can't merge.
- **Read every PR's plan (OpenTaco's comment) before merging.** Merging applies it. Expect only the intended changes. A
  diff on `description`, `topics` or other per-repository fields means an entry is missing a value.
- **The Terraform version** is an exact version in `.terraform-version`. The Terraform workflows read this file, and mise
  can read it on a laptop. Dependabot does not update it. To upgrade, change the file in a PR and read the plan.
- **Don't apply from a laptop,** except to repair state. Merges apply, after review. `terraform plan` from a laptop
  (with `.envrc` loaded) reads the same R2 state as CI. See "Auto-apply workflow" below.
- This repository is managed by itself, so every change goes through a pull request and is squash-merged.
- Run `prek run --all-files` before pushing. It covers `terraform fmt`/`validate`/`tflint`, ruff (check and format)
  for `scripts/`, zizmor, gitleaks and markdownlint.
  zizmor is the workflow linter; actionlint isn't used because it rejects GitHub's `$/` self-repository `uses:`
  syntax ([rhysd/actionlint#711](https://github.com/rhysd/actionlint/issues/711)).
- Commits and PR titles use conventional commits (`feat: ...`, `chore(deps): ...`). Keep PR bodies short and focused
  on intent.

## Auto-apply workflow

State is in the Cloudflare R2 bucket `horrell-consulting-terraform-state`, at
`horrell-consulting-github-settings/terraform.tfstate`. The bucket holds nothing else, and its token can reach only
this bucket, because this repository is public. Plans and applies run in this repository's GitHub Actions with OpenTaco
(formerly Digger) in backendless mode; this replaced HCP Terraform in December 2026 (MIGRATION.md). A merge to `main`
is the deploy: it applies without a confirm. The PR is where review happens.

- **Every PR gets a plan,** posted by OpenTaco as a comment, and the `OpenTaco` check fails if the plan errors or the
  deletion guard fails. It's required, with `validate`, `markdownlint / Markdown Lint` and `pre-commit / pre-commit`.
  Dependabot PRs also fail if their plan has any change, so auto-merge only merges updates with empty plans.
- **Plan comments, drift issues and workflow logs are public.** They show the managed repositories' settings, which
  are public anyway. Secrets stay masked, and the token is a sensitive variable.
- **Pull requests from forks can't plan:** GitHub gives them no secrets, so `OpenTaco` fails and they can't merge.
  To take an outside contribution, push its commits to a branch here and open a new PR.
- **The provider's token is minted per run** from the settings GitHub App (`SETTINGS_APP_CLIENT_ID` and
  `SETTINGS_APP_PRIVATE_KEY`, Actions and Dependabot secrets). It has write access even for plans: with read-only
  Administration, GitHub leaves the merge settings and the rulesets' bypass actors out of its responses, so every plan
  showed them as changes. The provider takes it from `var.github_token`, never from `GITHUB_TOKEN`:
  OpenTaco's own `GITHUB_TOKEN` only sees this repository, so a provider using it would plan to create the others.
- **Deletion guards:**
  - `prevent_destroy` is on every resource in `modules/repository`, so a removed entry or a change that forces a
    replacement fails the plan. Replacing a ruleset would leave the branch unprotected for a moment and change its ID.
  - `prevent_destroy` only covers resources still in config. A PR that removes the guard, or renames a resource
    without a `moved` block, plans a plain destroy. `policy/deletes.rego` (run by the shared `plan-guard.sh`, which
    replaced HCP's `no-deletes` Sentinel policy) fails any plan that deletes or replaces a resource.
  - Before each apply, `plan-guard.sh` (from chorrell/workflows) refuses to run against empty state, backs the state up to
    `backups/horrell-consulting-github-settings/` in the bucket (kept and locked for 90 days, since R2 has no
    versioning), and checks a fresh plan.
- **To unmanage a repository,** use `terraform state rm` as in the rules above, not a delete.
- **To delete or replace something on purpose,** remove the `prevent_destroy` and add the address to
  `policy/data/allowed_deletes.json` in the same PR. Take both back out in a follow-up PR.
- **Drift:** `opentaco-drift.yml` plans nightly and opens an issue if the repositories' real settings no longer match.
  Its `keepalive` job re-enables it and `new-repos.yml` daily, since GitHub pauses scheduled workflows in a public
  repository after 60 days without activity.

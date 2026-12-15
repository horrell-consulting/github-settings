# github-settings

[![terraform](https://github.com/horrell-consulting/github-settings/actions/workflows/terraform.yml/badge.svg)](https://github.com/horrell-consulting/github-settings/actions/workflows/terraform.yml)
[![zizmor](https://github.com/horrell-consulting/github-settings/actions/workflows/zizmor.yml/badge.svg)](https://github.com/horrell-consulting/github-settings/actions/workflows/zizmor.yml)

Every repository in the `horrell-consulting` organization, including this one,
is configured by the Terraform in this repository. Settings, branch rulesets,
required checks and security features are code, reviewed in a pull request and
applied on merge by [OpenTaco](https://opentaco.dev) in GitHub Actions. New
repositories are onboarded by a bot.

## What every repository gets

Each repository listed in [`repos.yaml`](repos.yaml) gets the baseline in
[`modules/repository`](modules/repository):

- **Merging:** squash merges only, with the pull request title and description
  as the commit message. Auto-merge and "update branch" are on, and head
  branches are deleted after merging.
- **Default branch ruleset:** changes go through a pull request, with linear
  history, no force-pushes and no deletion. Review threads must be resolved.
  Repository admins can bypass it in an emergency.
- **Required checks:** `zizmor / zizmor` (GitHub Actions security audit) on
  every repository, plus each repository's own CI checks.
- **Security:** Dependabot alerts and security updates, and secret scanning
  with push protection.
- **Actions:** the default `GITHUB_TOKEN` is read-only and can't approve pull
  requests.
- **Housekeeping:** wikis and projects are off.

## How it works

```text
pull request ──► OpenTaco plan + deletion policy + CI ──► review ──► merge ──► backup ──► apply
                                                                   ▲
daily new-repos bot ──► pull request adding unmanaged repositories ─┘
```

1. A pull request gets a plan from [OpenTaco](https://opentaco.dev) (formerly
   Digger), posted as a comment. [Conftest](https://www.conftest.dev) checks
   the plan against a deletion policy in [`policy/`](policy). Both report as
   the `OpenTaco` check, which is required along with `validate`, markdownlint
   and pre-commit.
2. Merging to `main` backs up the state and applies a fresh plan without a
   confirm. The pull request is where review happens.
3. The [`new-repos`](.github/workflows/new-repos.yml) workflow runs daily and
   opens a pull request adding any repository that isn't archived, isn't a
   fork, and isn't in `repos.yaml` yet. Each entry copies the repository's
   current description, topics and settings, so the first apply changes only
   the baseline. Existing repositories are adopted with `import` blocks, not
   recreated.
4. A nightly run plans against `main` and opens an issue if a repository's
   settings were changed outside Terraform.

State lives in a Cloudflare R2 bucket used only by this repository. OpenTaco
runs in backendless mode: no server or extra GitHub App, just the workflow in
[`opentaco.yml`](.github/workflows/opentaco.yml). This replaced HCP Terraform in
December 2026; [MIGRATION.md](MIGRATION.md) records how.

## Design decisions

- **Nothing can be deleted by accident.** Merges apply unattended, so there
  are three independent guards: `prevent_destroy` on every resource, a
  [Rego policy](policy/deletes.rego) that fails any plan deleting or replacing
  a resource unless the pull request allows that address, and a state backup
  before every apply, kept and locked for 90 days. Removing a repository from
  `repos.yaml` fails the plan instead of deleting it.
- **The repository list is data, not HCL.** `repos.yaml` is read with
  `yamldecode`, so a bot can edit it safely and a `${` in a description is just
  text. A misspelled option fails the plan rather than being silently ignored.
- **GitHub Apps, not personal access tokens.** Terraform authenticates as an
  organization-owned GitHub App with only the permissions it needs. The bot
  uses a second, smaller app. Each run mints short-lived tokens: the bot's
  can only read metadata across the organization or write to this repository. Pull requests opened with an app token run CI,
  which `GITHUB_TOKEN` pull requests don't.
- **Public, but safe to be public.** No secrets are in the repository or its
  state: credentials are Actions secrets, and the app token is a sensitive
  variable. GitHub gives pull requests from forks no secrets, so an outside
  contribution can't run provider code with the app's key. The state bucket
  holds nothing else, and its token can reach only that bucket.
- **No merge queue here.** The module supports one (`merge_queue: true`), but
  a merge queue needs every required check to report on its temporary merge
  branch. The OpenTaco workflow runs on pull requests only, so a queued pull
  request here would wait for a check that never comes. Merge queues suit repositories
  whose required checks all come from GitHub Actions with a `merge_group`
  trigger.
- **Separate from my personal repositories.** My personal account has its own
  copy of this setup for private repositories. Keeping them apart gives each
  owner its own GitHub App, state and credentials, so a mistake in one can't
  reach the other.

## Usage

- **Change a setting:** edit `repos.yaml` or the module, open a pull request,
  read OpenTaco's plan comment, and merge.
- **Add a repository:** create it from
  [chorrell/template-repo](https://github.com/chorrell/template-repo), which
  provides the zizmor stub every repository requires. The bot proposes it
  within a day, or run the workflow from the Actions tab. Add its CI checks to
  `required_status_checks` in the bot's pull request before merging.
- **Keep a repository out:** archive it.
- **Stop managing a repository:** open the pull request that removes its
  entry, run `terraform state rm 'module.repository["<name>"]'` from a laptop,
  re-run the pull request's plan, and merge it right away.

`terraform plan` from a laptop reads the same state as CI, with the variables
in [`.envrc.example`](.envrc.example) loaded. Merging is the way to apply: a
laptop apply skips the deletion policy and the backup.

Run `prek run --all-files` before pushing. It covers `terraform fmt`,
`validate` and tflint, ruff for `scripts/`, zizmor, gitleaks and markdownlint.

## Setup

Done once; kept here so the setup can be reproduced.

1. **Terraform's GitHub App.** Create a GitHub App owned by the organization,
   with no webhook and these repository permissions: **Administration** read
   and write, **Dependabot alerts** read and write, **Contents** read,
   **Pages** read. Install it on all repositories.
2. **State bucket.** Create a Cloudflare R2 bucket used only by this
   repository, `horrell-consulting-terraform-state`. Add a lifecycle rule
   that deletes objects under `backups/` after 90 days, and a bucket lock rule
   on `backups/` with the same retention. Create an R2 API token with **Object
   Read & Write** on that bucket only.
3. **Actions secrets.** Add these as both Actions and Dependabot secrets,
   since Dependabot pull requests can only read Dependabot secrets:
   - `SETTINGS_APP_CLIENT_ID` and `SETTINGS_APP_PRIVATE_KEY`: the app from step 1
   - `R2_STATE_ACCESS_KEY_ID` and `R2_STATE_SECRET_ACCESS_KEY`: the token from step 2
   - `R2_STATE_ENDPOINT`: `https://<account id>.r2.cloudflarestorage.com`
4. **Bot app.** Create a second organization-owned GitHub App with no webhook
   and **Contents** and **Pull requests** read and write. Install it on all
   repositories. Add its client ID as the Actions variable
   `NEW_REPOS_APP_CLIENT_ID` and a private key as the Actions secret
   `NEW_REPOS_APP_PRIVATE_KEY`. If a scheduled run fails, it opens an issue,
   which the next successful run closes.

## License

[MPL-2.0](LICENSE)

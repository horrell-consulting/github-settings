# Moving off HCP Terraform

Done on 2026-12-15: the state was rebuilt in R2, the PR merged and applied no changes, and the first drift run found no
drift. Still to do: step 6, once HCP Terraform allows it.

This repository's plans and applies ran on HCP Terraform until December 2026, when they moved to GitHub Actions with
[OpenTaco](https://opentaco.dev) in backendless mode, and the state moved to a Cloudflare R2 bucket.
[AGENTS.md](AGENTS.md) describes the result; this file records how to get there.

The HCP state isn't carried over: it's rebuilt by importing every resource from the live repositories. Nothing is
created or destroyed. The import plan shows 15 imports (five resources for each of the three repositories) and two
changes to this repository: its ruleset moves to the new required checks, and its topics name OpenTaco instead of HCP
Terraform and Sentinel.

## 1. State bucket

In the Cloudflare dashboard, under **R2 object storage**:

1. **Create bucket** `horrell-consulting-terraform-state`: automatic location with no jurisdiction (the workflows use
   the default endpoint), Standard storage class, and no public access.
2. On its **Settings** page, under **Object Lifecycle Rules**, add a rule that deletes objects with the prefix
   `backups/` 90 days after upload. The prefix matters: without it the rule would delete the live state.
3. Under **Bucket lock rules**, add a rule for the prefix `backups/` with 90 days' retention. It stops anyone, the CI
   token included, deleting or overwriting a backup early. Only that prefix: a lock on the live state would block
   every apply.
4. Under **Account Details**, **Manage** API tokens and create an **Account API token** with **Object Read & Write**,
   applied to `horrell-consulting-terraform-state` only. Save the access key ID and secret access key in your password
   manager; the page shows them once.

A separate bucket keeps this public repository's token away from any other state: R2 tokens can be limited to
buckets, but not to a folder within one.

## 2. Secrets

Add these as both Actions and Dependabot secrets, piping each value from the password manager into
`gh secret set --app actions` and `--app dependabot`, so it's never printed:

- `R2_STATE_ACCESS_KEY_ID` and `R2_STATE_SECRET_ACCESS_KEY`: the token from step 1
- `R2_STATE_ENDPOINT`: `https://<account id>.r2.cloudflarestorage.com`
- `SETTINGS_APP_CLIENT_ID` and `SETTINGS_APP_PRIVATE_KEY`: the settings GitHub App (`horrell-consulting-terraform`)

## 3. Check the CI plan before importing

Re-run the PR's `opentaco` run. It plans against the still-empty state with the App token, so its comment must match
the local plan: 15 to import, 0 to add, 2 to change, 0 to destroy. A failing token step means the App lacks a
permission or isn't installed on every repository.

## 4. Import

From this branch, with `.envrc` loaded (`.envrc.example`):

```sh
terraform init
terraform plan    # expect: 15 to import, 0 to add, 2 to change, 0 to destroy
terraform apply   # the same plan
```

Applying the ruleset change now lets this PR merge on its new required checks. Then delete `imports-migration.tf` in
this PR and push. The PR's plan should show no changes.

## 5. Merge

Merge the PR, then check its `opentaco` run: the state is backed up to
`backups/horrell-consulting-github-settings/` and the apply reports no changes. Run `opentaco-drift.yml` once from
the Actions tab; it should find no drift.

## 6. Tidy up

- [ ] Take this repository off the HCP Terraform GitHub App's installation.
- [ ] Delete the `horrell-consulting-github-settings` workspace once HCP Terraform allows it. Don't reconnect it first:
  its state is out of date, so an apply from it would undo changes made since.

# One-off: rebuilds the state in R2 from the live repositories (MIGRATION.md). imports.tf already adopts each
# github_repository; these adopt the rest of the module's resources. Delete this file once the import apply is done.

locals {
  # Every repository has exactly one ruleset, default-branch (gh api repos/horrell-consulting/<name>/rulesets).
  migration_ruleset_ids = {
    ".github"       = 27227504
    doks-runners    = 27052035
    github-settings = 27227502
  }
}

import {
  for_each = local.repos
  to       = module.repository[each.key].github_repository_vulnerability_alerts.this
  id       = each.key
}

import {
  for_each = local.repos
  to       = module.repository[each.key].github_repository_dependabot_security_updates.this
  id       = each.key
}

import {
  for_each = local.repos
  to       = module.repository[each.key].github_workflow_repository_permissions.this
  id       = each.key
}

import {
  for_each = local.repos
  to       = module.repository[each.key].github_repository_ruleset.default_branch
  id       = "${each.key}:${local.migration_ruleset_ids[each.key]}"
}

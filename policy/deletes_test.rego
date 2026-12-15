# Run with: conftest verify --policy policy --data policy/data
package main

import rego.v1

ruleset := "module.repository[\"example\"].github_repository_ruleset.default_branch"

change(type, address, actions) := {
	"mode": "managed",
	"type": type,
	"address": address,
	"change": {"actions": actions},
}

test_delete_fails if {
	count(deny) == 1 with input as {"resource_changes": [change("github_repository_ruleset", ruleset, ["delete"])]}
}

test_replace_fails if {
	count(deny) == 1 with input as {"resource_changes": [change("github_repository_ruleset", ruleset, ["delete", "create"])]}
}

test_create_before_destroy_replace_fails if {
	count(deny) == 1 with input as {"resource_changes": [change("github_repository_ruleset", ruleset, ["create", "delete"])]}
}

test_update_passes if {
	count(deny) == 0 with input as {"resource_changes": [change("github_repository_ruleset", ruleset, ["update"])]}
}

test_create_passes if {
	count(deny) == 0 with input as {"resource_changes": [change("github_repository_ruleset", ruleset, ["create"])]}
}

test_forget_passes if {
	count(deny) == 0 with input as {"resource_changes": [change("github_repository_ruleset", ruleset, ["forget"])]}
}

test_allowed_delete_passes if {
	count(deny) == 0 with input as {"resource_changes": [change("github_repository_ruleset", ruleset, ["delete"])]}
		with data.allowed_deletes as [ruleset]
}

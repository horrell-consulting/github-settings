# Deletion guard, replacing the no-deletes Sentinel policy that HCP Terraform ran on this workspace. Nothing here is
# routinely replaced, so it fails any plan that would delete a managed resource, including a replace (delete then
# create, or create then delete). Imports, updates, creates and `removed { lifecycle { destroy = false } }` blocks (a
# "forget") still pass.
#
# An intended delete is allowed by adding the resource's address to data/allowed_deletes.json in the same PR, so the
# exception is reviewed with the change. Take it out again in a follow-up PR.
package main

import rego.v1

allowed := {address | some address in data.allowed_deletes}

deny contains msg if {
	some rc in input.resource_changes
	rc.mode == "managed"
	"delete" in rc.change.actions
	not rc.address in allowed
	msg := sprintf(
		"%s would be deleted or replaced (%s). If that's intended, add its address to policy/data/allowed_deletes.json in this PR.",
		[rc.address, concat(", ", rc.change.actions)],
	)
}

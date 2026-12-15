# The token comes from var.github_token. In CI, opentaco.yml mints it from the settings GitHub App for each run, with
# the App's write permissions even for plans: a read-only token doesn't see every setting. Locally, use your own:
# `export TF_VAR_github_token="$(gh auth token)"`.
#
# It's a required variable rather than the provider's GITHUB_TOKEN fallback on purpose. OpenTaco needs GITHUB_TOKEN
# for its own comments, and that token only sees this repository: the provider would get 404s for every other
# repository and plan to create them.
provider "github" {
  owner = var.owner
  token = var.github_token
}

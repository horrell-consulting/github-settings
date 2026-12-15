variable "owner" {
  description = "GitHub user or organization that owns the managed repositories."
  type        = string
  default     = "horrell-consulting"
}

variable "github_token" {
  description = "Token for the managed repositories: Administration, Dependabot alerts, Contents and Pages access on every repository. See providers.tf."
  type        = string
  sensitive   = true
  nullable    = false
}

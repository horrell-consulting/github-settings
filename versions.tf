terraform {
  required_version = ">= 1.16"

  required_providers {
    github = {
      source  = "integrations/github"
      version = "~> 6.13"
    }
  }

  # State lives in the R2 bucket horrell-consulting-terraform-state, which holds nothing else: this repository is
  # public, and its R2 token can reach only that bucket. The endpoint comes from AWS_ENDPOINT_URL_S3 and the R2 API
  # token from AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY, so nothing account-specific is committed. use_lockfile takes
  # the state lock with a conditional write to <key>.tflock. A PR plans and a merge applies, through OpenTaco in GitHub
  # Actions (.github/workflows/opentaco.yml).
  backend "s3" {
    bucket       = "horrell-consulting-terraform-state"
    key          = "horrell-consulting-github-settings/terraform.tfstate"
    region       = "auto"
    use_lockfile = true

    # R2 is S3-compatible but not AWS: skip the AWS-only checks.
    use_path_style              = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }
}

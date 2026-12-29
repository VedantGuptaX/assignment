# Plan-only override, so the code can be reviewed without an AWS account.
#
# Terraform merges *_override.tf files on top of the rest of the config. This one
# swaps the S3 backend for local state and gives the provider dummy credentials
# (with the startup API calls turned off), so init / validate / plan -refresh=false
# all work offline.
#
# For a real deployment: delete this file, export AWS creds, terraform init -reconfigure.

terraform {
  backend "local" {
    path = "terraform.tfstate"
  }
}

provider "aws" {
  access_key                  = "mock_access_key"
  secret_key                  = "mock_secret_key"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

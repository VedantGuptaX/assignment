# prod state lives in its own bucket so dev roles can be denied access to it.
# use_lockfile needs terraform >= 1.10. Overridden by plan_only_override.tf for local review.
terraform {
  backend "s3" {
    bucket       = "hotel-platform-tfstate-prod"
    key          = "prod/infra/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}

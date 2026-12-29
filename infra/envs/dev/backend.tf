# dev state. use_lockfile needs terraform >= 1.10 (S3 native locking, no dynamodb).
# Overridden by plan_only_override.tf for local review.
terraform {
  backend "s3" {
    bucket       = "hotel-platform-tfstate-dev"
    key          = "dev/infra/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}

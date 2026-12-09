terraform {
  backend "s3" {
    bucket       = "runway-tfstate-ashayelabs"
    key          = "bootstrap/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}

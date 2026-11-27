# AWS provider for the main stack; every resource gets these tags automatically.
provider "aws" {
  region = "ap-southeast-1"
  default_tags {
    tags = {
      Project   = "shopmesh"
      ManagedBy = "terraform"
      Stack     = "infra"
    }
  }
}

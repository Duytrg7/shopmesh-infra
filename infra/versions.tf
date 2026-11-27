# Terraform + provider versions, and WHERE the state lives (backend).
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "shopmesh-tfstate-d266d8c4" # created by bootstrap/ (backend blocks cannot use variables)
    key          = "infra/terraform.tfstate"   # path of the state file inside the bucket
    region       = "ap-southeast-1"
    encrypt      = true                        # encrypted when written
    use_lockfile = true                        # S3-native lock: a .tflock file exists while plan/apply runs
  }
}

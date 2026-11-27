# Bootstrap: creates the S3 bucket that will hold the Terraform state of infra/.
# Its own state stays LOCAL (chicken-and-egg: the bucket does not exist yet).
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"   # talks to the AWS API
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random" # generates a random suffix (no cloud calls)
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = "ap-southeast-1"
  default_tags {                   # added to every resource → easy to find and to track cost
    tags = {
      Project   = "shopmesh"
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}

# S3 bucket names are global across ALL AWS accounts → add a random suffix
resource "random_id" "suffix" {
  byte_length = 4                  # 4 bytes = 8 hex characters
}

resource "aws_s3_bucket" "tfstate" {
  bucket = "shopmesh-tfstate-${random_id.suffix.hex}"
}

resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled"             # keep every old version of the state → can roll back
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"     # encrypt the state at rest
    }
  }
}

resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true   # the state must never be public
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "state_bucket" {
  value = aws_s3_bucket.tfstate.bucket   # printed after apply; used by infra/ in step 4
}

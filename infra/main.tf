# Day 15: no resources yet – only read information, to prove the S3 backend works.
data "aws_caller_identity" "me" {} # who is running Terraform (account, user)
data "aws_region" "current" {}     # which region the provider uses

output "account_id" {
  value     = data.aws_caller_identity.me.account_id
  sensitive = true                 # hidden in plan/apply output (still stored in the state)
}

output "region" {
  value = data.aws_region.current.region
}

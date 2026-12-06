# Network for ShopMesh on AWS – EKS will run inside it later.
# Uses the community module instead of ~20 hand-written resources.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws" # downloaded from the public Terraform Registry
  version = "~> 6.0"

  name = "shopmesh"
  cidr = "10.0.0.0/16"                      # private IP range of the whole VPC (65,536 addresses)

  azs             = ["ap-southeast-1a", "ap-southeast-1b"] # 2 data centres: EKS needs at least 2 AZs
  public_subnets  = ["10.0.0.0/24", "10.0.1.0/24"]         # route to the internet via the Internet Gateway
  private_subnets = ["10.0.10.0/24", "10.0.11.0/24"]       # no inbound internet access (EKS nodes later)

  enable_nat_gateway = var.eks_enabled   # NAT only while EKS exists (~$0.059/h)
  single_nat_gateway = true              # one NAT for both private subnets (cheaper, less HA)
  enable_dns_hostnames = true  # machines get DNS names (EKS needs this)

  # Tags EKS reads later to know where to put internet-facing / internal load balancers
  public_subnet_tags  = { "kubernetes.io/role/elb" = "1" }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = "1" }
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnets
}

output "private_subnet_ids" {
  value = module.vpc.private_subnets
}

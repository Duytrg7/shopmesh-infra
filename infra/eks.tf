# EKS cluster for ShopMesh (Day 24). Everything here costs money while it exists,
# so it is switched by one variable:
#   terraform apply -var eks_enabled=true    → create NAT + EKS + nodes
#   terraform apply -var eks_enabled=false   → delete them, keep VPC / ECR / IAM

variable "eks_enabled" {
  description = "Create the EKS cluster and the NAT gateway (~$0.43/h together)."
  type        = bool
  default     = false # safe default: a forgotten -var never creates paid resources
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  create = var.eks_enabled

  name               = "shopmesh"
  kubernetes_version = "1.35" # same minor version as minikube

  # kubectl on the laptop reaches the API server over the Internet (auth = IAM)
  endpoint_public_access = true

  # the identity running Terraform (IAM user terraform-deployer) becomes cluster admin
  enable_cluster_creator_admin_permissions = true

  # The API server (in the AWS-managed VPC) must call istiod's webhook on the nodes.
  # The module opens only common ports (443, 4443, 6443, 8443, 9443, 10250, 10251) – not Istio's 15017.
  node_security_group_additional_rules = {
    ingress_istio_webhook = {
      description                   = "Control plane to istiod sidecar-injection webhook"
      protocol                      = "tcp"
      from_port                     = 15017
      to_port                       = 15017
      type                          = "ingress"
      source_cluster_security_group = true
    }
  }

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets # nodes live in private subnets, out via NAT

  # AWS-managed system components
  addons = {
    vpc-cni            = { before_compute = true } # Pod networking (Pods get VPC IPs) – needed before nodes
    kube-proxy         = {}                        # Service ClusterIP rules on each node
    coredns            = {}                        # DNS inside the cluster (cart → cart.<ns>.svc)
    eks-pod-identity-agent = { before_compute = true } # hands AWS credentials to Pods (Pod Identity)
    aws-ebs-csi-driver = {                             # PVC → EBS volume (Postgres, Redis)
      resolve_conflicts_on_create = "OVERWRITE" # adopt leftovers (module keeps objects on delete: preserve = true)
      pod_identity_association = [{
        role_arn        = aws_iam_role.ebs_csi.arn
        service_account = "ebs-csi-controller-sa" # only this ServiceAccount gets the role
      }]
    }
  }

  eks_managed_node_groups = {
    default = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = ["m7i-flex.large"] # 2 vCPU, 8 GiB, up to 29 Pods per node; Free plan allows only free-tier-eligible types
      min_size       = 2
      max_size       = 2
      desired_size   = 2

    }
  }
}

output "eks_cluster_name" {
  value = var.eks_enabled ? module.eks.cluster_name : "EKS disabled"
}

output "eks_kubeconfig_command" {
  description = "Run this once after apply to point kubectl at the cluster"
  value       = var.eks_enabled ? "aws eks update-kubeconfig --region ap-southeast-1 --name shopmesh --alias eks" : "EKS disabled"
}

# IAM role that ONLY the EBS CSI controller can use (EKS Pod Identity).
# Nodes block Pods from the instance metadata service (IMDS hop limit 1),
# so a Pod cannot borrow the node role – each Pod that needs AWS gets its own role.
resource "aws_iam_role" "ebs_csi" {
  name = "shopmesh-ebs-csi"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" } # trusted: the Pod Identity service
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.ebs_csi.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

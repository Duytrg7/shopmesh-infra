# Let GitHub Actions log in to AWS with short-lived OIDC credentials (no stored access keys).

# 1) Tell AWS to trust tokens signed by GitHub Actions
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com" # GitHub's token issuer
  client_id_list = ["sts.amazonaws.com"]                         # the "audience" the token is meant for
  thumbprint_list = [                                            # GitHub's certificate fingerprints
    "6938fd4d98bab03faadb97b34396831e3780aea1",
    "1c58a3a8518e8759bf075b76b750d4f2df264fcd",
  ]
}

# 2) Trust policy: WHO may assume the role → only main of Duytrg7/shopmesh-app
data "aws_iam_policy_document" "github_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"       # "subject" = which repo + branch asks
      values   = ["repo:Duytrg7@202534868/shopmesh-app@1454243179:ref:refs/heads/main"]
    }
  }
}

resource "aws_iam_role" "github_actions_ecr" {
  name               = "shopmesh-github-actions-ecr"
  assume_role_policy = data.aws_iam_policy_document.github_trust.json
  max_session_duration = 3600                                    # temporary credentials live 1 hour max
}

# 3) Permission policy: WHAT the role may do → push/pull the 4 ShopMesh repositories only
data "aws_iam_policy_document" "ecr_push" {
  statement {
    sid       = "Login"
    actions   = ["ecr:GetAuthorizationToken"]                    # docker login to ECR (cannot be limited per repo)
    resources = ["*"]
  }
  statement {
    sid = "PushPull"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
    ]
    resources = [for repo in aws_ecr_repository.app : repo.arn]  # only shopmesh/product|cart|order|frontend
  }
}

resource "aws_iam_role_policy" "ecr_push" {
  name   = "ecr-push"
  role   = aws_iam_role.github_actions_ecr.id
  policy = data.aws_iam_policy_document.ecr_push.json
}

output "github_actions_role_arn" {
  value = aws_iam_role.github_actions_ecr.arn                    # pasted into the CI workflow (step 3)
}

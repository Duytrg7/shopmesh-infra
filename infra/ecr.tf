# Private image registry (ECR): one repository per ShopMesh service.
locals {
  services = ["product", "cart", "order", "frontend"]
}

resource "aws_ecr_repository" "app" {
  for_each             = toset(local.services) # one repository per service: aws_ecr_repository.app["cart"], …
  name                 = "shopmesh/${each.key}"
  image_tag_mutability = "IMMUTABLE"           # a tag (commit SHA) can never point to different content later
  force_delete         = true                  # let "terraform destroy" remove it even with images inside (learning project)

  image_scanning_configuration {
    scan_on_push = true                        # basic vulnerability scan of every pushed image
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  for_each   = aws_ecr_repository.app          # one policy per repository created above
  repository = each.value.name
  policy = jsonencode({                        # HCL map → the JSON format AWS expects
    rules = [{
      rulePriority = 1
      description  = "keep only the 10 newest images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}

output "ecr_repository_urls" {
  value = { for name, repo in aws_ecr_repository.app : name => repo.repository_url }
}

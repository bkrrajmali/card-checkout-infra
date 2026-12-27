# One image repository per microservice.
resource "aws_ecr_repository" "service" {
  for_each = toset(["gateway", "orders", "customers", "catalog", "inventory"])

  name                 = "banking-eks/${each.key}"
  image_tag_mutability = "IMMUTABLE" # a tag always means the same image

  image_scanning_configuration {
    scan_on_push = true
  }
}

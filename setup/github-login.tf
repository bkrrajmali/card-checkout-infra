# Lets GitHub Actions log in to AWS without stored keys (OIDC).
# AWS allows one per account and this account already has it, so it is only read here.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

locals {
  # The numbers are GitHub's fixed IDs for your account and each repo.
  infra_repo = "repo:bkrrajmali@24952643/card-checkout-infra@1511615739"
  app_repo   = "repo:bkrrajmali@24952643/card-checkout-app@1511615789"

  # Who may use each role
  trusted = {
    plan  = ["${local.infra_repo}:ref:refs/heads/*", "${local.infra_repo}:pull_request"]
    apply = ["${local.infra_repo}:environment:production"] # only jobs that passed the approval
    push  = ["${local.app_repo}:ref:refs/heads/main"]
  }
}

data "aws_iam_policy_document" "trust" {
  for_each = local.trusted

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = each.value
    }
  }
}

resource "aws_iam_role" "github" {
  for_each = local.trusted

  name                 = "card-checkout-github-${each.key}"
  assume_role_policy   = data.aws_iam_policy_document.trust[each.key].json
  max_session_duration = 7200 # creating EKS and RDS can take a while
}

data "aws_iam_policy_document" "deploy_trust" {
  count = var.github_deploy == null ? 0 : 1

  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.github_deploy.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    # Solo jobs de este repositorio que declaren el environment: ni forks ni otras ramas sin él.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_deploy.repository}:environment:${var.github_deploy.environment}"]
    }
  }
}

locals {
  deployable_functions = concat(
    [aws_lambda_function.this.arn],
    var.migration == null ? [] : [aws_lambda_function.migration[0].arn],
  )
}

data "aws_iam_policy_document" "deploy" {
  count = var.github_deploy == null ? 0 : 1

  statement {
    sid       = "SubirElJar"
    actions   = ["s3:PutObject", "s3:GetObject"]
    resources = ["arn:aws:s3:::${var.github_deploy.artifacts_bucket}/${var.name}/*"]
  }

  statement {
    sid = "PublicarYMoverElAlias"
    actions = [
      "lambda:GetFunction",
      "lambda:GetFunctionConfiguration",
      "lambda:UpdateFunctionCode",
      "lambda:PublishVersion",
      "lambda:ListVersionsByFunction",
      "lambda:GetAlias",
      "lambda:UpdateAlias",
      "lambda:InvokeFunction",
      "lambda:DeleteFunction", # solo versiones antiguas: el script siempre pasa --qualifier
    ]
    resources = concat(local.deployable_functions, [for f in local.deployable_functions : "${f}:*"])
  }
}

resource "aws_iam_role" "deploy" {
  count              = var.github_deploy == null ? 0 : 1
  name               = "${var.name}-github-deploy"
  assume_role_policy = data.aws_iam_policy_document.deploy_trust[0].json
}

resource "aws_iam_role_policy" "deploy" {
  count  = var.github_deploy == null ? 0 : 1
  name   = "deploy"
  role   = aws_iam_role.deploy[0].id
  policy = data.aws_iam_policy_document.deploy[0].json
}

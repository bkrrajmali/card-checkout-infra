# One-time setup

Creates the 5 ECR repositories and 3 roles for GitHub Actions (plan, apply, push).
The roles use the GitHub login (OIDC provider) that already exists in the AWS account.
Run it once from your PC. Don't destroy it: it holds the images and the pipeline's roles.

    export BUCKET=card-checkout-tfstate-$(aws sts get-caller-identity --query Account --output text)
    terraform init -backend-config="bucket=$BUCKET"
    terraform plan
    terraform apply

# One-time setup

Creates the 5 ECR repositories and the GitHub login to AWS (3 roles: plan, apply, push).
Run it once from your PC. Don't destroy it: it holds the images and the pipeline's login.

    export BUCKET=card-checkout-tfstate-$(aws sts get-caller-identity --query Account --output text)
    terraform init -backend-config="bucket=$BUCKET"
    terraform plan
    terraform apply

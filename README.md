# card-checkout-infra

Terraform for an **EKS cluster and an RDS PostgreSQL database** in their own private network. The app that runs on them is in [card-checkout-app](https://github.com/bkrrajmali/card-checkout-app).

Built from the module library [bkrrajmali/aws-terraform-modules](https://github.com/bkrrajmali/aws-terraform-modules) at tag `v1.3.0`. Every setting lives in `terraform/terraform.tfvars`.

**Not included:**
- no app: Terraform only creates the infrastructure;
- no monitoring, alerting or tracing: no CloudWatch alarms, dashboards, log groups, SNS topics, Container Insights, X-Ray or RDS Enhanced Monitoring;
- no EC2 server.

AWS still publishes the free basic metrics it always does (for example RDS CPU and connections).

## What gets created

```mermaid
flowchart LR
  subgraph VPC["VPC 10.70.0.0/16 (2 availability zones)"]
    subgraph PUB["Public subnets"]
      NAT["NAT gateway"]
    end
    subgraph PRIV["Private subnets"]
      EKS["EKS node group<br/>2 x t3.large"]
      RDS[("RDS PostgreSQL 16<br/>db.t4g.medium")]
    end
  end
  CP["EKS control plane<br/>(AWS managed)"] --- EKS
  EKS -- "5432" --> RDS
  PRIV -- "outbound only" --> NAT --> IGW["Internet gateway"]
  SM["Secrets Manager<br/>RDS admin password"] -.- RDS
  YOU["You"] -- "kubectl (HTTPS)" --> CP
```

| Part | Details | Terraform file |
|---|---|---|
| VPC | `10.70.0.0/16`; 2 public + 2 private subnets; internet gateway; 1 NAT gateway; route tables | `network.tf` |
| EKS | cluster `banking-eks-eks`, Kubernetes 1.33; 2 × t3.large nodes (min 2, max 3) in private subnets; add-ons vpc-cni, kube-proxy, eks-pod-identity-agent, coredns. Nodes can pull images from ECR repositories in your account | `eks.tf` |
| RDS | PostgreSQL 16, db.t4g.medium, 20 GiB (grows to 50 GiB), private, single-AZ, database `bankdb`, admin user `bankadmin`; password generated into Secrets Manager (never in Terraform state); reachable **only from the EKS cluster** on port 5432 | `rds.tf` |

Nothing is reachable from the internet except the Kubernetes API endpoint, which you restrict to your own IP.

The VPC uses `10.70.0.0/16`, so this lab can run beside `aws-banking-infra` (`10.50.0.0/16`) and `aws-banking-ec2-infra` (`10.60.0.0/16`) in the same account.

## Before you start

You need:
- an AWS account, and credentials that can create VPC, EKS, RDS, IAM and Secrets Manager resources (`aws configure`);
- **Terraform 1.11 or newer** (the RDS module keeps the password write-only), the **AWS CLI v2**, **kubectl** and **jq**.

On Windows, use Git Bash; the scripts handle Windows paths.

## Deploy

Nobody pushes to `main` or runs `terraform apply` from a PC. Changes go through GitHub Actions:

| Step | What happens |
|---|---|
| Create a branch and push | **Terraform plan** runs on every push |
| Raise a pull request | The plan is added to the pull request, and a reviewer approves it |
| Merge to `main` | **Terraform apply** makes a new plan, then waits for an approval |
| Approve | Exactly that plan is applied (about 20 minutes the first time) |
| Reject | Nothing is created |

Create the cluster only when you need it: **Actions > Terraform apply > Run workflow**, then approve.

The one-time setup in [setup/](setup/README.md) must exist first, along with these repository variables: `AWS_REGION`, `STATE_BUCKET`, `AWS_PLAN_ROLE_ARN`, `AWS_APPLY_ROLE_ARN` and `CLUSTER_ADMIN_ARN` (the AWS user that gets `kubectl` access).

After an apply, check the result from your PC:
```bash
scripts/00-check-prereqs.sh   # tools, Terraform version, AWS access
scripts/02-verify.sh          # every line should be PASS
```

`02-verify.sh` checks the cluster is ACTIVE, nodes are Ready, CoreDNS and all four add-ons are running, and the database is available and private. It also points your `kubectl` at the cluster.

## Connect

```bash
scripts/03-connect.sh          # prints the endpoints and how to reach them
```

| To reach | Command |
|---|---|
| Kubernetes | `aws eks update-kubeconfig --region us-east-1 --name banking-eks-eks`, then `kubectl get nodes` |
| PostgreSQL | `scripts/03-connect.sh psql`: runs `psql` in a temporary pod inside the cluster, because the database is private |
| Admin password | `aws secretsmanager get-secret-value --secret-id "$(terraform -chdir=terraform output -raw rds_secret_arn)" --query SecretString --output text \| jq -r .password` |

`terraform -chdir=terraform output` lists every endpoint and ID: cluster name and endpoint, RDS host, port, database name and secret ARN.

## What you add yourself

**Monitoring** (the CloudWatch Observability add-on, log groups, alarms on RDS metrics, SNS email, dashboards) is up to you on top of this.

Anything you create by hand (namespaces, ECR repositories, CloudWatch alarms, dashboards, log groups, SNS topics, add-ons and their IAM roles) is unknown to Terraform. Delete it yourself before destroying, or it keeps costing money and can block the destroy.

## Cost

This stack is billed while it runs: roughly **US$9.30 a day** in us-east-1.

| Item | About |
|---|---|
| EKS control plane | $2.40/day |
| 2 × t3.large nodes | $4.00/day |
| NAT gateway + its public IPv4 address (+ data) | $1.20/day |
| RDS db.t4g.medium + 20 GiB | $1.70/day |

Prices are approximate on-demand rates; check the [AWS Pricing Calculator](https://calculator.aws/) for your region. **Destroy it when you're done.**

## Destroy

**Actions > Terraform destroy > Run workflow**, type `destroy`, then approve. It deletes the VPC, EKS and RDS, including the database (no final snapshot) and its secret. The images in ECR, the state bucket and the GitHub roles stay.

Before you run it, delete from the cluster anything that created AWS resources of its own, such as a Service of type `LoadBalancer` or an Ingress. Their load balancers live in this VPC and block deleting it.

## Settings reference

All settings are in `terraform/terraform.tfvars`, grouped as `network`, `eks` and `rds`. `terraform/variables.tf` documents every key and its default; any key you leave out keeps its default. Common changes:

| Want to | Set |
|---|---|
| Use another region | `region = "ap-south-1"` |
| Restrict the Kubernetes API to your IP | `eks.public_access_cidrs = ["<your-ip>/32"]` |
| Bigger or more nodes | `eks.node_instance_types`, `eks.node_desired_size`, `eks.node_max_size` |
| Another database name or admin user | `rds.db_name`, `rds.username` |
| Survive an AZ outage (costs more) | `rds.multi_az = true` |
| Keep the database on destroy | `rds.deletion_protection = true`, `rds.skip_final_snapshot = false` |

## Repository layout

```
card-checkout-infra/
├── README.md
├── Makefile                   make check | verify | connect
├── .github/workflows/         plan, apply and destroy pipelines
├── setup/                     one-time: ECR repositories and GitHub roles
├── terraform/
│   ├── terraform.tfvars       every setting (safe placeholder values)
│   ├── variables.tf           what each setting means, and its default
│   ├── versions.tf            Terraform and provider versions, AWS provider, tags
│   ├── network.tf  eks.tf  rds.tf
│   └── outputs.tf             endpoints, IDs and ready-to-run commands
└── scripts/
    ├── 00-check-prereqs.sh    tools, Terraform version, AWS access, settings
    ├── 02-verify.sh           checks the cluster, nodes, add-ons and database
    └── 03-connect.sh          endpoints; psql to RDS through a temporary pod
```

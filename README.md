# terraform-ecs-fargate-template

Production-ready **AWS ECS/Fargate** service behind an **Application Load Balancer (ALB)** with CloudWatch logs and health checks.  
Use this as a starter to deploy containerized web APIs (e.g., FastAPI/Gunicorn/Uvicorn) with minimal boilerplate.

![Architecture](./diagrams/ecs-arch.png)

## Features
- ECS cluster + Fargate service (no EC2/node mgmt)
- ALB + target group + health check (`/health` by default)
- CloudWatch Log Group with retention
- Parametric CPU/Mem/desired_count
- Clean inputs/outputs for reuse as a module

---

## Repo layout

---

## Prereqs
- Terraform ≥ **1.5**
- AWS account + IAM credentials with perms for ECS/ELB/Logs/IAM
- Existing **VPC** with **private subnets** for tasks and **public subnets** for ALB (or adapt to your layout)
- An image in **ECR** or a public image (set `container_image`)

---

## Quick start (prod example)
From `envs/prod`:

```bash
terraform init
terraform plan -var='region=us-east-1' \
  -var='vpc_id=vpc-xxxxxxxx' \
  -var='private_subnets=["subnet-aaa","subnet-bbb"]' \
  -var='public_subnets=["subnet-ccc","subnet-ddd"]' \
  -var='image=public.ecr.aws/bitnami/nginx:latest'
terraform apply
Outputs will include the ALB DNS name. Hit http://<alb-dns>/health
| Name                | Type         | Default   | Description                             |
| ------------------- | ------------ | --------- | --------------------------------------- |
| `name`              | string       | n/a       | Service base name                       |
| `region`            | string       | n/a       | AWS region                              |
| `vpc_id`            | string       | n/a       | VPC ID                                  |
| `subnets`           | list(string) | n/a       | Subnets for tasks/ALB (see note)        |
| `public_subnets`    | list(string) | `[]`      | Public subnets for ALB (if using split) |
| `private_subnets`   | list(string) | `[]`      | Private subnets for tasks               |
| `container_image`   | string       | n/a       | Image URI (ECR/public)                  |
| `container_port`    | number       | `8080`    | App container port                      |
| `health_check_path` | string       | `/health` | ALB health path                         |
| `cpu`               | number       | `512`     | Task CPU units                          |
| `memory`            | number       | `1024`    | Task memory (MB)                        |
| `desired_count`     | number       | `2`       | Task replicas                           |

You can wire either a single subnets list (same for ALB/tasks) or split public_subnets/private_subnets. The example uses split.

Outputs

alb_dns_name – public DNS of the ALB

service_name – ECS service name

cluster_name – ECS cluster name

log_group_name – CloudWatch Logs group

Health checks

The container includes a command-based health check (curl http://localhost:<port>/health).
Ensure your image exposes that path (see fastapi-docker-prod-starter/).

CI/CD

See github-actions-ci-cd-ecs/ for a minimal workflow:

Build + push to ECR via OIDC

aws ecs update-service --force-new-deployment

Clean up

From envs/prod:
terraform destroy
Security / notes

Use IAM roles with least privilege for task/execution roles

Store secrets in AWS Secrets Manager/SSM

Consider WAF/HTTPS termination on the ALB for production

License

MIT

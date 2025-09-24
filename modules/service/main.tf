terraform {
  required_version = ">= 1.5.0"
  required_providers { aws = { source = "hashicorp/aws" version = "~> 5.0" } }
}

provider "aws" { region = var.region }

variable "region" {}
variable "vpc_id" {}
variable "public_subnets" { type = list(string) }
variable "private_subnets" { type = list(string) }
variable "image" { description = "Container image URI" }

module "service" {
  source            = "../../modules/service"
  name              = "app"
  region            = var.region
  vpc_id            = var.vpc_id
  public_subnets    = var.public_subnets
  private_subnets   = var.private_subnets
  container_image   = var.image
  container_port    = 8080
  desired_count     = 2
  cpu               = 512
  memory            = 1024
  health_check_path = "/health"
}

output "alb_dns_name" { value = module.service.alb_dns_name }

variable "name"        { type = string }
variable "region"      { type = string }
variable "vpc_id"      { type = string }
variable "subnets"     { type = list(string) default = [] }
variable "public_subnets"  { type = list(string) default = [] }
variable "private_subnets" { type = list(string) default = [] }
variable "container_image" { type = string }
variable "container_port"  { type = number default = 8080 }
variable "cpu"        { type = number default = 512 }
variable "memory"     { type = number default = 1024 }
variable "desired_count" { type = number default = 2 }
variable "health_check_path" { type = string default = "/health" }

locals {
  task_subnets = length(var.private_subnets) > 0 ? var.private_subnets : var.subnets
  alb_subnets  = length(var.public_subnets)  > 0 ? var.public_subnets  : var.subnets
}

resource "aws_ecs_cluster" "this" { name = "${var.name}-cluster" }

resource "aws_cloudwatch_log_group" "this" {
  name = "/ecs/${var.name}"
  retention_in_days = 14
}

resource "aws_iam_role" "exec" {
  name = "${var.name}-exec"
  assume_role_policy = data.aws_iam_policy_document.exec_assume.json
}
data "aws_iam_policy_document" "exec_assume" {
  statement { actions = ["sts:AssumeRole"] principals { type = "Service" identifiers = ["ecs-tasks.amazonaws.com"] } }
}
resource "aws_iam_role_policy_attachment" "exec" {
  role = aws_iam_role.exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role" "task" {
  name = "${var.name}-task"
  assume_role_policy = data.aws_iam_policy_document.exec_assume.json
}

resource "aws_ecs_task_definition" "this" {
  family                   = var.name
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu    = var.cpu
  memory = var.memory
  execution_role_arn = aws_iam_role.exec.arn
  task_role_arn      = aws_iam_role.task.arn

  container_definitions = jsonencode([{
    name  = "web"
    image = var.container_image
    essential = true
    portMappings = [{ containerPort = var.container_port }]
    environment = []
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.this.name
        awslogs-region        = var.region
        awslogs-stream-prefix = "ecs"
      }
    }
    healthCheck = {
      command     = ["CMD-SHELL","curl -fsS http://localhost:${var.container_port}${var.health_check_path} || exit 1"]
      interval    = 30
      timeout     = 5
      retries     = 3
      startPeriod = 10
    }
  }])
}

resource "aws_security_group" "svc" {
  name        = "${var.name}-svc-sg"
  description = "Allow ALB to talk to service"
  vpc_id      = var.vpc_id
  ingress { from_port = var.container_port to_port = var.container_port protocol = "tcp" cidr_blocks = ["0.0.0.0/0"] }
  egress  { from_port = 0 to_port = 0 protocol = "-1" cidr_blocks = ["0.0.0.0/0"] }
}

resource "aws_lb" "this" {
  name               = "${var.name}-alb"
  load_balancer_type = "application"
  subnets            = local.alb_subnets
  security_groups    = [aws_security_group.svc.id]
}

resource "aws_lb_target_group" "this" {
  name     = "${var.name}-tg"
  port     = var.container_port
  protocol = "HTTP"
  vpc_id   = var.vpc_id
  health_check {
    path    = var.health_check_path
    matcher = "200-399"
  }
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.this.arn
  port = 80
  protocol = "HTTP"
  default_action { type = "forward" target_group_arn = aws_lb_target_group.this.arn }
}

resource "aws_ecs_service" "this" {
  name            = var.name
  cluster         = aws_ecs_cluster.this.id
  task_definition = aws_ecs_task_definition.this.arn
  desired_count   = var.desired_count
  launch_type     = "FARGATE"
  network_configuration {
    subnets         = local.task_subnets
    assign_public_ip = false
    security_groups = [aws_security_group.svc.id]
  }
  load_balancer {
    target_group_arn = aws_lb_target_group.this.arn
    container_name   = "web"
    container_port   = var.container_port
  }
}

output "alb_dns_name"  { value = aws_lb.this.dns_name }
output "service_name"  { value = aws_ecs_service.this.name }
output "cluster_name"  { value = aws_ecs_cluster.this.name }
output "log_group_name"{ value = aws_cloudwatch_log_group.this.name }


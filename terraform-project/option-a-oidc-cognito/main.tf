###############################################################################
# OPTION A — Azure Entra ID + OIDC + AWS Cognito + Private API Gateway
#
# Run: cd option-a-oidc-cognito && terraform init && terraform apply
###############################################################################

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
    tls = { source = "hashicorp/tls", version = "~> 4.0" }
  }
}

provider "aws" {
  region = var.aws_region
}

locals {
  tags = {
    Project     = var.project_name
    Option      = "A-OIDC-Cognito"
    ManagedBy   = "terraform"
    Environment = var.environment
  }
}

# ──────────────────────────────────────────────
# 1. Networking
# ──────────────────────────────────────────────
module "networking" {
  source       = "../modules/networking"
  project_name = var.project_name
  vpc_cidr     = var.vpc_cidr
  az_count     = var.az_count
  tags         = local.tags
}

# ──────────────────────────────────────────────
# 2. NAT Gateway (Cognito → Azure Entra ID)
# ──────────────────────────────────────────────
module "nat_gateway" {
  source                 = "../modules/nat-gateway"
  project_name           = var.project_name
  public_subnet_id       = module.networking.public_subnet_ids[0]
  private_route_table_id = module.networking.private_route_table_id
  tags                   = local.tags
}

# ──────────────────────────────────────────────
# 3. Security Groups
# ──────────────────────────────────────────────
module "security_groups" {
  source                 = "../modules/security-groups"
  project_name           = var.project_name
  vpc_id                 = module.networking.vpc_id
  vpc_cidr               = module.networking.vpc_cidr
  create_apigw_vpce_sg   = true
  create_cognito_vpce_sg = true
  tags                   = local.tags
}

# ──────────────────────────────────────────────
# 4. VPC Endpoints
# ──────────────────────────────────────────────
module "vpc_endpoints" {
  source                  = "../modules/vpc-endpoints"
  project_name            = var.project_name
  aws_region              = var.aws_region
  vpc_id                  = module.networking.vpc_id
  private_subnet_ids      = module.networking.private_subnet_ids
  private_route_table_id  = module.networking.private_route_table_id
  s3_vpce_sg_id           = module.security_groups.s3_vpce_sg_id
  create_apigw_endpoint   = true
  apigw_vpce_sg_id        = module.security_groups.apigw_vpce_sg_id
  create_cognito_endpoint = true
  cognito_vpce_sg_id      = module.security_groups.cognito_vpce_sg_id
  tags                    = local.tags
}

# ──────────────────────────────────────────────
# 5. ACM Certificate (self-signed)
# ──────────────────────────────────────────────
module "acm_certificate" {
  source       = "../modules/acm-certificate"
  project_name = var.project_name
  domain_name  = var.internal_domain
  tags         = local.tags
}

# ──────────────────────────────────────────────
# 6. S3 Private Website
# ──────────────────────────────────────────────
module "s3_website" {
  source       = "../modules/s3-private-website"
  project_name = var.project_name
  bucket_name  = var.internal_domain
  s3_vpce_id   = module.vpc_endpoints.s3_vpce_id
  tags         = local.tags
}

# ──────────────────────────────────────────────
# 7. DynamoDB
# ──────────────────────────────────────────────
module "dynamodb" {
  source       = "../modules/dynamodb"
  project_name = var.project_name
  table_name   = var.dynamodb_table_name
  tags         = local.tags
}

# ──────────────────────────────────────────────
# 8. Lambda (4 individual functions)
# ──────────────────────────────────────────────
module "lambda" {
  source              = "../modules/lambda"
  project_name        = var.project_name
  dynamodb_table_arn  = module.dynamodb.table_arn
  dynamodb_table_name = module.dynamodb.table_name
  private_subnet_ids  = module.networking.private_subnet_ids
  lambda_sg_id        = module.security_groups.lambda_sg_id
  tags                = local.tags

  function_names = [
    "${var.project_name}-customer-create",
    "${var.project_name}-customer-read",
    "${var.project_name}-customer-update",
    "${var.project_name}-customer-delete",
  ]

  function_configs = [
    { name = "${var.project_name}-customer-create", handler = "create.handler",
      zip_path = "${path.module}/../lambda-functions/customer-handler-cognito/create.zip",
      extra_env = { ALLOWED_ORIGIN = "https://${var.internal_domain}" } },
    { name = "${var.project_name}-customer-read",   handler = "read.handler",
      zip_path = "${path.module}/../lambda-functions/customer-handler-cognito/read.zip",
      extra_env = { ALLOWED_ORIGIN = "https://${var.internal_domain}" } },
    { name = "${var.project_name}-customer-update", handler = "update.handler",
      zip_path = "${path.module}/../lambda-functions/customer-handler-cognito/update.zip",
      extra_env = { ALLOWED_ORIGIN = "https://${var.internal_domain}" } },
    { name = "${var.project_name}-customer-delete", handler = "delete.handler",
      zip_path = "${path.module}/../lambda-functions/customer-handler-cognito/delete.zip",
      extra_env = { ALLOWED_ORIGIN = "https://${var.internal_domain}" } },
  ]
}

# ──────────────────────────────────────────────
# 9. Cognito + Entra ID OIDC
# ──────────────────────────────────────────────
module "cognito" {
  source                = "../modules/cognito"
  project_name          = var.project_name
  internal_domain       = var.internal_domain
  cognito_domain_prefix = var.cognito_domain_prefix
  entra_client_id       = var.entra_client_id
  entra_client_secret   = var.entra_client_secret
  entra_tenant_id       = var.entra_tenant_id
  tags                  = local.tags
}

# ──────────────────────────────────────────────
# 9.5 Token Exchange Lambda
# ──────────────────────────────────────────────
# IAM Role
resource "aws_iam_role" "token_exchange_lambda" {
  name               = "${var.project_name}-token-exchange-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action = "sts:AssumeRole"
      Effect = "Allow"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
  tags = local.tags
}

# Basic Lambda execution policy
resource "aws_iam_role_policy_attachment" "token_exchange_lambda_basic" {
  role       = aws_iam_role.token_exchange_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# Lambda function
resource "aws_lambda_function" "token_exchange" {
  filename      = "${path.module}/../lambda-functions/token-exchange/index.zip"
  function_name = "${var.project_name}-token-exchange"
  role          = aws_iam_role.token_exchange_lambda.arn
  handler       = "index.handler"
  runtime       = "nodejs20.x"
  timeout       = 30

  environment {
    variables = {
      COGNITO_DOMAIN  = module.cognito.cognito_domain
      CLIENT_ID       = module.cognito.app_client_id
      CLIENT_SECRET   = module.cognito.app_client_secret
      REDIRECT_URI    = "https://${var.internal_domain}/callback"
      INTERNAL_DOMAIN = var.internal_domain
    }
  }

  tags = local.tags

  depends_on = [aws_iam_role_policy_attachment.token_exchange_lambda_basic]
}

# ──────────────────────────────────────────────
# 10. Private API Gateway + Cognito Authorizer
# ──────────────────────────────────────────────
module "api_gateway" {
  source                = "../modules/api-gateway"
  project_name          = var.project_name
  internal_domain       = var.internal_domain
  apigw_vpce_id         = module.vpc_endpoints.apigw_vpce_id
  cognito_user_pool_arn = module.cognito.user_pool_arn
  
  token_exchange_lambda_arn = aws_lambda_function.token_exchange.arn

  lambda_function_arns = {
    "customer-create" = module.lambda.function_arns["${var.project_name}-customer-create"]
    "customer-read"   = module.lambda.function_arns["${var.project_name}-customer-read"]
    "customer-update" = module.lambda.function_arns["${var.project_name}-customer-update"]
    "customer-delete" = module.lambda.function_arns["${var.project_name}-customer-delete"]
  }

  tags = local.tags
}

# ──────────────────────────────────────────────
# 11. Internal ALB
# ──────────────────────────────────────────────
module "alb" {
  source             = "../modules/alb"
  project_name       = var.project_name
  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids
  alb_sg_id          = module.security_groups.alb_sg_id
  certificate_arn    = module.acm_certificate.certificate_arn
  s3_vpce_eni_ips    = module.vpc_endpoints.s3_vpce_eni_ips
  tags               = local.tags

  # Option A flags
  enable_option_a    = true
  apigw_vpce_eni_ips = module.vpc_endpoints.apigw_vpce_eni_ips
  enable_option_b    = false
}

# ──────────────────────────────────────────────
# 12. Route 53 Private Hosted Zone
# ──────────────────────────────────────────────
module "route53" {
  source       = "../modules/route53"
  project_name = var.project_name
  domain_name  = var.internal_domain
  vpc_id       = module.networking.vpc_id
  alb_dns_name = module.alb.alb_dns_name
  alb_zone_id  = module.alb.alb_zone_id
  tags         = local.tags
}

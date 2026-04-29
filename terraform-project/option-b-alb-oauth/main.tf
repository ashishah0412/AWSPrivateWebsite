###############################################################################
# OPTION B — Azure Entra ID + ALB Native OIDC/OAuth (No Cognito)
#
# Run: cd option-b-alb-oauth && terraform init && terraform apply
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
    Option      = "B-ALB-OAuth"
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
# 2. NAT Gateway (ALB → Azure Entra ID token exchange)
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
  create_apigw_vpce_sg   = false   # not needed for Option B
  create_cognito_vpce_sg = false   # not needed for Option B
  tags                   = local.tags
}

# ──────────────────────────────────────────────
# 4. VPC Endpoints (S3 + DynamoDB only)
# ──────────────────────────────────────────────
module "vpc_endpoints" {
  source                 = "../modules/vpc-endpoints"
  project_name           = var.project_name
  aws_region             = var.aws_region
  vpc_id                 = module.networking.vpc_id
  private_subnet_ids     = module.networking.private_subnet_ids
  private_route_table_id = module.networking.private_route_table_id
  s3_vpce_sg_id          = module.security_groups.s3_vpce_sg_id
  create_apigw_endpoint  = false
  create_cognito_endpoint = false
  tags                   = local.tags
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
# 8. Lambda (single unified handler)
# ──────────────────────────────────────────────
module "lambda" {
  source              = "../modules/lambda"
  project_name        = var.project_name
  dynamodb_table_arn  = module.dynamodb.table_arn
  dynamodb_table_name = module.dynamodb.table_name
  private_subnet_ids  = module.networking.private_subnet_ids
  lambda_sg_id        = module.security_groups.lambda_sg_id
  tags                = local.tags

  function_names = ["${var.project_name}-customer-handler"]

  function_configs = [
    {
      name      = "${var.project_name}-customer-handler"
      handler   = "index.handler"
      zip_path  = "${path.module}/../lambda-functions/customer-handler-alb/handler.zip"
      extra_env = { ALLOWED_ORIGIN = "https://${var.internal_domain}" }
    }
  ]
}

# ──────────────────────────────────────────────
# 9. Internal ALB + ALB OIDC authenticate action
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

  # Option B flags
  enable_option_a     = false
  enable_option_b     = true
  lambda_function_arn = module.lambda.function_arns["${var.project_name}-customer-handler"]
  entra_tenant_id     = var.entra_tenant_id
  entra_client_id     = var.entra_client_id
  entra_client_secret = var.entra_client_secret
}

# ──────────────────────────────────────────────
# 10. Route 53 Private Hosted Zone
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

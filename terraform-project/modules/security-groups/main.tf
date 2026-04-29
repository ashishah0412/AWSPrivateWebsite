###############################################################################
# Module: security-groups
# Purpose: All security groups for the private website architecture
###############################################################################

# ---------------------------------------------------------------------------
# ALB Security Group
# ---------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name_prefix = "${var.project_name}-alb-"
  description = "Security group for Internal ALB"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.project_name}-alb-sg" })

  lifecycle { create_before_destroy = true }
}

# ---------------------------------------------------------------------------
# S3 VPC Endpoint Security Group
# ---------------------------------------------------------------------------
resource "aws_security_group" "s3_vpce" {
  name_prefix = "${var.project_name}-s3-vpce-"
  description = "Security group for S3 Interface VPC Endpoint"
  vpc_id      = var.vpc_id

  ingress {
    description     = "HTTPS from ALB"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.project_name}-s3-vpce-sg" })

  lifecycle { create_before_destroy = true }
}

# ---------------------------------------------------------------------------
# API Gateway VPC Endpoint Security Group (Option A only)
# ---------------------------------------------------------------------------
resource "aws_security_group" "apigw_vpce" {
  count       = var.create_apigw_vpce_sg ? 1 : 0
  name_prefix = "${var.project_name}-apigw-vpce-"
  description = "Security group for API Gateway Interface VPC Endpoint"
  vpc_id      = var.vpc_id

  ingress {
    description     = "HTTPS from ALB"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.project_name}-apigw-vpce-sg" })

  lifecycle { create_before_destroy = true }
}

# ---------------------------------------------------------------------------
# Lambda Security Group
# ---------------------------------------------------------------------------
resource "aws_security_group" "lambda" {
  name_prefix = "${var.project_name}-lambda-"
  description = "Security group for Lambda functions"
  vpc_id      = var.vpc_id

  egress {
    description = "HTTPS outbound for DynamoDB and AWS services"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.project_name}-lambda-sg" })

  lifecycle { create_before_destroy = true }
}

# ---------------------------------------------------------------------------
# Cognito VPC Endpoint Security Group (Option A only)
# ---------------------------------------------------------------------------
resource "aws_security_group" "cognito_vpce" {
  count       = var.create_cognito_vpce_sg ? 1 : 0
  name_prefix = "${var.project_name}-cognito-vpce-"
  description = "Security group for Cognito Interface VPC Endpoint"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, { Name = "${var.project_name}-cognito-vpce-sg" })

  lifecycle { create_before_destroy = true }
}

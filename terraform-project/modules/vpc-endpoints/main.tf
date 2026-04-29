###############################################################################
# Module: vpc-endpoints
# Purpose: S3 Interface Endpoint, DynamoDB Gateway Endpoint, and optional
#          API Gateway / Cognito Interface Endpoints
###############################################################################

# ---------------------------------------------------------------------------
# S3 Gateway Endpoint — required before S3 Interface with private DNS
# ---------------------------------------------------------------------------
resource "aws_vpc_endpoint" "s3_gateway" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [var.private_route_table_id]

  tags = merge(var.tags, { Name = "${var.project_name}-s3-gateway-vpce" })
}

# ---------------------------------------------------------------------------
# S3 Interface Endpoint (PrivateLink) — always required
# ---------------------------------------------------------------------------
resource "aws_vpc_endpoint" "s3_interface" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [var.s3_vpce_sg_id]

  tags = merge(var.tags, { Name = "${var.project_name}-s3-interface-vpce" })

  depends_on = [aws_vpc_endpoint.s3_gateway]
}

# ---------------------------------------------------------------------------
# DynamoDB Gateway Endpoint — always required
# ---------------------------------------------------------------------------
resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${var.aws_region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = [var.private_route_table_id]

  tags = merge(var.tags, { Name = "${var.project_name}-dynamodb-vpce" })
}

# ---------------------------------------------------------------------------
# API Gateway Interface Endpoint (Option A: OIDC + Cognito)
# ---------------------------------------------------------------------------
resource "aws_vpc_endpoint" "execute_api" {
  count               = var.create_apigw_endpoint ? 1 : 0
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.execute-api"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [var.apigw_vpce_sg_id]

  tags = merge(var.tags, { Name = "${var.project_name}-apigw-vpce" })
}

# ---------------------------------------------------------------------------
# Cognito IDP Interface Endpoint (Option A: OIDC + Cognito)
# ---------------------------------------------------------------------------
resource "aws_vpc_endpoint" "cognito_idp" {
  count               = var.create_cognito_endpoint ? 1 : 0
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.cognito-idp"
  vpc_endpoint_type   = "Interface"
  private_dns_enabled = true
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [var.cognito_vpce_sg_id]

  tags = merge(var.tags, { Name = "${var.project_name}-cognito-idp-vpce" })
}

# ---------------------------------------------------------------------------
# Lookup ENI IPs for S3 VPC Endpoint (needed for ALB target group)
# ---------------------------------------------------------------------------
data "aws_network_interface" "s3_vpce_enis" {
  count = length(var.private_subnet_ids)
  id    = tolist(aws_vpc_endpoint.s3_interface.network_interface_ids)[count.index]
}

# Lookup ENI IPs for API GW VPC Endpoint
data "aws_network_interface" "apigw_vpce_enis" {
  count = var.create_apigw_endpoint ? length(var.private_subnet_ids) : 0
  id    = tolist(aws_vpc_endpoint.execute_api[0].network_interface_ids)[count.index]
}

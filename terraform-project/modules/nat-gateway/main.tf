###############################################################################
# Module: nat-gateway
# Purpose: NAT Gateway for outbound internet (Cognito/ALB → Azure Entra ID)
###############################################################################

resource "aws_eip" "nat" {
  domain = "vpc"
  tags   = merge(var.tags, { Name = "${var.project_name}-nat-eip" })
}

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = var.public_subnet_id

  tags = merge(var.tags, { Name = "${var.project_name}-nat-gw" })
}

# Route private subnets to NAT Gateway for outbound internet
resource "aws_route" "private_nat" {
  route_table_id         = var.private_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.main.id
}

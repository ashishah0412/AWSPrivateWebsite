output "s3_vpce_id" {
  value = aws_vpc_endpoint.s3_interface.id
}

output "s3_vpce_eni_ips" {
  value = data.aws_network_interface.s3_vpce_enis[*].private_ip
}

output "dynamodb_vpce_id" {
  value = aws_vpc_endpoint.dynamodb.id
}

output "apigw_vpce_id" {
  value = try(aws_vpc_endpoint.execute_api[0].id, "")
}

output "apigw_vpce_eni_ips" {
  value = try(data.aws_network_interface.apigw_vpce_enis[*].private_ip, [])
}

output "apigw_vpce_dns_name" {
  value = try(aws_vpc_endpoint.execute_api[0].dns_entry[0].dns_name, "")
  description = "API Gateway VPC endpoint DNS name for private access"
}

output "cognito_vpce_id" {
  value = try(aws_vpc_endpoint.cognito_idp[0].id, "")
}

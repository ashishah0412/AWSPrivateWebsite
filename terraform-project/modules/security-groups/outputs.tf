output "alb_sg_id" {
  value = aws_security_group.alb.id
}

output "s3_vpce_sg_id" {
  value = aws_security_group.s3_vpce.id
}

output "apigw_vpce_sg_id" {
  value = try(aws_security_group.apigw_vpce[0].id, "")
}

output "lambda_sg_id" {
  value = aws_security_group.lambda.id
}

output "cognito_vpce_sg_id" {
  value = try(aws_security_group.cognito_vpce[0].id, "")
}

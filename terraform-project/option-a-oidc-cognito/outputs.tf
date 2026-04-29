output "vpc_id" { value = module.networking.vpc_id }

output "alb_dns_name" {
  description = "Internal ALB DNS name"
  value       = module.alb.alb_dns_name
}

output "internal_url" {
  description = "Private website URL"
  value       = "https://${var.internal_domain}"
}

output "cognito_domain" {
  description = "Cognito hosted-UI domain"
  value       = module.cognito.cognito_domain
}

output "cognito_user_pool_id" {
  description = "Cognito User Pool ID"
  value       = module.cognito.user_pool_id
}

output "cognito_app_client_id" {
  description = "Cognito App Client ID (needed for React .env)"
  value       = module.cognito.app_client_id
}

output "entra_tenant_id" {
  description = "Azure Entra ID Tenant ID (needed for React .env)"
  value       = var.entra_tenant_id
}

output "api_gateway_invoke_url" {
  description = "Private API Gateway invoke URL"
  value       = module.api_gateway.stage_invoke_url
}

output "api_gateway_vpce_dns" {
  description = "API Gateway VPC endpoint DNS name - use this to call /api endpoints directly"
  value       = module.vpc_endpoints.apigw_vpce_dns_name
}

output "s3_bucket_name" {
  description = "S3 bucket for website files"
  value       = module.s3_website.bucket_id
}

output "entra_redirect_uri" {
  description = "Add this as Redirect URI in Azure Entra ID app registration"
  value       = "https://${module.cognito.cognito_domain}/oauth2/idpresponse"
}

output "react_env_file_content" {
  description = "Copy into react-app/.env before running npm run build"
  value       = <<-EOT
    REACT_APP_AUTH_MODE=cognito
    REACT_APP_COGNITO_DOMAIN=${module.cognito.cognito_domain}
    REACT_APP_COGNITO_CLIENT_ID=${module.cognito.app_client_id}
    REACT_APP_COGNITO_REDIRECT_URI=https://${var.internal_domain}/callback
    REACT_APP_COGNITO_LOGOUT_URI=https://${var.internal_domain}/logout
    REACT_APP_API_BASE_URL=https://${var.internal_domain}/api
    REACT_APP_ENTRA_TENANT_ID=${var.entra_tenant_id}
  EOT
}

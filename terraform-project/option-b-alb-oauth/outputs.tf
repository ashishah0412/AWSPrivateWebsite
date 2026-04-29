output "vpc_id" { value = module.networking.vpc_id }

output "alb_dns_name" {
  description = "Internal ALB DNS name"
  value       = module.alb.alb_dns_name
}

output "internal_url" {
  description = "Private website URL"
  value       = "https://${var.internal_domain}"
}

output "s3_bucket_name" {
  description = "S3 bucket for website files"
  value       = module.s3_website.bucket_id
}

output "entra_redirect_uri" {
  description = "Add this as Redirect URI in Azure Entra ID app registration"
  value       = "https://${var.internal_domain}/oauth2/idpresponse"
}

output "react_env_file_content" {
  description = "Copy into react-app/.env before running npm run build"
  value       = <<-EOT
    REACT_APP_AUTH_MODE=alb
    REACT_APP_API_BASE_URL=/api
    REACT_APP_ENTRA_TENANT_ID=${var.entra_tenant_id}
  EOT
}

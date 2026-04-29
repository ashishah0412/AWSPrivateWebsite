variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Prefix for all resource names"
  type        = string
  default     = "pvt-web"
}

variable "environment" {
  description = "Environment tag"
  type        = string
  default     = "production"
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "Number of AZs"
  type        = number
  default     = 2
}

variable "internal_domain" {
  description = "Private domain for the website"
  type        = string
  default     = "myinternalprivatewebsite.local"
}

variable "dynamodb_table_name" {
  description = "DynamoDB table name"
  type        = string
  default     = "Customers"
}

# ── Azure Entra ID ──
variable "entra_tenant_id" {
  description = "Azure Entra ID (Azure AD) Tenant ID"
  type        = string
}

variable "entra_client_id" {
  description = "Azure Entra ID Application (client) ID"
  type        = string
  sensitive   = true
}

variable "entra_client_secret" {
  description = "Azure Entra ID Client Secret value"
  type        = string
  sensitive   = true
}

# ── Cognito ──
variable "cognito_domain_prefix" {
  description = "Cognito hosted-UI domain prefix (must be globally unique)"
  type        = string
  default     = "pvt-website-auth"
}

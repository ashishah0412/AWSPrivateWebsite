variable "project_name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "alb_sg_id" {
  type = string
}

variable "certificate_arn" {
  type = string
}

variable "s3_vpce_eni_ips" {
  type = list(string)
}

variable "tags" {
  type    = map(string)
  default = {}
}

# --- Option A (OIDC + Cognito) ---
variable "enable_option_a" {
  type    = bool
  default = false
}

variable "apigw_vpce_eni_ips" {
  type    = list(string)
  default = []
}

# --- Option B (ALB native OIDC) ---
variable "enable_option_b" {
  type    = bool
  default = false
}

variable "lambda_function_arn" {
  type    = string
  default = ""
}

variable "entra_tenant_id" {
  type    = string
  default = ""
}

variable "entra_client_id" {
  type      = string
  default   = ""
  sensitive = true
}

variable "entra_client_secret" {
  type      = string
  default   = ""
  sensitive = true
}

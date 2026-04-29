variable "project_name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "vpc_cidr" {
  type = string
}

variable "create_apigw_vpce_sg" {
  description = "Create API Gateway VPCE SG (Option A only)"
  type        = bool
  default     = false
}

variable "create_cognito_vpce_sg" {
  description = "Create Cognito VPCE SG (Option A only)"
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}

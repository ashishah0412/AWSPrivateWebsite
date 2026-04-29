variable "project_name" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "private_route_table_id" {
  type = string
}

variable "s3_vpce_sg_id" {
  type = string
}

variable "apigw_vpce_sg_id" {
  type    = string
  default = ""
}

variable "cognito_vpce_sg_id" {
  type    = string
  default = ""
}

variable "create_apigw_endpoint" {
  type    = bool
  default = false
}

variable "create_cognito_endpoint" {
  type    = bool
  default = false
}

variable "tags" {
  type    = map(string)
  default = {}
}

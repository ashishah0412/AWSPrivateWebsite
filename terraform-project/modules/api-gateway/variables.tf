variable "project_name" {
  type = string
}

variable "internal_domain" {
  type = string
}

variable "apigw_vpce_id" {
  type = string
}

variable "cognito_user_pool_arn" {
  type = string
}

variable "lambda_function_arns" {
  description = "Map of function key to ARN"
  type        = map(string)
}

variable "token_exchange_lambda_arn" {
  description = "ARN of the token-exchange Lambda function"
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}

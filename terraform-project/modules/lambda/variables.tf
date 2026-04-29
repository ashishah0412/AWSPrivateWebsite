variable "project_name" {
  type = string
}

variable "dynamodb_table_arn" {
  type = string
}

variable "dynamodb_table_name" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "lambda_sg_id" {
  type = string
}

variable "function_names" {
  description = "List of function names for log group creation"
  type        = list(string)
  }

variable "function_configs" {
  description = "List of lambda function configurations"
  type = list(object({
    name      = string
    handler   = string
    zip_path  = string
    extra_env = map(string)
  }))
}

variable "tags" {
  type    = map(string)
  default = {}
}

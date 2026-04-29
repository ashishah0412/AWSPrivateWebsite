variable "project_name" {
  type = string
}

variable "internal_domain" {
  type = string
}

variable "cognito_domain_prefix" {
  type = string
}

variable "entra_client_id" {
  type      = string
  sensitive = true
}

variable "entra_client_secret" {
  type      = string
  sensitive = true
}

variable "entra_tenant_id" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}

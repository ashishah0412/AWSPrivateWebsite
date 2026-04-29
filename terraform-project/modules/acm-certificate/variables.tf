variable "project_name" {
  type = string
}

variable "domain_name" {
  type = string
}

variable "organization" {
  type    = string
  default = "Internal"
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "project_name" {
  type = string
}

variable "table_name" {
  type    = string
  default = "Customers_private"
}

variable "tags" {
  type    = map(string)
  default = {}
}

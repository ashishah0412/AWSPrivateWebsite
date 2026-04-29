variable "project_name" {
  type = string
}

variable "bucket_name" {
  type = string
}

variable "s3_vpce_id" {
  type = string
}

variable "force_destroy" {
  type    = bool
  default = true
}

variable "index_html_content" {
  type    = string
  default = ""
}

variable "tags" {
  type    = map(string)
  default = {}
}

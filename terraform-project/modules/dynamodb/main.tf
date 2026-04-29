###############################################################################
# Module: dynamodb
# Purpose: Customers table for CRUD operations
###############################################################################

resource "aws_dynamodb_table" "customers" {
  name         = var.table_name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "customerId"

  attribute {
    name = "customerId"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }

  tags = merge(var.tags, { Name = var.table_name })
}

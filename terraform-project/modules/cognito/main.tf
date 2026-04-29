###############################################################################
# Module: cognito
# Purpose: Cognito User Pool + Entra ID OIDC federation (Option A)
###############################################################################

data "aws_region" "current" {}

resource "aws_cognito_user_pool" "main" {
  name = "${var.project_name}-user-pool"

  auto_verified_attributes = ["email"]

  schema {
    name                = "email"
    attribute_data_type = "String"
    required            = true
    mutable             = true
    string_attribute_constraints {
      min_length = 1
      max_length = 256
    }
  }

  schema {
    name                = "name"
    attribute_data_type = "String"
    required            = false
    mutable             = true
    string_attribute_constraints {
      min_length = 0
      max_length = 256
    }
  }

  admin_create_user_config {
    allow_admin_create_user_only = false
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  tags = var.tags
}

# ---------------------------------------------------------------------------
# Cognito Domain (Hosted UI)
# ---------------------------------------------------------------------------
resource "aws_cognito_user_pool_domain" "main" {
  domain       = var.cognito_domain_prefix
  user_pool_id = aws_cognito_user_pool.main.id
}

# ---------------------------------------------------------------------------
# Azure Entra ID as OIDC Identity Provider
# ---------------------------------------------------------------------------
resource "aws_cognito_identity_provider" "entra_id" {
  user_pool_id  = aws_cognito_user_pool.main.id
  provider_name = "AzureEntraID"
  provider_type = "OIDC"

  provider_details = {
    client_id                = var.entra_client_id
    client_secret            = var.entra_client_secret
    authorize_scopes         = "openid profile email"
    oidc_issuer              = "https://login.microsoftonline.com/${var.entra_tenant_id}/v2.0"
    attributes_request_method = "GET"
  }

  attribute_mapping = {
    email    = "email"
    name     = "name"
    username = "sub"
  }

  lifecycle {
    ignore_changes = [provider_details["client_secret"]]
  }
}

# ---------------------------------------------------------------------------
# App Client (Confidential client - secret handled by backend Lambda)
# ---------------------------------------------------------------------------
resource "aws_cognito_user_pool_client" "main" {
  name         = "${var.project_name}-app-client"
  user_pool_id = aws_cognito_user_pool.main.id

  generate_secret = true

  supported_identity_providers = ["AzureEntraID"]

  callback_urls = ["https://${var.internal_domain}/callback"]
  logout_urls   = ["https://${var.internal_domain}/logout"]

  allowed_oauth_flows                  = ["code"]
  allowed_oauth_scopes                 = ["openid", "profile", "email"]
  allowed_oauth_flows_user_pool_client = true

  explicit_auth_flows = [
    "ALLOW_REFRESH_TOKEN_AUTH",
    "ALLOW_USER_SRP_AUTH"
  ]

  depends_on = [aws_cognito_identity_provider.entra_id]
}

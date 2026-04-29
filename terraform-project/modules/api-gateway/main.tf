###############################################################################
# Module: api-gateway
# Purpose: Private REST API Gateway with Cognito authorizer (Option A)
###############################################################################

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# ---------------------------------------------------------------------------
# REST API (Private)
# ---------------------------------------------------------------------------
resource "aws_api_gateway_rest_api" "main" {
  name = "${var.project_name}-customer-api"

  endpoint_configuration {
    types            = ["PRIVATE"]
    vpc_endpoint_ids = [var.apigw_vpce_id]
  }

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Deny"
        Principal = "*"
        Action    = "execute-api:Invoke"
        Resource  = "execute-api:/*"
        Condition = {
          StringNotEquals = {
            "aws:SourceVpce" = var.apigw_vpce_id
          }
        }
      },
      {
        Effect    = "Allow"
        Principal = "*"
        Action    = "execute-api:Invoke"
        Resource  = "execute-api:/*"
      }
    ]
  })

  tags = var.tags
}

# ---------------------------------------------------------------------------
# Cognito Authorizer
# ---------------------------------------------------------------------------
resource "aws_api_gateway_authorizer" "cognito" {
  name            = "CognitoAuthorizer"
  rest_api_id     = aws_api_gateway_rest_api.main.id
  type            = "COGNITO_USER_POOLS"
  identity_source = "method.request.header.Authorization"
  provider_arns   = [var.cognito_user_pool_arn]
}

# ---------------------------------------------------------------------------
# /customers resource
# ---------------------------------------------------------------------------
resource "aws_api_gateway_resource" "customers" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_rest_api.main.root_resource_id
  path_part   = "customers"
}

# /customers/{customerId}
resource "aws_api_gateway_resource" "customer_id" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.customers.id
  path_part   = "{customerId}"
}

# ---------------------------------------------------------------------------
# /auth resource (for token exchange - no auth required)
# ---------------------------------------------------------------------------
resource "aws_api_gateway_resource" "auth" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_rest_api.main.root_resource_id
  path_part   = "auth"
}

resource "aws_api_gateway_resource" "auth_token" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  parent_id   = aws_api_gateway_resource.auth.id
  path_part   = "token"
}

# ---------------------------------------------------------------------------
# Helper locals
# ---------------------------------------------------------------------------
locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.name

  # Methods on /customers
  customers_methods = {
    GET  = var.lambda_function_arns["customer-read"]
    POST = var.lambda_function_arns["customer-create"]
  }

  # Methods on /customers/{customerId}
  customer_id_methods = {
    GET    = var.lambda_function_arns["customer-read"]
    PUT    = var.lambda_function_arns["customer-update"]
    DELETE = var.lambda_function_arns["customer-delete"]
  }
}

# ---------------------------------------------------------------------------
# /customers — GET, POST
# ---------------------------------------------------------------------------
resource "aws_api_gateway_method" "customers" {
  for_each      = local.customers_methods
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.customers.id
  http_method   = each.key
  authorization = "COGNITO_USER_POOLS"
  authorizer_id = aws_api_gateway_authorizer.cognito.id
}

resource "aws_api_gateway_integration" "customers" {
  for_each                = local.customers_methods
  rest_api_id             = aws_api_gateway_rest_api.main.id
  resource_id             = aws_api_gateway_resource.customers.id
  http_method             = aws_api_gateway_method.customers[each.key].http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = "arn:aws:apigateway:${local.region}:lambda:path/2015-03-31/functions/${each.value}/invocations"
}

# /customers OPTIONS (CORS)
resource "aws_api_gateway_method" "customers_options" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.customers.id
  http_method   = "OPTIONS"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "customers_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.customers.id
  http_method = aws_api_gateway_method.customers_options.http_method
  type        = "MOCK"

  request_templates = {
    "application/json" = "{\"statusCode\": 200}"
  }
}

resource "aws_api_gateway_method_response" "customers_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.customers.id
  http_method = aws_api_gateway_method.customers_options.http_method
  status_code = "200"

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = true
    "method.response.header.Access-Control-Allow-Methods" = true
    "method.response.header.Access-Control-Allow-Origin"  = true
  }
}

resource "aws_api_gateway_integration_response" "customers_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.customers.id
  http_method = aws_api_gateway_method.customers_options.http_method
  status_code = aws_api_gateway_method_response.customers_options.status_code

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = "'Content-Type,Authorization'"
    "method.response.header.Access-Control-Allow-Methods" = "'GET,POST,PUT,DELETE,OPTIONS'"
    "method.response.header.Access-Control-Allow-Origin"  = "'https://${var.internal_domain}'"
  }
}

# ---------------------------------------------------------------------------
# /customers/{customerId} — GET, PUT, DELETE
# ---------------------------------------------------------------------------
resource "aws_api_gateway_method" "customer_id" {
  for_each      = local.customer_id_methods
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.customer_id.id
  http_method   = each.key
  authorization = "COGNITO_USER_POOLS"
  authorizer_id = aws_api_gateway_authorizer.cognito.id
}

resource "aws_api_gateway_integration" "customer_id" {
  for_each                = local.customer_id_methods
  rest_api_id             = aws_api_gateway_rest_api.main.id
  resource_id             = aws_api_gateway_resource.customer_id.id
  http_method             = aws_api_gateway_method.customer_id[each.key].http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = "arn:aws:apigateway:${local.region}:lambda:path/2015-03-31/functions/${each.value}/invocations"
}

# /customers/{customerId} OPTIONS (CORS)
resource "aws_api_gateway_method" "customer_id_options" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.customer_id.id
  http_method   = "OPTIONS"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "customer_id_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.customer_id.id
  http_method = aws_api_gateway_method.customer_id_options.http_method
  type        = "MOCK"

  request_templates = {
    "application/json" = "{\"statusCode\": 200}"
  }
}

resource "aws_api_gateway_method_response" "customer_id_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.customer_id.id
  http_method = aws_api_gateway_method.customer_id_options.http_method
  status_code = "200"

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = true
    "method.response.header.Access-Control-Allow-Methods" = true
    "method.response.header.Access-Control-Allow-Origin"  = true
  }
}

resource "aws_api_gateway_integration_response" "customer_id_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.customer_id.id
  http_method = aws_api_gateway_method.customer_id_options.http_method
  status_code = aws_api_gateway_method_response.customer_id_options.status_code

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = "'Content-Type,Authorization'"
    "method.response.header.Access-Control-Allow-Methods" = "'GET,POST,PUT,DELETE,OPTIONS'"
    "method.response.header.Access-Control-Allow-Origin"  = "'https://${var.internal_domain}'"
  }
}

# ---------------------------------------------------------------------------
# /auth/token — POST (token exchange, NO auth required)
# ---------------------------------------------------------------------------
resource "aws_api_gateway_method" "auth_token_post" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.auth_token.id
  http_method   = "POST"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "auth_token_post" {
  rest_api_id             = aws_api_gateway_rest_api.main.id
  resource_id             = aws_api_gateway_resource.auth_token.id
  http_method             = aws_api_gateway_method.auth_token_post.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = "arn:aws:apigateway:${local.region}:lambda:path/2015-03-31/functions/${var.token_exchange_lambda_arn}/invocations"
}

# /auth/token POST method response with CORS headers
resource "aws_api_gateway_method_response" "auth_token_post" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.auth_token.id
  http_method = aws_api_gateway_method.auth_token_post.http_method
  status_code = "200"

  response_parameters = {
    "method.response.header.Access-Control-Allow-Origin" = true
  }

  response_models = {
    "application/json" = "Empty"
  }
}

# /auth/token OPTIONS (CORS)
resource "aws_api_gateway_method" "auth_token_options" {
  rest_api_id   = aws_api_gateway_rest_api.main.id
  resource_id   = aws_api_gateway_resource.auth_token.id
  http_method   = "OPTIONS"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "auth_token_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.auth_token.id
  http_method = aws_api_gateway_method.auth_token_options.http_method
  type        = "MOCK"

  request_templates = {
    "application/json" = "{\"statusCode\": 200}"
  }
}

resource "aws_api_gateway_method_response" "auth_token_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.auth_token.id
  http_method = aws_api_gateway_method.auth_token_options.http_method
  status_code = "200"

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = true
    "method.response.header.Access-Control-Allow-Methods" = true
    "method.response.header.Access-Control-Allow-Origin"  = true
  }
}

resource "aws_api_gateway_integration_response" "auth_token_options" {
  rest_api_id = aws_api_gateway_rest_api.main.id
  resource_id = aws_api_gateway_resource.auth_token.id
  http_method = aws_api_gateway_method.auth_token_options.http_method
  status_code = aws_api_gateway_method_response.auth_token_options.status_code

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = "'Content-Type'"
    "method.response.header.Access-Control-Allow-Methods" = "'POST,OPTIONS'"
    "method.response.header.Access-Control-Allow-Origin"  = "'https://${var.internal_domain}'"
  }
}

# ---------------------------------------------------------------------------
# Lambda Permissions (allow API GW to invoke each function)
# ---------------------------------------------------------------------------
resource "aws_lambda_permission" "apigw" {
  for_each      = var.lambda_function_arns
  statement_id  = "AllowAPIGateway-${each.key}"
  action        = "lambda:InvokeFunction"
  function_name = split(":", each.value)[6]
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.main.execution_arn}/*"
}

# Token exchange Lambda permission
resource "aws_lambda_permission" "apigw_token_exchange" {
  statement_id  = "AllowAPIGateway-token-exchange"
  action        = "lambda:InvokeFunction"
  function_name = split(":", var.token_exchange_lambda_arn)[6]
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.main.execution_arn}/*"
}

# ---------------------------------------------------------------------------
# Deployment & Stage
# ---------------------------------------------------------------------------
resource "aws_api_gateway_deployment" "main" {
  rest_api_id = aws_api_gateway_rest_api.main.id

  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.customers.id,
      aws_api_gateway_resource.customer_id.id,
      aws_api_gateway_resource.auth.id,
      aws_api_gateway_resource.auth_token.id,
      jsonencode(aws_api_gateway_method.customers),
      jsonencode(aws_api_gateway_method.customer_id),
      jsonencode(aws_api_gateway_method.auth_token_post),
      jsonencode(aws_api_gateway_integration.customers),
      jsonencode(aws_api_gateway_integration.customer_id),
      jsonencode(aws_api_gateway_integration.auth_token_post),
    ]))
  }

  lifecycle { create_before_destroy = true }

  depends_on = [
    aws_api_gateway_integration.customers,
    aws_api_gateway_integration.customer_id,
    aws_api_gateway_integration.customers_options,
    aws_api_gateway_integration.customer_id_options,
  ]
}

resource "aws_api_gateway_stage" "prod" {
  deployment_id = aws_api_gateway_deployment.main.id
  rest_api_id   = aws_api_gateway_rest_api.main.id
  stage_name    = "prod"
  tags          = var.tags
}

# Molecule: API Gateway REST Route (Resource + Method + Integration), NO
# Lambda Permission.
#
# A fork of tf-molecule-apigateway-rest-route-aws, byte-for-byte identical
# except for the removed `lambda_permission` module below. Use this molecule
# when the target Lambda already has (or will have) ONE wildcard
# aws_lambda_permission covering the whole API's execution ARN, granted
# separately — the ordinary case for any Lambda serving more than a handful
# of REST API routes.
#
# ── Why this exists ─────────────────────────────────────────────────────────
#
# The parent molecule creates its own aws_lambda_permission per route,
# unconditionally, with `source_arn = "${execution_arn}/*"` — already a
# wildcard covering every stage, method and path on the API. A Lambda served
# by N routes built from that molecule therefore accumulates N byte-for-byte
# redundant statements in its resource-based policy. That policy has a hard
# 20KB ceiling (AWS Lambda PolicyLengthExceededException), and a caller
# building routes has no way to avoid the duplication: the parent molecule
# exposes no toggle to skip creating its own permission.
#
# One statement per Lambda — covering every route ever built against it,
# present or future — is sufficient and is what AWS's own guidance
# recommends for this shape. This molecule is the other half of that: routes
# built from it create no permission of their own, and the caller is
# responsible for granting exactly one shared invoke permission for the
# Lambda they target.
#
# Includes an OPTIONS method with MOCK integration for CORS preflight (no
# auth required) — unchanged from the parent molecule.

module "resource" {
  source = "git::https://github.com/PlatformStackPulse/tf-atom-apigateway-resource-aws.git?ref=351a91d73d68e5334160cd56ed844267e5c89d67"

  context     = module.this.context
  rest_api_id = var.rest_api_id
  parent_id   = var.parent_resource_id
  path_part   = var.path_part
}

module "method" {
  source = "git::https://github.com/PlatformStackPulse/tf-atom-apigateway-method-aws.git?ref=2eeef49f20745d13f75515f1a4c776b60163b6db"

  context       = module.this.context
  rest_api_id   = var.rest_api_id
  resource_id   = module.resource.id
  http_method   = var.http_method
  authorization = var.authorization
  authorizer_id = var.authorizer_id

  depends_on = [module.resource]
}

module "integration" {
  source = "git::https://github.com/PlatformStackPulse/tf-atom-apigateway-integration-aws.git?ref=c9eedb8907fc0a47be8292f26ea89166546edae4"

  context                 = module.this.context
  rest_api_id             = var.rest_api_id
  resource_id             = module.resource.id
  http_method             = module.method.http_method
  integration_type        = "AWS_PROXY"
  integration_http_method = "POST"
  uri                     = var.integration_uri

  depends_on = [module.method]
}

# NO lambda_permission module here — see this module's own top-of-file
# comment. `var.function_name` and `var.execution_arn` stay declared in
# variables.tf, unused, purely so a route switches between this molecule and
# the parent one by changing only its `source` line.

# =============================================================================
# OPTIONS method for CORS preflight (always NONE auth, MOCK integration)
# Browsers send OPTIONS before any cross-origin request with custom headers.
# Without this, authenticated routes reject preflight → CORS error.
# =============================================================================
resource "aws_api_gateway_method" "options" {
  rest_api_id   = var.rest_api_id
  resource_id   = module.resource.id
  http_method   = "OPTIONS"
  authorization = "NONE"

  depends_on = [module.resource]
}

resource "aws_api_gateway_integration" "options" {
  rest_api_id = var.rest_api_id
  resource_id = module.resource.id
  http_method = aws_api_gateway_method.options.http_method
  type        = "MOCK"

  request_templates = {
    "application/json" = "{\"statusCode\": 200}"
  }

  depends_on = [aws_api_gateway_method.options]
}

resource "aws_api_gateway_method_response" "options_200" {
  rest_api_id = var.rest_api_id
  resource_id = module.resource.id
  http_method = aws_api_gateway_method.options.http_method
  status_code = "200"

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = true
    "method.response.header.Access-Control-Allow-Methods" = true
    "method.response.header.Access-Control-Allow-Origin"  = true
  }

  depends_on = [aws_api_gateway_integration.options]
}

resource "aws_api_gateway_integration_response" "options_200" {
  rest_api_id = var.rest_api_id
  resource_id = module.resource.id
  http_method = aws_api_gateway_method.options.http_method
  status_code = aws_api_gateway_method_response.options_200.status_code

  response_parameters = {
    "method.response.header.Access-Control-Allow-Headers" = "'${var.cors_allowed_headers}'"
    "method.response.header.Access-Control-Allow-Methods" = "'${var.cors_allowed_methods}'"
    "method.response.header.Access-Control-Allow-Origin"  = "'*'"
  }

  depends_on = [aws_api_gateway_method_response.options_200]
}

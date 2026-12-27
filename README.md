# tf-molecule-apigateway-rest-route-no-permission-aws

A fork of [`tf-molecule-apigateway-rest-route-aws`](https://github.com/PlatformStackPulse/tf-molecule-apigateway-rest-route-aws),
byte-for-byte identical except that it does **not** create its own
`aws_lambda_permission`.

## Why this exists

The parent molecule creates one `aws_lambda_permission` per route,
unconditionally, with `source_arn = "${execution_arn}/*"` — already a
wildcard covering every stage, method and path on the REST API. A Lambda
served by many routes built from that molecule therefore accumulates that
many byte-for-byte redundant statements in its resource-based policy, which
has a hard 20KB limit (`PolicyLengthExceededException`). The parent molecule
exposes no way to opt a route out of creating its own permission.

Use this molecule instead when the target Lambda already has (or will have)
**one** shared `aws_lambda_permission` covering the whole API's execution
ARN, granted once by the caller. `function_name` and `execution_arn` remain
accepted, required inputs — unused here — purely so an existing route can
switch between the two molecules by changing only its `source` line.

## Usage

Identical to the parent molecule, with no lambda permission created:

```hcl
module "my_route" {
  source = "git::https://github.com/PlatformStackPulse/tf-molecule-apigateway-rest-route-no-permission-aws.git?ref=<sha>"

  namespace   = var.namespace
  environment = var.environment
  name        = "my-route"

  rest_api_id        = var.rest_api_id
  parent_resource_id = module.parent.id
  path_part          = "my-path"
  http_method        = "GET"
  authorization      = "CUSTOM"
  authorizer_id      = var.authorizer_id

  integration_uri = var.api_invoke_arn
  function_name   = var.api_function_name # unused, kept for interface parity
  execution_arn   = var.execution_arn     # unused, kept for interface parity

  cors_allowed_headers = var.cors_allowed_headers
  cors_allowed_methods = var.cors_allowed_methods
}
```

Grant the Lambda's ONE shared invoke permission separately, once, covering
every route built from this molecule (present and future):

```hcl
module "api_invoke_permission" {
  source = "git::https://github.com/PlatformStackPulse/tf-atom-lambda-permission-aws.git?ref=v1.1.0"

  namespace   = var.namespace
  environment = var.environment
  name        = "api-invoke"

  action        = "lambda:InvokeFunction"
  function_name = module.lambda["api"].function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${module.rest_api.execution_arn}/*"
}
```

## Provenance

Forked 2026-09-08 after a real `terraform apply` in a downstream project hit
the 20KB Lambda policy limit from exactly this duplication.

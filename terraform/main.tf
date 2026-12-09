provider "aws" {
  region = var.aws_region
}

data "archive_file" "lambda" {
  type        = "zip"
  source_file = "${path.module}/../lambda/lambdafunction.py"
  output_path = "${path.module}/lambda.zip"
}

resource "aws_dynamodb_table" "companys_employees" {
  name         = "companys_employees-table"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }
}

resource "aws_iam_role" "lambda" {
  name = "companys_employees_directory_lambda_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRole"
      Principal = {
        Service = "lambda.amazonaws.com"
      }
    }]
  })
}

resource "aws_iam_role_policy" "lambda_dynamodb" {
  name = "companys_employees-directory-dynamodb-access"
  role = aws_iam_role.lambda.id
  policy = replace(
    file("${path.module}/../lambda/iam-role-policy"),
    "__EMPLOYEE_TABLE_ARN__",
    aws_dynamodb_table.companys_employees.arn
  )
}

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = companys_employees_aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_lambda_function" "employee_api" {
  function_name    = "companys_employees-directory-api"
  role             = aws_iam_role.lambda.arn
  handler          = "lambdafunction.lambda_handler"
  runtime          = "python3.12"
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  timeout          = 10

  environment {
    variables = {
      TABLE_NAME     = aws_dynamodb_table.employees.name
      ALLOWED_ORIGIN = "http://${aws_s3_bucket_website_configuration.site.website_endpoint}"
    }
  }
}

resource "aws_api_gateway_rest_api" "employee_api" {
  name        = "companys_employees-directory-api"
  description = "Employee directory API"
}

resource "aws_api_gateway_resource" "employees" {
  rest_api_id = aws_api_gateway_rest_api.employee_api.id
  parent_id   = aws_api_gateway_rest_api.employee_api.root_resource_id
  path_part   = "employees"
}

resource "aws_api_gateway_method" "employees" {
  for_each = toset(["GET", "POST", "OPTIONS"])

  rest_api_id   = aws_api_gateway_rest_api.employee_api.id
  resource_id   = aws_api_gateway_resource.employees.id
  http_method   = each.value
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "employees" {
  for_each = aws_api_gateway_method.employees

  rest_api_id             = aws_api_gateway_rest_api.employee_api.id
  resource_id             = aws_api_gateway_resource.employees.id
  http_method             = each.value.http_method
  integration_http_method = "POST"
  type                    = "AWS_PROXY"
  uri                     = aws_lambda_function.employee_api.invoke_arn
}

resource "aws_lambda_permission" "api_gateway" {
  for_each = aws_api_gateway_method.employees

  statement_id  = "AllowExecutionFromAPIGateway${each.value.http_method}"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.employee_api.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.employee_api.execution_arn}/*/${each.value.http_method}/employees"
}

resource "aws_api_gateway_deployment" "employee_api" {
  rest_api_id = aws_api_gateway_rest_api.employee_api.id

  triggers = {
    redeployment = sha1(jsonencode([
      aws_api_gateway_resource.employees.id,
      aws_api_gateway_method.employees,
      aws_api_gateway_integration.employees
    ]))
  }

  depends_on = [
    aws_api_gateway_integration.employees
  ]

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_api_gateway_stage" "employee_api" {
  rest_api_id   = aws_api_gateway_rest_api.employee_api.id
  deployment_id = aws_api_gateway_deployment.employee_api.id
  stage_name    = var.api_stage_name
}

resource "aws_s3_bucket" "site" {
  bucket_prefix = "employee-directory-"
}

resource "aws_s3_bucket_ownership_controls" "site" {
  bucket = aws_s3_bucket.site.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "site" {
  bucket = aws_s3_bucket.site.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = false
  restrict_public_buckets = false
}

resource "aws_s3_bucket_website_configuration" "site" {
  bucket = aws_s3_bucket.site.id

  index_document {
    suffix = "index.html"
  }
}

resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = replace(
    file("${path.module}/../lambda/s3 bucket/bucket-policy"),
    "__WEBSITE_BUCKET_ARN__",
    aws_s3_bucket.site.arn
  )

  depends_on = [
    aws_s3_bucket_public_access_block.site
  ]
}

locals {
  api_url      = "https://${aws_api_gateway_rest_api.employee_api.id}.execute-api.${var.aws_region}.amazonaws.com/${aws_api_gateway_stage.employee_api.stage_name}/employees"
  website_html = replace(file("${path.module}/../index.html"), "__API_URL__", local.api_url)
}

resource "aws_s3_object" "index" {
  bucket       = aws_s3_bucket.site.id
  key          = "index.html"
  content      = local.website_html
  content_type = "text/html"
  source_hash  = md5(local.website_html)

  depends_on = [
    aws_s3_bucket_policy.site,
    aws_api_gateway_stage.employee_api
  ]
}

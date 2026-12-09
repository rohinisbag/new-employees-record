output "api_url" {
  description = "Employee API endpoint."
  value       = "https://${aws_api_gateway_rest_api.employee_api.id}.execute-api.${var.aws_region}.amazonaws.com/${aws_api_gateway_stage.employee_api.stage_name}/employees"
}

output "website_url" {
  description = "S3 static website URL (HTTP)."
  value       = "http://${aws_s3_bucket_website_configuration.site.website_endpoint}"
}

output "website_bucket_name" {
  description = "S3 bucket containing index.html."
  value       = aws_s3_bucket.site.bucket
}

output "cloudfront_url" {
  description = "Employee Directory CloudFront URL"
  value       = "https://${aws_cloudfront_distribution.site.domain_name}"
}
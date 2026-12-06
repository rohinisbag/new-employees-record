variable "aws_region" {
  description = "AWS region for the employee directory resources."
  type        = string
  default     = "ap-southeast-2"
}

variable "api_stage_name" {
  description = "API Gateway deployment stage."
  type        = string
  default     = "v1"
}

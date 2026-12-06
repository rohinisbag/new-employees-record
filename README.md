# Employee directory deployment

Terraform provisions the DynamoDB table, Lambda function, API Gateway REST API, and a public S3 static website bucket. Applying the configuration also uploads `index.html` with the generated API URL.

The website bucket is intentionally public for static website hosting and serves over HTTP. Do not put private content in it.

## Prerequisites

- Terraform 1.10.5 or later
- An AWS account with permissions to create the resources in `terraform/`
- A pre-created, private S3 bucket for Terraform state. Enable bucket versioning and keep public access blocked on this state bucket.
- GitHub Actions configured to assume an AWS IAM role using GitHub OIDC

Set these GitHub repository values:

- Variable `AWS_REGION` (defaults to `ap-southeast-2` in local Terraform runs)
- Variable `TF_STATE_BUCKET` (name of the pre-created Terraform state bucket)
- Secret `AWS_ROLE_ARN` (role ARN trusted for this repository's GitHub OIDC identity)

The role must be allowed to manage the Terraform resources and access the state bucket, including state-object read/write and S3 lock-file read/write/delete.

## Deploy locally

From `terraform/`, initialize the remote backend and apply:

```shell
terraform init \
  -backend-config="bucket=YOUR_PRIVATE_STATE_BUCKET" \
  -backend-config="key=employee-directory/terraform.tfstate" \
  -backend-config="region=ap-southeast-2" \
  -backend-config="use_lockfile=true"
terraform apply
```

The GitHub Actions workflow runs the same apply on pushes to `main` that change `website2/`, or on manual dispatch. Terraform outputs the website URL and API URL after deployment.

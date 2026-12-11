# Source this: points the AWS CLI at LocalStack with dummy credentials.
export AWS_ACCESS_KEY_ID=test
export AWS_SECRET_ACCESS_KEY=test
export AWS_DEFAULT_REGION=us-east-1
export MSYS_NO_PATHCONV=1
EP="--endpoint-url http://127.0.0.1:4566"
BUCKET=nexabank-prod-audit-trail

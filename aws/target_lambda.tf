# Target 6: Real AWS Lambda Functions (Node.js 20 + Python 3.12) + minimal read-only IAM profile on karon-server
resource "aws_iam_role" "lambda_exec" {
  count = var.enable_aws_lambda ? 1 : 0
  name  = "karon-lab-lambda-exec-${random_id.suffix.hex}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

data "archive_file" "lambda_node" {
  count       = var.enable_aws_lambda ? 1 : 0
  type        = "zip"
  output_path = "${path.module}/../.lab-secrets/lambda-node.zip"

  source {
    content  = "exports.handler = async () => ({ statusCode: 200, body: JSON.stringify({ service: 'orders-lambda', ok: true }) });"
    filename = "index.js"
  }
}

data "archive_file" "lambda_python" {
  count       = var.enable_aws_lambda ? 1 : 0
  type        = "zip"
  output_path = "${path.module}/../.lab-secrets/lambda-python.zip"

  source {
    content  = "def handler(event, context):\n    return {'statusCode': 200, 'body': 'billing-lambda-ok'}\n"
    filename = "index.py"
  }
}

resource "aws_lambda_function" "orders_node" {
  count            = var.enable_aws_lambda ? 1 : 0
  function_name    = "karon-lab-orders-node-${random_id.suffix.hex}"
  role             = aws_iam_role.lambda_exec[0].arn
  handler          = "index.handler"
  runtime          = "nodejs20.x"
  filename         = data.archive_file.lambda_node[0].output_path
  source_code_hash = data.archive_file.lambda_node[0].output_base64sha256
  memory_size      = 128
  timeout          = 5
}

resource "aws_lambda_function" "billing_python" {
  count            = var.enable_aws_lambda ? 1 : 0
  function_name    = "karon-lab-billing-py-${random_id.suffix.hex}"
  role             = aws_iam_role.lambda_exec[0].arn
  handler          = "index.handler"
  runtime          = "python3.12"
  filename         = data.archive_file.lambda_python[0].output_path
  source_code_hash = data.archive_file.lambda_python[0].output_base64sha256
  memory_size      = 128
  timeout          = 5
}

# Read-only EC2 instance profile attached to karon-server (strictly lambda:ListFunctions)
resource "aws_iam_role" "lambda_collector" {
  count = var.enable_aws_lambda ? 1 : 0
  name  = "karon-lab-collector-ro-${random_id.suffix.hex}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "lambda_collector_ro" {
  count = var.enable_aws_lambda ? 1 : 0
  name  = "karon-lambda-paas-readonly"
  role  = aws_iam_role.lambda_collector[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "lambda:ListFunctions",
        "lambda:ListTags",
        "rds:DescribeDBInstances",
        "kafka:ListClusters",
        "elasticache:DescribeCacheClusters",
        "eks:ListClusters",
        "eks:DescribeCluster",
      ]
      Resource = "*"
    }]
  })
}

resource "aws_iam_instance_profile" "lambda_collector" {
  count = var.enable_aws_lambda ? 1 : 0
  name  = "karon-lab-collector-profile-${random_id.suffix.hex}"
  role  = aws_iam_role.lambda_collector[0].name
}

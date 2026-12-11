data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_s3_bucket" "artefacts" {
  bucket        = "${local.prefix}-artefacts-${local.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "artefacts" {
  bucket                  = aws_s3_bucket.artefacts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_security_group" "app" {
  name        = "${local.prefix}-app-sg"
  description = "App tier: no inbound; web egress only, filtered by Network Firewall"
  vpc_id      = aws_vpc.main.id

  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_iam_role" "probe" {
  name = "${local.prefix}-probe"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "probe_ssm" {
  role       = aws_iam_role.probe.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "probe_s3" {
  role       = aws_iam_role.probe.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

resource "aws_iam_instance_profile" "probe" {
  name = "${local.prefix}-probe"
  role = aws_iam_role.probe.name
}

resource "aws_instance" "probe" {
  ami                         = data.aws_ssm_parameter.al2023.value
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.app.id
  vpc_security_group_ids      = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.probe.name
  associate_public_ip_address = false
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
  }

  user_data = <<-EOT
    #!/bin/bash
    mkdir -p /opt/nexabank
    cat > /opt/nexabank/probe.sh <<'PROBE'
    #!/bin/bash
    egress() {
      printf '%-42s ' "$1"
      code=$(curl -s -o /dev/null -w '%%{http_code}' --max-time 8 "$2")
      rc=$?
      if [ $rc -eq 0 ]; then echo "REACHED (HTTP $code)"; else echo "BLOCKED (curl exit $rc)"; fi
    }
    echo "== Egress from the app tier =="
    egress "Approved: M-Pesa Daraja sandbox" https://sandbox.safaricom.co.ke/oauth/v1/generate
    egress "Unapproved: OpenAI API" https://api.openai.com/v1/models
    egress "Unapproved: Anthropic API" https://api.anthropic.com
    egress "Unapproved: pastebin.com" https://pastebin.com
    egress "Unapproved: raw IP over HTTP" http://1.1.1.1
    echo
    echo "== Instance metadata (credential theft path) =="
    printf '%-42s ' "IMDSv1, no token"
    echo "HTTP $(curl -s -o /dev/null -w '%%{http_code}' --max-time 3 http://169.254.169.254/latest/meta-data/iam/security-credentials/)"
    TOKEN=$(curl -s -X PUT --max-time 3 http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 60')
    printf '%-42s ' "IMDSv2, with session token"
    echo "HTTP $(curl -s -o /dev/null -w '%%{http_code}' --max-time 3 -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/instance-id)"
    echo
    echo "== S3 through the gateway endpoint =="
    printf '%-42s ' "Own-account bucket"
    aws s3 ls s3://${aws_s3_bucket.artefacts.bucket} --region ${var.aws_region} >/dev/null 2>&1 && echo "ALLOWED" || echo "DENIED"
    printf '%-42s ' "Foreign-account bucket (exfil target)"
    out=$(aws s3 ls s3://noaa-ghcn-pds/ --region ${var.aws_region} 2>&1) && echo "ALLOWED" || { echo "DENIED"; echo "$out" | head -2 | sed 's/^/    /'; }
    PROBE
    chmod +x /opt/nexabank/probe.sh
  EOT

  depends_on = [
    aws_route.app_default_via_firewall,
    aws_route.public_return_via_firewall,
    aws_vpc_endpoint.interface,
  ]

  tags = { Name = "${local.prefix}-probe" }
}

output "probe_instance_id" {
  value = aws_instance.probe.id
}

output "firewall_endpoint_id" {
  value = local.firewall_endpoint_id
}

output "firewall_alert_logs" {
  value = aws_cloudwatch_log_group.firewall_alert.name
}

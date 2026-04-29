###############################################################################
# Module: acm-certificate
# Purpose: Import self-signed certificate for the Internal ALB
###############################################################################

# Generate self-signed TLS cert via Terraform TLS provider
resource "tls_private_key" "self_signed" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "tls_self_signed_cert" "self_signed" {
  private_key_pem = tls_private_key.self_signed.private_key_pem

  subject {
    common_name  = var.domain_name
    organization = var.organization
  }

  validity_period_hours = 8760 # 1 year

  allowed_uses = [
    "key_encipherment",
    "digital_signature",
    "server_auth",
  ]
}

resource "aws_acm_certificate" "self_signed" {
  private_key      = tls_private_key.self_signed.private_key_pem
  certificate_body = tls_self_signed_cert.self_signed.cert_pem

  tags = merge(var.tags, { Name = "${var.project_name}-self-signed-cert" })

  lifecycle { create_before_destroy = true }
}

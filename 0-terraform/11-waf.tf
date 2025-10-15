resource "aws_wafv2_ip_set" "blocked" {
  name               = "${var.project_name}-blocked-ipset"
  description        = "Bloqueo de IPs"
  scope              = "REGIONAL"
  ip_address_version = "IPV4"
  addresses          = [var.block_ip]
}

resource "aws_wafv2_web_acl" "webacl" {
  name  = "${var.project_name}-webacl"
  scope = "REGIONAL"

  default_action {
    allow {}
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    sampled_requests_enabled   = true
    metric_name                = "${var.project_name}-waf"
  }

  rule {
    name     = "BlockSpecificIP"
    priority = 1

    action {
      block {}
    }

    statement {
      ip_set_reference_statement {
        arn = aws_wafv2_ip_set.blocked.arn
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      sampled_requests_enabled   = true
      metric_name                = "block-specific-ip"
    }
  }
}

resource "aws_wafv2_web_acl_association" "assoc" {
  resource_arn = aws_lb.app_alb.arn
  web_acl_arn  = aws_wafv2_web_acl.webacl.arn
}

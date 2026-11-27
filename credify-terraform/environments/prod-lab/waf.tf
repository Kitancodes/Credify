# ============================================================
# CREDIFY WAF (attached to CloudFront) - deliberately in us-east-1
# AWS only allows a CloudFront-scoped WAF in us-east-1. All other
# Credify resources stay in af-south-1 (Cape Town).
# ============================================================

provider "aws" {
  alias   = "us_east_1"
  region  = "us-east-1"
  profile = var.aws_profile

  default_tags {
    tags = local.common_tags
  }
}

resource "aws_wafv2_web_acl" "credify_cloudfront" {
  provider = aws.us_east_1

  name        = "olakitan-credify-prod-cloudfront-waf"
  description = "WAF protection for the Credify production CloudFront distribution"
  scope       = "CLOUDFRONT"

  default_action {
    allow {}
  }

  # Limit excessive requests from a single IP (per 5 minutes)
  rule {
    name     = "RateLimit"
    priority = 0

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit              = 2000
        aggregate_key_type = "IP"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "OlakitanCredifyRateLimit"
      sampled_requests_enabled   = true
    }
  }

  # AWS common web application protections
  rule {
    name     = "AWSCommonRuleSet"
    priority = 1

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"

        # Odoo sends large JSON request bodies; count instead of block this one rule
        rule_action_override {
          name = "SizeRestrictions_BODY"
          action_to_use {
            count {}
          }
        }
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "OlakitanCredifyCommonRules"
      sampled_requests_enabled   = true
    }
  }

  # Protection against known malicious request patterns
  rule {
    name     = "AWSKnownBadInputs"
    priority = 2

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesKnownBadInputsRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "OlakitanCredifyBadInputs"
      sampled_requests_enabled   = true
    }
  }

  # AWS malicious IP reputation protection
  rule {
    name     = "AWSIPReputation"
    priority = 3

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesAmazonIpReputationList"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name                = "OlakitanCredifyIPReputation"
      sampled_requests_enabled   = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name                = "OlakitanCredifyProductionWAF"
    sampled_requests_enabled   = true
  }

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-cloudfront-waf"
  })
}

# WAF audit logs (name must start with aws-waf-logs-)
resource "aws_cloudwatch_log_group" "waf" {
  provider = aws.us_east_1

  name              = "aws-waf-logs-olakitan-credify-prod"
  retention_in_days = 30

  tags = merge(local.common_tags, {
    Name = "olakitan-credify-prod-waf-logs"
  })
}

resource "aws_wafv2_web_acl_logging_configuration" "credify" {
  provider = aws.us_east_1

  resource_arn            = aws_wafv2_web_acl.credify_cloudfront.arn
  log_destination_configs = [aws_cloudwatch_log_group.waf.arn]
}

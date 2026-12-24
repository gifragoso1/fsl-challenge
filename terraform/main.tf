# In this file put all the logic to crete the proper infraestructure
terraform {
    required_version = ">= 1.17"
    required_providers {
        aws = {
            source  = "hashicorp/aws"
            version = "~> 5.0"
        }
    }
    
    backend "s3" {
        region = "us-east-2"
        use_lockfile = true            # Add the provideres according to the challenges
    }
}

provider "aws" {
    region = "us-east-2"
}

variable "environment" {
    description = "The environment for the infrastructure"
    type        = string
}

data "aws_availability_zones" "me" {}

locals {
    name = "gifragoso-${var.environment}-${aws_availability_zones.me.account_id}"
}

resource "aws_s3_bucket" "app" {
    bucket = "${local.name}-app"
    force_destroy = true
}

resource "aws_s3_bucket" "logs" {
    bucket = "${local.name}-logs"
    force_destroy = true
}

resource "aws_s3_bucket_ownership_controls" "logs" {
    bucket = aws_s3_bucket.log.id
    rule {
        object_ownership = "BucketOwnerPreferred"
    }
}
resource "aws_cloudfront_origin_access_control" "app" {
    name = local.name
    origin_access_control_origin_type = "s3"
    signing_behavior = "always"
    signing_protocol = "sigv4"
}

resource "aws_cloudfront_distribution" "app" {
    enabled = true
    default_root_object = "index.html"

    depends_on = [aws_s3_bucket_ownership_controls.logs]

    origin {
        domain_name = aws_s3_bucket.app.bucket_regional_domain_name  
        origin_id = "app"
        origin_access_control_id = aws_s3_bucket_ownership_controls.app.id
    }

    default_cache_behavior {
        target_origin_id = "app"
        viewer_protocol_policy = "redirect-to-https"
        allowed_methods  = ["GET", "HEAD"]
        cached_methods   = ["GET", "HEAD"]
        cache_policy_id = "CachingOptimized"
    }

    logging_config {
        bucket = aws_s3_bucket.logs.bucket_regional_domain_name
    }

    restrictions {
        geo_restriction {
            restriction_type = "none"
        }
    }

    viewer_certificate {
        cloudfront_default_certificate = true
    }
}

    resource "aws_s3_bucket_policy" "app" {
        bucket = aws_s3_bucket.app.id
        policy = jsonencode({
            Version = "2012-10-17"
            Statement = [
                {
                    Effect = "Allow"
                    Principal = { Service = "cloudfront.amazonaws.com" }
                    Action = "s3:GetObject"
                    Resource = "${aws_s3_bucket.app.arn}/*"
                    Condition = {
                        StringEquals = {
                            "aws:SourceArn" = aws_cloudfront_distribution.app.arn                
                        }
                    }
                }
            ]
        })
    }

    output "bucket"{
        value = aws_s3_bucket.app.id
    }

    output "distribution_id" {
        value = aws_cloudfront_distribution.app.id
    }

    output "url" {
        value = "https://${aws_cloudfront_distribution.app.domain_name}"
    }

# Add the resources relatedo to the provider
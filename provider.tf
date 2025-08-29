provider "aws" {
  region  = var.region
  profile = var.aws_profile
}

# Common tags
locals {
  common_tags = {
    Project = var.project_name
    Managed = "terraform"
  }
}

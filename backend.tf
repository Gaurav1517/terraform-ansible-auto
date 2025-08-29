# S3 backend (edit via backend.hcl at init time)
terraform {
  backend "s3" {
    bucket  = "tf-backend-state-bucket-2025"
    key     = "terraform-ansible-auto/terraform.tfstate"
    region  = "ap-south-1"
    profile = "tf-user"
  }
}

# Create a backend.hcl file (not committed) with:
# bucket         = "YOUR_S3_BUCKET_NAME"
# key            = "terraform-ansible-auto/terraform.tfstate"
# region         = "ap-south-1"
# dynamodb_table = "YOUR_LOCK_TABLE"
#
# Then run:
#   terraform init -backend-config=backend.hcl

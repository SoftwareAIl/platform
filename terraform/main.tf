provider "aws"{region=us-east-1;
}
resource "aws_s3_bucket" "my_first_bucket" {
  bucket = "aashritha-my-first-bucket-2026-demo"  # must be globally unique
}
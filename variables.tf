variable "project_name" {
  description = "Project name used for tagging and key names"
  type        = string
  default     = "terraform-ansible-auto"
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "aws_profile" {
  description = "AWS CLI profile to use"
  type        = string
  default     = "tf-user"
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.20.0.0/16"
}

variable "azs" {
  description = "Availability zones to use"
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs (must match azs length)"
  type        = list(string)
  default     = ["10.20.1.0/24", "10.20.2.0/24"]
}

variable "allowed_ssh_cidr" {
  description = "CIDR allowed to SSH. For demo only. Restrict in real use."
  type        = string
  default     = "0.0.0.0/0"
}

variable "controller_instance_type" {
  description = "EC2 instance type for Ansible controller"
  type        = string
  default     = "t3.micro"
}

variable "app_instance_type" {
  description = "EC2 instance type for app server"
  type        = string
  default     = "t3.micro"
}

variable "root_volume_size_gb" {
  description = "Root volume size (GiB)"
  type        = number
  default     = 20
}

variable "repo_url" {
  description = "Git repo URL of your React app"
  type        = string
  default     = "https://github.com/Gaurav1517/portfolio-react-app.git"
}

variable "repo_branch" {
  description = "Branch to checkout"
  type        = string
  default     = "main"
}

variable "domain_name" {
  description = "Optional domain for Nginx server_name. Leave empty to use '_'."
  type        = string
  default     = ""
}

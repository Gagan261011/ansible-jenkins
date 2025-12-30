# =============================================================================
# Input Variables
# =============================================================================

variable "aws_region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-east-1"
}

variable "instance_type" {
  description = "EC2 instance type for all VMs"
  type        = string
  default     = "t3.medium"
}

variable "my_cidr" {
  description = "Your public IP CIDR for SSH access to Jenkins (e.g., 1.2.3.4/32)"
  type        = string
  default     = "0.0.0.0/0" # WARNING: Open for demo; restrict in production
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "project_name" {
  description = "Project name used for resource naming"
  type        = string
  default     = "jenkins-ansible-demo"
}

variable "app_port" {
  description = "Port for the Java application"
  type        = number
  default     = 8080
}

variable "jenkins_port" {
  description = "Port for Jenkins web UI"
  type        = number
  default     = 8080
}

variable "jenkins_admin_user" {
  description = "Jenkins admin username"
  type        = string
  default     = "admin"
}

variable "app_allowed_cidr" {
  description = "CIDR allowed to access the application (0.0.0.0/0 for public)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "enable_sanity_check" {
  description = "Enable automatic sanity check at end of terraform apply"
  type        = bool
  default     = true
}

variable "sanity_timeout_minutes" {
  description = "Timeout for sanity checks in minutes"
  type        = number
  default     = 20
}

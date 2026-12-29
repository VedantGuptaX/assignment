# General

variable "project" {
  description = "Project name, used as the resource name prefix."
  type        = string
}

variable "environment" {
  description = "Environment name."
  type        = string

  validation {
    condition     = var.environment == "prod"
    error_message = "This root module only deploys the prod environment."
  }
}

variable "owner" {
  description = "Owning team, applied as a default tag."
  type        = string
}

variable "aws_region" {
  description = "AWS region."
  type        = string
}

# Network

variable "vpc_cidr" {
  description = "VPC CIDR block."
  type        = string
}

variable "availability_zones" {
  description = "AZs to use (at least two)."
  type        = list(string)
}

variable "single_nat_gateway" {
  description = "One shared NAT gateway instead of one per AZ."
  type        = bool
}

variable "enable_flow_logs" {
  description = "Enable VPC flow logs."
  type        = bool
}

# Application (ECS/Fargate)

variable "container_image" {
  description = "Application container image."
  type        = string
}

variable "container_port" {
  description = "Port the container listens on."
  type        = number
}

variable "health_check_path" {
  description = "ALB health check path."
  type        = string
}

variable "task_cpu" {
  description = "Fargate task CPU units."
  type        = number
}

variable "task_memory" {
  description = "Fargate task memory (MiB)."
  type        = number
}

variable "desired_count" {
  description = "Initial number of tasks."
  type        = number
}

variable "min_capacity" {
  description = "Autoscaling minimum tasks."
  type        = number
}

variable "max_capacity" {
  description = "Autoscaling maximum tasks."
  type        = number
}

variable "log_retention_days" {
  description = "CloudWatch log retention for app logs."
  type        = number
}

variable "container_insights" {
  description = "Enable ECS Container Insights."
  type        = bool
}

variable "certificate_arn" {
  description = "ACM certificate ARN for HTTPS (null = HTTP only)."
  type        = string
  default     = null
}

variable "alb_deletion_protection" {
  description = "ALB deletion protection."
  type        = bool
}

# Database (RDS PostgreSQL)

variable "db_engine_version" {
  description = "PostgreSQL version."
  type        = string
}

variable "db_instance_class" {
  description = "RDS instance class."
  type        = string
}

variable "db_name" {
  description = "Database name."
  type        = string
}

variable "db_allocated_storage" {
  description = "Initial storage (GiB)."
  type        = number
}

variable "db_max_allocated_storage" {
  description = "Storage autoscaling ceiling (GiB)."
  type        = number
}

variable "db_multi_az" {
  description = "Multi-AZ standby."
  type        = bool
}

variable "db_backup_retention_days" {
  description = "Automated backup retention (days)."
  type        = number
}

variable "db_deletion_protection" {
  description = "RDS deletion protection."
  type        = bool
}

variable "db_skip_final_snapshot" {
  description = "Skip final snapshot on destroy."
  type        = bool
}

variable "db_performance_insights" {
  description = "Enable Performance Insights."
  type        = bool
}

variable "db_apply_immediately" {
  description = "Apply DB modifications immediately instead of in the maintenance window."
  type        = bool
}

variable "name" {
  description = "Name prefix for all resources (e.g. hotel-dev)."
  type        = string
}

variable "aws_region" {
  description = "Region, used for the awslogs log driver."
  type        = string
}

# Networking

variable "vpc_id" {
  description = "VPC to deploy into."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR; ECS tasks may reach the database port only inside it."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the ALB."
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Private subnets for ECS tasks."
  type        = list(string)
}

variable "alb_ingress_cidrs" {
  description = "CIDRs allowed to reach the ALB."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "certificate_arn" {
  description = "ACM certificate for HTTPS. When null the ALB serves plain HTTP only."
  type        = string
  default     = null
}

variable "alb_deletion_protection" {
  description = "Protect the ALB from accidental deletion."
  type        = bool
  default     = false
}

# Container

variable "container_name" {
  description = "Container name inside the task definition."
  type        = string
  default     = "app"
}

variable "container_image" {
  description = "Container image to run (pin a tag or digest)."
  type        = string
}

variable "container_port" {
  description = "Port the container listens on."
  type        = number
  default     = 80
}

variable "container_environment" {
  description = "Extra plain-text environment variables for the container."
  type        = map(string)
  default     = {}
}

variable "health_check_path" {
  description = "ALB target group health check path."
  type        = string
  default     = "/"
}

variable "task_cpu" {
  description = "Fargate task CPU units (256, 512, 1024, ...)."
  type        = number

  validation {
    condition     = contains([256, 512, 1024, 2048, 4096, 8192, 16384], var.task_cpu)
    error_message = "task_cpu must be a valid Fargate CPU value."
  }
}

variable "task_memory" {
  description = "Fargate task memory in MiB (must be a valid pairing with task_cpu)."
  type        = number
}

variable "log_retention_days" {
  description = "CloudWatch log retention for the application logs."
  type        = number
  default     = 14
}

variable "container_insights" {
  description = "Enable CloudWatch Container Insights on the cluster."
  type        = bool
  default     = false
}

# Capacity

variable "desired_count" {
  description = "Initial number of tasks."
  type        = number
}

variable "min_capacity" {
  description = "Autoscaling minimum task count."
  type        = number
}

variable "max_capacity" {
  description = "Autoscaling maximum task count."
  type        = number
}

variable "cpu_target_utilization" {
  description = "Target average CPU utilisation (%) for scaling."
  type        = number
  default     = 60
}

# Database wiring

variable "db_host" {
  description = "Database hostname passed to the container."
  type        = string
}

variable "db_port" {
  description = "Database port."
  type        = number
  default     = 5432
}

variable "db_name" {
  description = "Database name passed to the container."
  type        = string
}

variable "db_secret_arn" {
  description = "Secrets Manager ARN holding the DB credentials (JSON with username/password)."
  type        = string
}

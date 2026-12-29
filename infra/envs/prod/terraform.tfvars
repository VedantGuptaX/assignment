# prod: highly available, protected, longer retention.
project     = "hotel"
environment = "prod"
owner       = "platform-team"
aws_region  = "ap-south-1"

# Network
vpc_cidr           = "10.20.0.0/16"
availability_zones = ["ap-south-1a", "ap-south-1b", "ap-south-1c"]
single_nat_gateway = false # one NAT per AZ: no cross-AZ single point of failure
enable_flow_logs   = true

# Application
container_image    = "public.ecr.aws/nginx/nginx:1.27-alpine"
container_port     = 80
health_check_path  = "/"
task_cpu           = 1024
task_memory        = 2048
desired_count      = 3
min_capacity       = 3
max_capacity       = 10
log_retention_days = 90
container_insights = true
# certificate_arn = "arn:aws:acm:ap-south-1:<account-id>:certificate/<id>"  # enables HTTPS + 80->443 redirect
alb_deletion_protection = true

# Database
db_engine_version        = "16.6"
db_instance_class        = "db.m7g.large"
db_name                  = "hotel"
db_allocated_storage     = 100
db_max_allocated_storage = 500
db_multi_az              = true
db_backup_retention_days = 30   # longer retention / PITR window
db_deletion_protection   = true # cannot be deleted by accident
db_skip_final_snapshot   = false
db_performance_insights  = true
db_apply_immediately     = false

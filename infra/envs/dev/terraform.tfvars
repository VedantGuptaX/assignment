# dev: small, cheap, disposable.
project     = "hotel"
environment = "dev"
owner       = "platform-team"
aws_region  = "ap-south-1"

# Network
vpc_cidr           = "10.10.0.0/16"
availability_zones = ["ap-south-1a", "ap-south-1b"]
single_nat_gateway = true # one NAT to save cost
enable_flow_logs   = false

# Application
container_image         = "public.ecr.aws/nginx/nginx:1.27-alpine"
container_port          = 80
health_check_path       = "/"
task_cpu                = 256
task_memory             = 512
desired_count           = 1
min_capacity            = 1
max_capacity            = 2
log_retention_days      = 7
container_insights      = false
alb_deletion_protection = false

# Database
db_engine_version        = "16.6"
db_instance_class        = "db.t4g.micro"
db_name                  = "hotel"
db_allocated_storage     = 20
db_max_allocated_storage = 50
db_multi_az              = false
db_backup_retention_days = 1     # shorter retention
db_deletion_protection   = false # dev can be torn down freely
db_skip_final_snapshot   = true
db_performance_insights  = false
db_apply_immediately     = true

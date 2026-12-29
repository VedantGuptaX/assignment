locals {
  name = "${var.project}-${var.environment}"
}

module "network" {
  source = "../../modules/network"

  name               = local.name
  vpc_cidr           = var.vpc_cidr
  availability_zones = var.availability_zones
  single_nat_gateway = var.single_nat_gateway
  enable_flow_logs   = var.enable_flow_logs
}

module "ecs" {
  source = "../../modules/ecs"

  name       = local.name
  aws_region = var.aws_region

  vpc_id                  = module.network.vpc_id
  vpc_cidr                = module.network.vpc_cidr
  public_subnet_ids       = module.network.public_subnet_ids
  private_subnet_ids      = module.network.private_app_subnet_ids
  certificate_arn         = var.certificate_arn
  alb_deletion_protection = var.alb_deletion_protection

  container_image    = var.container_image
  container_port     = var.container_port
  health_check_path  = var.health_check_path
  task_cpu           = var.task_cpu
  task_memory        = var.task_memory
  desired_count      = var.desired_count
  min_capacity       = var.min_capacity
  max_capacity       = var.max_capacity
  log_retention_days = var.log_retention_days
  container_insights = var.container_insights

  container_environment = {
    APP_ENV = var.environment
  }

  db_host       = module.rds.address
  db_port       = module.rds.port
  db_name       = module.rds.db_name
  db_secret_arn = module.rds.master_user_secret_arn
}

module "rds" {
  source = "../../modules/rds"

  name       = local.name
  vpc_id     = module.network.vpc_id
  subnet_ids = module.network.private_data_subnet_ids

  # The only thing allowed to reach the database is the ECS service.
  allowed_security_group_ids = [module.ecs.service_security_group_id]

  engine_version               = var.db_engine_version
  instance_class               = var.db_instance_class
  db_name                      = var.db_name
  allocated_storage            = var.db_allocated_storage
  max_allocated_storage        = var.db_max_allocated_storage
  multi_az                     = var.db_multi_az
  backup_retention_days        = var.db_backup_retention_days
  deletion_protection          = var.db_deletion_protection
  skip_final_snapshot          = var.db_skip_final_snapshot
  performance_insights_enabled = var.db_performance_insights
  apply_immediately            = var.db_apply_immediately
}

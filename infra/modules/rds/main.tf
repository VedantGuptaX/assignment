locals {
  identifier     = "${var.name}-postgres"
  engine_major   = split(".", var.engine_version)[0]
  final_snapshot = var.skip_final_snapshot ? null : "${local.identifier}-final"
}

# Network isolation: private data subnets + SG that only trusts ECS

resource "aws_db_subnet_group" "this" {
  name        = "${var.name}-db"
  description = "Private data subnets for ${local.identifier}"
  subnet_ids  = var.subnet_ids
}

resource "aws_security_group" "db" {
  name        = "${var.name}-rds-sg"
  description = "RDS PostgreSQL: reachable only from the ECS service security group"
  vpc_id      = var.vpc_id

  tags = { Name = "${var.name}-rds-sg" }

  lifecycle {
    create_before_destroy = true
  }
}

# count (not for_each) because the SG IDs are unknown until apply.
resource "aws_vpc_security_group_ingress_rule" "from_allowed_sgs" {
  count = length(var.allowed_security_group_ids)

  security_group_id            = aws_security_group.db.id
  description                  = "PostgreSQL from application tasks"
  ip_protocol                  = "tcp"
  from_port                    = var.port
  to_port                      = var.port
  referenced_security_group_id = var.allowed_security_group_ids[count.index]
}

# No egress rules: the database never needs to open outbound connections.

# Engine configuration

resource "aws_db_parameter_group" "this" {
  name        = "${local.identifier}-pg${local.engine_major}"
  family      = "postgres${local.engine_major}"
  description = "Parameters for ${local.identifier}"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  parameter {
    name  = "log_min_duration_statement"
    value = tostring(var.log_min_duration_ms)
  }

  parameter {
    name         = "shared_preload_libraries"
    value        = "pg_stat_statements"
    apply_method = "pending-reboot"
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Instance

resource "aws_db_instance" "this" {
  identifier     = local.identifier
  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class
  port           = var.port

  db_name                     = var.db_name
  username                    = var.master_username
  manage_master_user_password = true # password generated + rotated in Secrets Manager

  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = var.multi_az
  parameter_group_name   = aws_db_parameter_group.this.name
  ca_cert_identifier     = "rds-ca-rsa2048-g1"

  iam_database_authentication_enabled = true

  backup_retention_period  = var.backup_retention_days
  backup_window            = var.backup_window
  maintenance_window       = var.maintenance_window
  copy_tags_to_snapshot    = true
  delete_automated_backups = !var.deletion_protection

  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = local.final_snapshot

  performance_insights_enabled          = var.performance_insights_enabled
  performance_insights_retention_period = var.performance_insights_enabled ? 7 : null
  enabled_cloudwatch_logs_exports       = ["postgresql", "upgrade"]

  auto_minor_version_upgrade = true
  apply_immediately          = var.apply_immediately
}

output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "VPC CIDR block."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "Public subnet IDs (ALB, NAT gateways)."
  value       = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  description = "Private subnet IDs for ECS tasks (egress via NAT)."
  value       = aws_subnet.private_app[*].id
}

output "private_data_subnet_ids" {
  description = "Isolated private subnet IDs for RDS (no internet route)."
  value       = aws_subnet.private_data[*].id
}

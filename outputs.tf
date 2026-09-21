output "terraform_workspace" {
  description = "The current Terraform workspace"
  value       = terraform.workspace
}

output "environment" {
  description = "The configured environment from tfvars"
  value       = var.environment
}

output "aws_region" {
  description = "The AWS region where resources are deployed"
  value       = data.aws_region.current.name
}

output "aws_account_id" {
  description = "The AWS Account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "vpc_id" {
  description = "The ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "The IDs of the public subnets"
  value       = aws_subnet.public[*].id
}

output "availability_zones_used" {
  description = "The availability zones utilized for subnets"
  value       = data.aws_availability_zones.available.names
}

output "security_group_id" {
  description = "The ID of the web security group"
  value       = aws_security_group.web.id
}

output "ec2_instance_ids" {
  description = "The IDs of the deployed EC2 instances"
  value       = aws_instance.web[*].id
}

output "ec2_public_ips" {
  description = "The public IP addresses of the EC2 instances"
  value       = aws_instance.web[*].public_ip
}

output "web_urls" {
  description = "The URLs to access the web servers"
  value       = [for ip in aws_instance.web[*].public_ip : "http://${ip}"]
}

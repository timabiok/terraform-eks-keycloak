# Mirrors https://github.com/timabiok/terraform-eks-cluster variables (no provider blocks here).

variable "create_vpc" {
  type        = bool
  description = "When true, create a new VPC. When false, use existing vpc_id and subnets."
  default     = true
}

variable "vpc_id" {
  type        = string
  description = "Existing VPC ID when create_vpc = false."
  default     = ""
}

variable "private_subnet_ids" {
  type        = list(string)
  description = "Existing private subnet IDs when create_vpc = false."
  default     = []
}

variable "public_subnet_ids" {
  type        = list(string)
  default     = []
}

variable "vpc_cidr_block" {
  type        = string
  default     = "10.0.0.0/16"
}

variable "region" {
  type        = string
  description = "AWS region."
}

variable "env" {
  type        = string
  description = "Environment: dev, staging, prod."
  default     = "dev"
}

variable "app" {
  type        = string
  default     = "eks"
}

variable "owner" {
  type        = string
  default     = ""
}

variable "vpc_cidr" {
  type        = string
  default     = "10.0.0.0/16"
}

variable "single_nat_gateway" {
  type        = bool
  default     = false
}

variable "allowed_https_cidr_blocks" {
  type        = list(string)
  default     = []
}

variable "allowed_ssh_cidr_blocks" {
  type        = list(string)
  default     = []
}

variable "db_ingress_ports" {
  type        = list(number)
  default     = [3306, 5432]
}

variable "cluster_name" {
  type        = string
  description = "EKS cluster name."
}

variable "cluster_version" {
  type        = string
  default     = "1.31"
}

variable "cluster_endpoint_public_access" {
  type        = bool
  default     = true
}

variable "cluster_endpoint_private_access" {
  type        = bool
  default     = true
}

variable "cluster_enabled_log_types" {
  type        = list(string)
  default     = ["api", "audit", "authenticator"]
}

variable "node_groups" {
  type = map(object({
    instance_types = list(string)
    min_size       = number
    max_size       = number
    desired_size   = number
    disk_size      = optional(number, 50)
  }))
  default = {
    general = {
      instance_types = ["m5.large"]
      min_size       = 1
      max_size       = 5
      desired_size   = 2
      disk_size      = 50
    }
  }
}

variable "enable_irsa" {
  type    = bool
  default = true
}

variable "enable_cluster_encryption" {
  type    = bool
  default = true
}

variable "tags" {
  type    = map(string)
  default = {}
}

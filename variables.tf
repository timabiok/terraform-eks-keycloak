# ------------------------------------------------------------------------------
# EKS Cluster: use existing or create via terraform-eks-cluster module
# ------------------------------------------------------------------------------
variable "create_eks_cluster" {
  description = "When true, create EKS cluster using the terraform-eks-cluster module (https://github.com/timabiok/terraform-eks-cluster). When false, use existing cluster via eks_cluster_name."
  type        = bool
  default     = false
}

variable "eks_cluster_name" {
  description = "EKS cluster name: when create_eks_cluster = false, name of existing cluster; when true, name for the new cluster (passed to EKS module)."
  type        = string
}

variable "aws_region" {
  description = "AWS region for the EKS cluster and resources."
  type        = string
}

# ------------------------------------------------------------------------------
# EKS cluster module config (only when create_eks_cluster = true)
# See https://github.com/timabiok/terraform-eks-cluster for full variable reference.
# ------------------------------------------------------------------------------
variable "eks_cluster_create_vpc" {
  description = "Create new VPC (true) or use existing (false). Used when create_eks_cluster = true."
  type        = bool
  default     = true
}

variable "eks_cluster_vpc_id" {
  description = "Existing VPC ID when eks_cluster_create_vpc = false."
  type        = string
  default     = ""
}

variable "eks_cluster_private_subnet_ids" {
  description = "Existing private subnet IDs when eks_cluster_create_vpc = false."
  type        = list(string)
  default     = []
}

variable "eks_cluster_public_subnet_ids" {
  description = "Existing public subnet IDs (optional when using existing VPC)."
  type        = list(string)
  default     = []
}

variable "eks_cluster_vpc_cidr" {
  description = "CIDR for new VPC when eks_cluster_create_vpc = true."
  type        = string
  default     = "10.0.0.0/16"
}

variable "eks_cluster_env" {
  description = "Environment (dev, staging, prod) for EKS module."
  type        = string
  default     = "prod"
}

variable "eks_cluster_app" {
  description = "Application name for EKS module naming."
  type        = string
  default     = "eks"
}

variable "eks_cluster_owner" {
  description = "Owner/team (required when eks_cluster_env = prod)."
  type        = string
  default     = ""
}

variable "eks_cluster_version" {
  description = "Kubernetes version for EKS (e.g. 1.31)."
  type        = string
  default     = "1.31"
}

variable "eks_cluster_single_nat_gateway" {
  description = "Use single NAT gateway when creating VPC (cost-saving)."
  type        = bool
  default     = false
}

variable "eks_cluster_node_groups" {
  description = "Map of node group configs for EKS (instance_types, min/max/desired_size, disk_size)."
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
      min_size      = 1
      max_size      = 5
      desired_size  = 2
      disk_size     = 50
    }
  }
}

variable "eks_cluster_enable_irsa" {
  description = "Enable IRSA for EKS when creating cluster."
  type        = bool
  default     = true
}

variable "eks_cluster_enable_encryption" {
  description = "Enable KMS encryption for Kubernetes secrets when creating cluster."
  type        = bool
  default     = true
}

# ------------------------------------------------------------------------------
# Deployment
# ------------------------------------------------------------------------------
variable "environment" {
  description = "Environment name (e.g. dev, staging, prod)."
  type        = string
  default     = "prod"
}

variable "namespace" {
  description = "Kubernetes namespace for Keycloak and ingress resources."
  type        = string
  default     = "keycloak"
}

variable "tags" {
  description = "Additional tags for all resources."
  type        = map(string)
  default     = {}
}

# ------------------------------------------------------------------------------
# Keycloak
# ------------------------------------------------------------------------------
variable "keycloak_admin_username" {
  description = "Keycloak admin username. Override via TF_VAR or secret; do not commit."
  type        = string
  default     = "admin"
  sensitive   = true
}

variable "keycloak_admin_password" {
  description = "Keycloak admin password. Override via TF_VAR or use existing secret name."
  type        = string
  default     = ""
  sensitive   = true
}

variable "keycloak_replicas" {
  description = "Number of Keycloak replicas for HA."
  type        = number
  default     = 2
}

variable "keycloak_hostname" {
  description = "Hostname for Keycloak (used in ingress and Keycloak config)."
  type        = string
}

# Database: use existing RDS or in-cluster PostgreSQL
variable "keycloak_db_host" {
  description = "PostgreSQL host for Keycloak (RDS or in-cluster service). Leave empty to deploy in-cluster Postgres."
  type        = string
  default     = ""
}

variable "keycloak_db_port" {
  description = "PostgreSQL port."
  type        = number
  default     = 5432
}

variable "keycloak_db_name" {
  description = "PostgreSQL database name."
  type        = string
  default     = "keycloak"
}

variable "keycloak_db_username" {
  description = "PostgreSQL username. Required if keycloak_db_host is set."
  type        = string
  default     = ""
  sensitive   = true
}

variable "keycloak_db_password" {
  description = "PostgreSQL password. Required if keycloak_db_host is set."
  type        = string
  default     = ""
  sensitive   = true
}

# ------------------------------------------------------------------------------
# mTLS / DoD CA
# ------------------------------------------------------------------------------
variable "dod_ca_cert_bundle_path" {
  description = "Path to PEM file containing DoD Root and Intermediate CA certificates (for client cert verification). Override with dod_ca_cert_bundle_content if not using a file."
  type        = string
  default     = ""
}

variable "dod_ca_cert_bundle_content" {
  description = "DoD CA certificate bundle content (PEM). Use this or dod_ca_cert_bundle_path. Include DoD Root + Intermediate CAs that sign client certs."
  type        = string
  default     = ""
  sensitive   = true
}

variable "mtls_verify_client" {
  description = "Nginx mTLS verify client: on, optional, or optional_no_ca."
  type        = string
  default     = "on"
}

variable "mtls_verify_depth" {
  description = "Nginx client certificate chain verification depth."
  type        = number
  default     = 2
}

variable "mtls_pass_certificate_to_upstream" {
  description = "Pass client certificate to Keycloak upstream (e.g. for X-SSL-Client-* headers)."
  type        = bool
  default     = true
}

# ------------------------------------------------------------------------------
# TLS (ingress / reverse proxy)
# ------------------------------------------------------------------------------
variable "ingress_tls_secret_name" {
  description = "Name of existing Kubernetes secret containing tls.crt and tls.key for the ingress. Create separately if using ACM/cert-manager."
  type        = string
  default     = ""
}

variable "ingress_tls_crt_path" {
  description = "Path to server TLS certificate (PEM) for ingress. Used to create secret if ingress_tls_secret_name is not set."
  type        = string
  default     = ""
}

variable "ingress_tls_key_path" {
  description = "Path to server TLS key (PEM) for ingress. Used with ingress_tls_crt_path."
  type        = string
  default     = ""
}

# ------------------------------------------------------------------------------
# Ingress / Reverse proxy
# ------------------------------------------------------------------------------
variable "ingress_class" {
  description = "Ingress class for the nginx controller (e.g. nginx or existing class)."
  type        = string
  default     = "nginx"
}

variable "ingress_annotations" {
  description = "Additional annotations for the Keycloak Ingress."
  type        = map(string)
  default     = {}
}

variable "create_nginx_ingress_controller" {
  description = "Create nginx ingress controller in the namespace. Set false if cluster already has one."
  type        = bool
  default     = true
}

variable "nginx_ingress_replica_count" {
  description = "Replicas for nginx ingress controller."
  type        = number
  default     = 2
}

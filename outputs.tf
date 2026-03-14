output "keycloak_namespace" {
  description = "Namespace where Keycloak and mTLS ingress are deployed."
  value       = module.keycloak.namespace
}

output "keycloak_hostname" {
  description = "Hostname configured for Keycloak (set DNS or /etc/hosts to point to ingress)."
  value       = var.keycloak_hostname
}

output "ingress_name" {
  description = "Name of the Keycloak Ingress resource (mTLS enabled)."
  value       = module.ingress_mtls.ingress_name
}

output "eks_cluster_name" {
  description = "EKS cluster name (from module when create_eks_cluster = true, else existing)."
  value       = data.aws_eks_cluster.main.name
}

output "eks_cluster_endpoint" {
  description = "EKS cluster API endpoint."
  value       = data.aws_eks_cluster.main.endpoint
  sensitive   = true
}

# ------------------------------------------------------------------------------
# Outputs when EKS cluster was created by this repo (create_eks_cluster = true)
# ------------------------------------------------------------------------------
output "eks_cluster_created" {
  description = "True when EKS cluster was created by the terraform-eks-cluster module."
  value       = var.create_eks_cluster
}

output "eks_configure_kubectl" {
  description = "Command to configure kubectl (when cluster was created by module)."
  value       = var.create_eks_cluster ? "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks_cluster[0].cluster_name}" : null
}

output "eks_vpc_id" {
  description = "VPC ID (when EKS cluster was created by module)."
  value       = var.create_eks_cluster ? module.eks_cluster[0].vpc_id : null
}

output "eks_private_subnet_ids" {
  description = "Private subnet IDs used by EKS (when cluster was created by module)."
  value       = var.create_eks_cluster ? module.eks_cluster[0].private_subnet_ids : null
}

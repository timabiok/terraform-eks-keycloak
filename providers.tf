# ------------------------------------------------------------------------------
# AWS Provider
# ------------------------------------------------------------------------------
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge(var.tags, {
      Project     = "terraform-eks-keycloak"
      Environment = var.environment
    })
  }
}

# ------------------------------------------------------------------------------
# EKS cluster data (same cluster whether created by module or pre-existing)
# ------------------------------------------------------------------------------
data "aws_eks_cluster" "main" {
  name = local.eks_cluster_name
}

# ------------------------------------------------------------------------------
# Kubernetes Provider (EKS: exec auth recommended for both new and existing cluster)
# ------------------------------------------------------------------------------
provider "kubernetes" {
  host                   = data.aws_eks_cluster.main.endpoint
  cluster_ca_certificate = base64decode(data.aws_eks_cluster.main.certificate_authority[0].data)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.main.name]
  }
}

# ------------------------------------------------------------------------------
# Helm Provider
# ------------------------------------------------------------------------------
provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.main.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.main.certificate_authority[0].data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", data.aws_eks_cluster.main.name]
    }
  }
}

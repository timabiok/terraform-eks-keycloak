# ------------------------------------------------------------------------------
# EKS Cluster: create via local module (same implementation as
# https://github.com/timabiok/terraform-eks-cluster) or use existing cluster
# ------------------------------------------------------------------------------
module "eks_cluster" {
  count  = var.create_eks_cluster ? 1 : 0
  source = "./modules/eks-cluster"

  cluster_name = var.eks_cluster_name
  region       = var.aws_region
  env          = var.eks_cluster_env
  app          = var.eks_cluster_app
  owner        = var.eks_cluster_owner

  create_vpc         = var.eks_cluster_create_vpc
  vpc_id             = var.eks_cluster_vpc_id
  private_subnet_ids = var.eks_cluster_private_subnet_ids
  public_subnet_ids  = var.eks_cluster_public_subnet_ids
  vpc_cidr           = var.eks_cluster_vpc_cidr
  vpc_cidr_block     = var.eks_cluster_vpc_cidr

  cluster_version                 = var.eks_cluster_version
  cluster_endpoint_public_access   = true
  cluster_endpoint_private_access  = true
  cluster_enabled_log_types        = ["api", "audit", "authenticator"]
  single_nat_gateway               = var.eks_cluster_single_nat_gateway
  node_groups                      = var.eks_cluster_node_groups
  enable_irsa                      = var.eks_cluster_enable_irsa
  enable_cluster_encryption         = var.eks_cluster_enable_encryption

  tags = var.tags
}

locals {
  # Cluster name: from module when creating, else existing cluster name
  eks_cluster_name = var.create_eks_cluster ? module.eks_cluster[0].cluster_name : var.eks_cluster_name
}

# ------------------------------------------------------------------------------
# DoD CA certificate bundle (for mTLS client verification)
# ------------------------------------------------------------------------------
locals {
  dod_ca_bundle_content = var.dod_ca_cert_bundle_content != "" ? var.dod_ca_cert_bundle_content : (var.dod_ca_cert_bundle_path != "" ? file(var.dod_ca_cert_bundle_path) : "")
}

# ------------------------------------------------------------------------------
# Keycloak module (creates namespace, Keycloak Helm release)
# ------------------------------------------------------------------------------
module "keycloak" {
  source = "./modules/keycloak"

  namespace          = var.namespace
  keycloak_hostname  = var.keycloak_hostname
  admin_username     = var.keycloak_admin_username
  admin_password     = var.keycloak_admin_password
  replicas           = var.keycloak_replicas
  db_host            = var.keycloak_db_host
  db_port            = var.keycloak_db_port
  db_name            = var.keycloak_db_name
  db_username        = var.keycloak_db_username
  db_password        = var.keycloak_db_password
  tags               = var.tags
}

# ------------------------------------------------------------------------------
# TLS secret for ingress (create from files if paths provided)
# ------------------------------------------------------------------------------
resource "kubernetes_secret_v1" "ingress_tls" {
  count = var.ingress_tls_secret_name == "" && var.ingress_tls_crt_path != "" && var.ingress_tls_key_path != "" ? 1 : 0

  metadata {
    name      = "keycloak-ingress-tls"
    namespace = module.keycloak.namespace
  }
  data = {
    "tls.crt" = file(var.ingress_tls_crt_path)
    "tls.key" = file(var.ingress_tls_key_path)
  }
  type = "kubernetes.io/tls"

  depends_on = [module.keycloak]
}

locals {
  ingress_tls_secret_name = var.ingress_tls_secret_name != "" ? var.ingress_tls_secret_name : (length(kubernetes_secret_v1.ingress_tls) > 0 ? kubernetes_secret_v1.ingress_tls[0].metadata[0].name : "")
}

# ------------------------------------------------------------------------------
# mTLS Ingress (DoD CA client verification + reverse proxy to Keycloak)
# ------------------------------------------------------------------------------
module "ingress_mtls" {
  source = "./modules/ingress-mtls"

  namespace                         = var.namespace
  keycloak_hostname                 = var.keycloak_hostname
  keycloak_service_name             = module.keycloak.keycloak_service_name
  keycloak_service_port            = module.keycloak.keycloak_service_port
  dod_ca_cert_bundle_content        = local.dod_ca_bundle_content
  mtls_verify_client                = var.mtls_verify_client
  mtls_verify_depth                 = var.mtls_verify_depth
  mtls_pass_certificate_to_upstream = var.mtls_pass_certificate_to_upstream
  tls_secret_name                   = local.ingress_tls_secret_name
  ingress_class                     = var.ingress_class
  ingress_annotations                = var.ingress_annotations
  create_nginx_controller           = var.create_nginx_ingress_controller
  nginx_controller_replicas          = var.nginx_ingress_replica_count
  tags                              = var.tags
}


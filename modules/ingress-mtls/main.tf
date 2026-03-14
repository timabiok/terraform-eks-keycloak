# ------------------------------------------------------------------------------
# DoD CA secret (used by nginx for client cert verification)
# ------------------------------------------------------------------------------
resource "kubernetes_secret_v1" "dod_ca" {
  lifecycle {
    precondition {
      condition     = length(var.dod_ca_cert_bundle_content) > 0
      error_message = "DoD CA certificate bundle content is required for mTLS. Set dod_ca_cert_bundle_path or dod_ca_cert_bundle_content."
    }
  }
  metadata {
    name      = "keycloak-mtls-dod-ca"
    namespace = var.namespace
  }
  data = {
    "ca.crt" = var.dod_ca_cert_bundle_content
  }
  type = "Opaque"
}

# ------------------------------------------------------------------------------
# mTLS + TLS combined secret for nginx ingress
# Ingress-nginx expects auth-tls-secret to contain: ca.crt (and optionally tls.crt, tls.key for server TLS)
# Ref: https://kubernetes.github.io/ingress-nginx/examples/auth/client-certs/
# ------------------------------------------------------------------------------
locals {
  # If we have a separate TLS secret name, nginx uses that for server TLS and dod_ca for client verification.
  # So we only put ca.crt in the mtls secret; server TLS is from tls_secret_name.
  mtls_secret_name = kubernetes_secret_v1.dod_ca.metadata[0].name
}

# ------------------------------------------------------------------------------
# Nginx Ingress Controller (optional; use existing cluster controller if false)
# ------------------------------------------------------------------------------
resource "helm_release" "nginx_ingress" {
  count = var.create_nginx_controller ? 1 : 0

  name       = "ingress-nginx"
  repository = "https://kubernetes.github.io/ingress-nginx"
  chart      = "ingress-nginx"
  version    = "4.8.2"
  namespace  = var.namespace

  values = [
    yamlencode({
      controller = {
        replicaCount = var.nginx_controller_replicas
        ingressClassResource = {
          name = var.ingress_class
          enabled = true
        }
        service = {
          type = "LoadBalancer"
          annotations = {}
        }
        resources = {
          limits = { memory = "512Mi", cpu = "500m" }
          requests = { memory = "256Mi", cpu = "100m" }
        }
      }
    })
  ]
}

# ------------------------------------------------------------------------------
# Ingress for Keycloak with mTLS (DoD CA client verification) and TLS
# ------------------------------------------------------------------------------
resource "kubernetes_ingress_v1" "keycloak" {
  metadata {
    name      = "keycloak-mtls"
    namespace = var.namespace
    annotations = merge(
      var.ingress_annotations,
      {
        "nginx.ingress.kubernetes.io/auth-tls-secret"                = "${var.namespace}/${local.mtls_secret_name}"
        "nginx.ingress.kubernetes.io/auth-tls-verify-client"          = var.mtls_verify_client
        "nginx.ingress.kubernetes.io/auth-tls-verify-depth"           = tostring(var.mtls_verify_depth)
        "nginx.ingress.kubernetes.io/auth-tls-pass-certificate-to-upstream" = tostring(var.mtls_pass_certificate_to_upstream)
        "nginx.ingress.kubernetes.io/proxy-body-size"                 = "64m"
        "nginx.ingress.kubernetes.io/proxy-buffer-size"              = "128k"
        "nginx.ingress.kubernetes.io/proxy-read-timeout"             = "600"
        "nginx.ingress.kubernetes.io/proxy-send-timeout"             = "600"
      },
      var.tls_secret_name != "" ? {
        "nginx.ingress.kubernetes.io/ssl-redirect" = "true"
      } : {}
    )
  }

  spec {
    ingress_class_name = var.ingress_class

    dynamic "tls" {
      for_each = var.tls_secret_name != "" ? [1] : []
      content {
        hosts       = [var.keycloak_hostname]
        secret_name = var.tls_secret_name
      }
    }

    rule {
      host = var.keycloak_hostname
      http {
        path {
          path      = "/"
          path_type = "Prefix"
          backend {
            service {
              name = var.keycloak_service_name
              port {
                number = var.keycloak_service_port
              }
            }
          }
        }
      }
    }
  }

  depends_on = [kubernetes_secret_v1.dod_ca]
}

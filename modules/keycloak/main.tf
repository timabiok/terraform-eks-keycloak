# ------------------------------------------------------------------------------
# Keycloak Helm release (Bitnami)
# ------------------------------------------------------------------------------
resource "helm_release" "keycloak" {
  name       = "keycloak"
  repository = "https://charts.bitnami.com/bitnami"
  chart      = "keycloak"
  version    = var.keycloak_chart_version
  namespace  = var.namespace

  values = [
    yamlencode({
      auth = {
        adminUser     = var.admin_username
        adminPassword = var.admin_password
      }
      replicaCount   = var.replicas
      hostname       = var.keycloak_hostname
      hostnameStrict = true
      # Proxy headers for reverse proxy (X-Forwarded-*); TLS terminated at ingress
      proxyHeaders = "edge"
      httpEnabled  = true
      # Disable chart ingress; we use our own mTLS ingress
      ingress = { enabled = false }
      # Use external DB or in-cluster Postgres
      postgresql = {
        enabled = var.db_host == ""
        auth = {
          username = "keycloak"
          password = var.db_host == "" ? (var.db_password != "" ? var.db_password : null) : null
          database = var.db_name
        }
        primary = {
          persistence = {
            enabled = true
            size    = "8Gi"
          }
        }
      }
      # When using external DB; password from existingSecret (not in values)
      externalDatabase = var.db_host != "" ? {
        host                       = var.db_host
        port                       = var.db_port
        database                   = var.db_name
        user                       = var.db_username
        existingSecret             = kubernetes_secret_v1.db[0].metadata[0].name
        existingSecretPasswordKey   = "password"
      } : {}
      # Resource limits for production
      resources = {
        limits = {
          memory = "1Gi"
          cpu    = "1000m"
        }
        requests = {
          memory = "512Mi"
          cpu    = "250m"
        }
      }
      livenessProbe = {
        enabled               = true
        initialDelaySeconds   = 120
        periodSeconds         = 10
      }
      readinessProbe = {
        enabled               = true
        initialDelaySeconds   = 30
        periodSeconds         = 10
      }
      cache = { enabled = true }
    })
  ]

  depends_on = [
    kubernetes_namespace_v1.this,
    kubernetes_secret_v1.db
  ]
}

# ------------------------------------------------------------------------------
# Namespace
# ------------------------------------------------------------------------------
resource "kubernetes_namespace_v1" "this" {
  metadata {
    name = var.namespace
    labels = merge(var.tags, {
      "app.kubernetes.io/name" = "keycloak"
    })
  }
}

# ------------------------------------------------------------------------------
# DB secret (used when external DB; for in-cluster Postgres Bitnami creates it)
# ------------------------------------------------------------------------------
resource "kubernetes_secret_v1" "db" {
  count = var.db_host != "" ? 1 : 0

  metadata {
    name      = "keycloak-db"
    namespace = var.namespace
  }
  data = {
    username = var.db_username
    password = var.db_password
  }
  type = "Opaque"

  depends_on = [kubernetes_namespace_v1.this]
}

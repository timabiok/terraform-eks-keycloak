output "namespace" {
  value = kubernetes_namespace_v1.this.metadata[0].name
}

output "keycloak_service_name" {
  value = "keycloak"
}

output "keycloak_service_port" {
  value = 8080
}

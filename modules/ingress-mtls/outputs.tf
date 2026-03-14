output "ingress_name" {
  value = kubernetes_ingress_v1.keycloak.metadata[0].name
}

output "dod_ca_secret_name" {
  value = kubernetes_secret_v1.dod_ca.metadata[0].name
}

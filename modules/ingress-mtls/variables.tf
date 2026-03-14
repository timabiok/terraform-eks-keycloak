variable "namespace" {
  description = "Kubernetes namespace."
  type        = string
}

variable "keycloak_hostname" {
  description = "Hostname for the Keycloak ingress."
  type        = string
}

variable "keycloak_service_name" {
  description = "Keycloak Kubernetes service name."
  type        = string
  default     = "keycloak"
}

variable "keycloak_service_port" {
  description = "Keycloak service port (HTTP)."
  type        = number
  default     = 8080
}

# DoD CA for client certificate verification
variable "dod_ca_cert_bundle_content" {
  description = "PEM content of DoD Root + Intermediate CA bundle (for mTLS client verification)."
  type        = string
  sensitive   = true
}

variable "mtls_verify_client" {
  description = "Nginx ssl_verify_client: on, optional, or optional_no_ca."
  type        = string
  default     = "on"
}

variable "mtls_verify_depth" {
  description = "Client certificate chain verification depth."
  type        = number
  default     = 2
}

variable "mtls_pass_certificate_to_upstream" {
  description = "Pass client cert to backend (X-SSL-Client-* headers)."
  type        = bool
  default     = true
}

# TLS (server cert for ingress)
variable "tls_secret_name" {
  description = "Name of K8s secret containing tls.crt and tls.key for ingress. If empty, no TLS (not recommended for prod)."
  type        = string
  default     = ""
}

variable "ingress_class" {
  type        = string
  default     = "nginx"
}

variable "ingress_annotations" {
  type        = map(string)
  default     = {}
}

variable "create_nginx_controller" {
  description = "Install nginx ingress controller in namespace."
  type        = bool
  default     = true
}

variable "nginx_controller_replicas" {
  type        = number
  default     = 2
}

variable "tags" {
  type        = map(string)
  default     = {}
}

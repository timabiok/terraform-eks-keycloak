variable "namespace" {
  description = "Kubernetes namespace."
  type        = string
}

variable "keycloak_hostname" {
  description = "Hostname for Keycloak."
  type        = string
}

variable "admin_username" {
  description = "Keycloak admin username."
  type        = string
  sensitive   = true
}

variable "admin_password" {
  description = "Keycloak admin password."
  type        = string
  sensitive   = true
}

variable "replicas" {
  description = "Number of Keycloak replicas."
  type        = number
  default     = 2
}

# Database
variable "db_host" {
  description = "PostgreSQL host (empty = in-cluster)."
  type        = string
  default     = ""
}

variable "db_port" {
  type        = number
  default     = 5432
}

variable "db_name" {
  type        = string
  default     = "keycloak"
}

variable "db_username" {
  type        = string
  default     = ""
  sensitive   = true
}

variable "db_password" {
  type        = string
  default     = ""
  sensitive   = true
}

variable "keycloak_chart_version" {
  description = "Bitnami Keycloak Helm chart version."
  type        = string
  default     = "20.2.0"
}

variable "tags" {
  type        = map(string)
  default     = {}
}

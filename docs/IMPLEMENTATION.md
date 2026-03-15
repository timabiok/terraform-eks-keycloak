# Implementation Guide

This document describes the complete implementation of **terraform-eks-keycloak**: EKS (existing or created), Keycloak, and mTLS reverse proxy with DoD CA client certificate verification.

---

## 1. Overview

| Goal | How it's done |
|------|----------------|
| **EKS** | Use an existing cluster by name, or create one via `modules/eks-cluster` (same design as [terraform-eks-cluster](https://github.com/timabiok/terraform-eks-cluster)). |
| **Keycloak** | Bitnami Keycloak Helm chart in a dedicated namespace; in-cluster or external PostgreSQL. |
| **mTLS** | NGINX Ingress Controller terminates TLS, verifies client certs against a DoD CA bundle, then proxies HTTP to Keycloak (optional: pass client cert info in headers). |
| **Exposure** | NGINX is exposed via a Kubernetes `LoadBalancer` Service (AWS creates an ELB/NLB); DNS for Keycloak hostname points to that LB. |

---

## 2. High-Level Architecture

```mermaid
flowchart TB
  subgraph External["External"]
    Client["Client (browser/app)\nwith DoD CAC cert"]
    DNS["DNS\nkeycloak_hostname"]
  end

  subgraph AWS["AWS"]
    LB["AWS Load Balancer\n(Classic/NLB)\nLayer 4 TCP"]
  end

  subgraph EKS["EKS Cluster"]
    subgraph NS["Namespace (e.g. keycloak)"]
      NGINX["NGINX Ingress Controller\n• TLS termination\n• Client cert verification (DoD CA)\n• Proxy to Keycloak"]
      Ingress["Ingress: keycloak-mtls\n(ingressClass: nginx)"]
      KC["Keycloak\n(Helm, Bitnami)\nHTTP :8080"]
      PG["PostgreSQL\n(in-cluster or external)"]
    end
  end

  Client -->|"HTTPS + client cert"| DNS
  DNS --> LB
  LB -->|"TCP/TLS passthrough"| NGINX
  Ingress -.->|"config"| NGINX
  NGINX -->|"HTTP (optional: X-SSL-Client-*)"| KC
  KC --> PG
```

---

## 3. Request Flow (mTLS Termination)

```mermaid
sequenceDiagram
  participant C as Client (DoD cert)
  participant LB as AWS LB
  participant N as NGINX Ingress
  participant K as Keycloak

  C->>LB: TCP connection (TLS)
  LB->>N: Forward TCP (opaque)
  N->>C: ServerHello, request client cert
  C->>N: Client cert (DoD-issued)
  N->>N: Verify cert chain vs DoD CA (ca.crt secret)
  alt cert valid
    N->>K: HTTP (Host, X-Forwarded-*, optional X-SSL-Client-*)
    K->>N: HTTP response
    N->>C: TLS response
  else cert invalid/missing
    N->>C: 400 Bad Request
  end
```

**Important:** TLS (and mTLS) are **terminated at NGINX**. The AWS LB does not inspect or verify client certificates; it forwards the TCP stream. Keycloak receives HTTP only.

---

## 4. Terraform Module Layout

```mermaid
flowchart LR
  subgraph Root["Root (main.tf)"]
    EKS_MOD["module.eks_cluster\n(count = create_eks_cluster)"]
    KC_MOD["module.keycloak"]
    TLS_SEC["kubernetes_secret_v1.ingress_tls\n(optional)"]
    ING_MOD["module.ingress_mtls"]
  end

  subgraph EKS_INTERNAL["modules/eks-cluster"]
    VPC["VPC (optional)"]
    EKS["terraform-aws-modules/eks/aws"]
  end

  subgraph KC_INTERNAL["modules/keycloak"]
    NS["Namespace"]
    DB_SEC["Secret (DB, if external)"]
    HELM_KC["Helm: Bitnami Keycloak"]
  end

  subgraph ING_INTERNAL["modules/ingress-mtls"]
    DOD_CA["Secret: DoD CA\n(keycloak-mtls-dod-ca)"]
    HELM_NG["Helm: ingress-nginx\n(optional)"]
    ING["Ingress: keycloak-mtls"]
  end

  EKS_MOD --> EKS_INTERNAL
  KC_MOD --> KC_INTERNAL
  ING_MOD --> ING_INTERNAL
  ING_MOD --> KC_MOD
  TLS_SEC --> ING_MOD
```

**Dependency order:** `eks_cluster` (if created) → `keycloak` (namespace, Keycloak, optional TLS secret) → `ingress_mtls` (DoD CA secret, optional nginx Helm, Ingress).

---

## 5. EKS: Two Modes

```mermaid
flowchart TB
  subgraph Decision["create_eks_cluster"]
    A["false (default)"]
    B["true"]
  end

  A --> DATA["data.aws_eks_cluster\nname = var.eks_cluster_name"]
  B --> MOD["module.eks_cluster\n(VPC + EKS)"]
  MOD --> DATA2["data.aws_eks_cluster\nname = module.eks_cluster[0].cluster_name"]

  DATA --> PROVIDERS["Kubernetes + Helm providers\n(exec: aws eks get-token)"]
  DATA2 --> PROVIDERS
```

| Mode | When | Cluster identity |
|------|------|-------------------|
| **Existing** | `create_eks_cluster = false` | `var.eks_cluster_name` must match an existing EKS cluster. |
| **Create** | `create_eks_cluster = true` | `module.eks_cluster` creates VPC (optional) and EKS via `terraform-aws-modules/eks/aws`; cluster name = `var.eks_cluster_name`. |

In both cases the Kubernetes/Helm providers use `data.aws_eks_cluster.main` (and `exec` for auth). Keycloak and ingress are deployed into that cluster.

---

## 6. Keycloak Installation and Setup

| Aspect | Implementation |
|--------|----------------|
| **Install** | Single `helm_release` (Bitnami Keycloak chart) in `modules/keycloak/main.tf`. |
| **Chart** | `https://charts.bitnami.com/bitnami` → `keycloak` (version from `keycloak_chart_version`). |
| **Namespace** | Created by the Keycloak module; all Keycloak and ingress resources use it. |
| **Admin** | `auth.adminUser` / `auth.adminPassword` from variables (set via tfvars or `TF_VAR_*`). |
| **Hostname** | `hostname` + `hostnameStrict = true`; must match `keycloak_hostname` used in Ingress and DNS. |
| **Proxy** | `proxyHeaders = "edge"`, `httpEnabled = true` (TLS at ingress; Keycloak listens HTTP). |
| **Ingress** | Chart ingress disabled (`ingress.enabled = false`); our Ingress in `ingress_mtls` is used. |
| **Database** | **In-cluster:** Bitnami PostgreSQL subchart, 8Gi PVC. **External:** `externalDatabase` + secret for password. |
| **Replicas / resources** | `replicaCount`, `resources`, `livenessProbe`, `readinessProbe`, `cache` set in values. |

---

## 7. mTLS: Who Does What

```mermaid
flowchart LR
  subgraph Certs["Certificates"]
    DoD_CA["DoD CA bundle\n(PEM)\nca.crt in secret"]
    SERVER_TLS["Server TLS\n(tls.crt / tls.key)\nfor keycloak_hostname"]
  end

  subgraph NGINX["NGINX Ingress"]
    TERM["Terminate TLS\n(server cert)"]
    VERIFY["Verify client cert\n(vs DoD CA)"]
    PROXY["Proxy HTTP\nto Keycloak"]
  end

  DoD_CA --> VERIFY
  SERVER_TLS --> TERM
  TERM --> VERIFY --> PROXY
```

| Component | Role |
|------------|------|
| **Secret `keycloak-mtls-dod-ca`** | Holds DoD Root + Intermediate CA bundle (`ca.crt`). Source: `dod_ca_cert_bundle_path` or `dod_ca_cert_bundle_content`. |
| **Ingress annotation `auth-tls-secret`** | Tells nginx which secret contains the CA for client cert verification. |
| **Ingress annotation `auth-tls-verify-client`** | `on` = require valid client cert; `optional` = accept if present. |
| **Ingress annotation `auth-tls-pass-certificate-to-upstream`** | When `true`, nginx sends client cert info (e.g. `X-SSL-Client-DN`) to Keycloak. |
| **Server TLS** | From `ingress_tls_secret_name` or from files → `kubernetes_secret_v1.ingress_tls`. Ingress `tls` block references this secret. |

mTLS is **terminated** at nginx; there is no TLS passthrough to Keycloak.

---

## 8. Ingress and LB Exposure

```mermaid
flowchart TB
  subgraph Exposure["Exposure path"]
    DNS["DNS: keycloak_hostname\n→ LB hostname"]
    LB["Service: LoadBalancer\n(ingress-nginx controller)"]
    NGINX_PODS["NGINX controller pods"]
    ING["Ingress: keycloak-mtls\nclass: nginx"]
    KC_SVC["Service: keycloak:8080"]
  end

  DNS --> LB
  LB --> NGINX_PODS
  ING -.->|"watched by"| NGINX_PODS
  NGINX_PODS -->|"route / to"| KC_SVC
```

| Item | Detail |
|------|--------|
| **NGINX installation** | Optional. `create_nginx_ingress_controller = true` (default) installs `ingress-nginx` Helm chart in the same namespace. |
| **Service type** | `LoadBalancer` (no AWS annotations → default LB type, often Classic or NLB). |
| **Ingress** | Single `Ingress` resource `keycloak-mtls`, `ingress_class_name = nginx`, host = `keycloak_hostname`, path `/` → Keycloak Service. |
| **Post-apply** | Point DNS for `keycloak_hostname` at the external hostname of the nginx controller’s LoadBalancer Service. |

---

## 9. Secrets and Certificates Summary

| Secret / cert | Purpose | Where defined |
|---------------|---------|----------------|
| **DoD CA bundle** | Client cert verification (trust chain). | Variable `dod_ca_cert_bundle_path` or `dod_ca_cert_bundle_content` → Secret `keycloak-mtls-dod-ca` (`ca.crt`). |
| **Server TLS** | HTTPS for Keycloak hostname. | `ingress_tls_secret_name` (existing secret) or `ingress_tls_crt_path` + `ingress_tls_key_path` → optional `kubernetes_secret_v1.ingress_tls`. |
| **Keycloak admin** | Admin console login. | Variables `keycloak_admin_username` / `keycloak_admin_password` (sensitive). |
| **DB password (external)** | PostgreSQL when using external DB. | Variables → Secret `keycloak-db`; chart uses `existingSecret` + `existingSecretPasswordKey`. |

---

## 10. Main Variables (Quick Reference)

| Variable | Purpose |
|----------|---------|
| `create_eks_cluster` | If true, create EKS via `modules/eks-cluster`; if false, use existing cluster. |
| `eks_cluster_name` | Existing cluster name, or name for the new cluster. |
| `keycloak_hostname` | Hostname for Keycloak (Ingress host, Keycloak config, DNS). |
| `dod_ca_cert_bundle_path` / `dod_ca_cert_bundle_content` | DoD CA bundle for mTLS. |
| `mtls_verify_client` | `on` \| `optional` \| `optional_no_ca`. |
| `mtls_pass_certificate_to_upstream` | Pass client cert info to Keycloak. |
| `keycloak_db_host` | Empty = in-cluster Postgres; set = external DB. |
| `ingress_tls_secret_name` / `ingress_tls_crt_path` / `ingress_tls_key_path` | Server TLS for ingress. |
| `create_nginx_ingress_controller` | Install nginx in namespace (true) or use existing (false). |

---

## 11. File and Resource Map

| File | Contents |
|------|----------|
| `main.tf` | Module calls: `eks_cluster`, `keycloak`, `ingress_mtls`; optional TLS secret; locals (DoD CA, cluster name, TLS secret name). |
| `providers.tf` | AWS provider; `data.aws_eks_cluster.main`; Kubernetes and Helm providers (exec auth). |
| `variables.tf` | All input variables (EKS, Keycloak, mTLS, TLS, ingress). |
| `outputs.tf` | Namespace, hostname, ingress name, EKS outputs, optional EKS-created outputs. |
| `versions.tf` | Terraform and provider version constraints. |
| `modules/eks-cluster/` | VPC (optional) + EKS via terraform-aws-modules; no provider blocks. |
| `modules/keycloak/main.tf` | Namespace, optional DB secret, Helm Keycloak (Bitnami). |
| `modules/ingress-mtls/main.tf` | DoD CA secret, optional nginx Helm release, Ingress with mTLS annotations. |

---

## 12. Component Diagram (Deployables)

```mermaid
flowchart TB
  subgraph K8s["Kubernetes (EKS)"]
    subgraph Keycloak_NS["Namespace: keycloak"]
      Nginx["ingress-nginx (Helm)\nService: LoadBalancer"]
      Ingress["Ingress: keycloak-mtls"]
      Keycloak["keycloak (Helm)\nService: 8080"]
      PostgreSQL["postgresql (subchart)\nor external"]
      Secret_CA["Secret: keycloak-mtls-dod-ca"]
      Secret_TLS["Secret: keycloak-ingress-tls\n(or existing)"]
      Secret_DB["Secret: keycloak-db\n(if external DB)"]
    end
  end

  Ingress --> Nginx
  Ingress --> Secret_CA
  Ingress --> Secret_TLS
  Nginx --> Keycloak
  Keycloak --> PostgreSQL
  Keycloak --> Secret_DB
```

This implementation guide and the schemas above describe the full deployment: EKS options, Keycloak install/setup, mTLS termination at nginx, and how the ingress and LB expose the stack.

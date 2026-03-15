# Terraform EKS Keycloak with mTLS (DoD CA)

Production-oriented Terraform that deploys **Keycloak** on EKS with **mTLS** (DoD PKI CA) and an **nginx-based reverse proxy**. You can either **use an existing EKS cluster** or **create one** using the [terraform-eks-cluster](https://github.com/timabiok/terraform-eks-cluster) module from this repo.

## Architecture

- **EKS cluster** – Either **existing** (reference by name) or **created** using the same implementation as [terraform-eks-cluster](https://github.com/timabiok/terraform-eks-cluster) (in-repo `modules/eks-cluster`: VPC + EKS via terraform-aws-modules/vpc and terraform-aws-modules/eks). Set `create_eks_cluster = true` and `eks_cluster_name` (and optional `eks_cluster_*` overrides) to create the cluster; otherwise set `eks_cluster_name` to your existing cluster name.
- **Keycloak** – Bitnami Keycloak Helm chart in a dedicated namespace, with configurable replicas and optional external PostgreSQL (e.g. RDS).
- **Reverse proxy & mTLS** – Nginx Ingress (optional or use cluster’s existing):
  - **TLS termination** at the ingress (server cert from files or existing K8s secret).
  - **Client certificate verification** against a **DoD CA bundle** (Root + Intermediate PEM).
  - **Pass-through** to Keycloak: only clients with a valid DoD-issued client cert reach Keycloak; optional forwarding of client cert via headers (e.g. `X-SSL-Client-DN`).

```
Client (DoD CAC/client cert) → [Nginx Ingress: TLS + mTLS] → Keycloak (HTTP)
```

A full **implementation guide** with architecture diagrams, request flow, module layout, and variable reference is in [docs/IMPLEMENTATION.md](docs/IMPLEMENTATION.md).

## Prerequisites

- Terraform >= 1.5
- AWS CLI / credentials (with access to EKS and, if creating cluster, VPC/EKS permissions)
- `kubectl` (and `aws eks update-kubeconfig` when using a cluster created by this repo)
- **DoD CA bundle** (PEM) for client cert verification (see [DoD PKI](#dod-pki-ca-bundle))
- **Server TLS certificate** for the Keycloak hostname (or use an existing K8s TLS secret)

## DoD PKI CA bundle

For mTLS, nginx must verify client certificates against the DoD CA chain. You need a PEM file containing:

- DoD Root CA(s)
- DoD Intermediate CA(s) that sign the client certificates (e.g. DoD ID CAs, NPE CAs)

Obtain the official DoD root and intermediate certificates (e.g. from DISA in PKCS#7 or PEM). Concatenate them into one PEM, for example:

```bash
cat DoDRootCA.crt DoDIntermediate.crt > dod-ca-bundle.pem
```

Provide this to Terraform via:

- **File path**: `dod_ca_cert_bundle_path = "./certs/dod-ca-bundle.pem"`
- **Or content** (e.g. CI/sensitive): `TF_VAR_dod_ca_cert_bundle_content="$(cat dod-ca-bundle.pem)"`

## Usage

### Option A: Use an existing EKS cluster (default)

1. Set `create_eks_cluster = false` and `eks_cluster_name = "your-cluster-name"` in tfvars.
2. Copy and edit variables, set secrets, then plan/apply (steps below).

### Option B: Create EKS (same design as terraform-eks-cluster) and deploy Keycloak

1. Set `create_eks_cluster = true` and `eks_cluster_name = "my-keycloak-eks"` (and optionally `eks_cluster_*` overrides; see [terraform-eks-cluster](https://github.com/timabiok/terraform-eks-cluster) for variable reference).
2. Run `terraform init`, `terraform plan`, `terraform apply`. The apply creates the EKS cluster (and VPC if `eks_cluster_create_vpc = true`) using `modules/eks-cluster`, then deploys Keycloak and the mTLS ingress.
3. Configure kubectl: `aws eks update-kubeconfig --region <region> --name <eks_cluster_name>` (or use output `eks_configure_kubectl`).

### Common steps

1. **Copy and edit variables**

   ```bash
   cp terraform.tfvars.example terraform.tfvars
   # Edit: create_eks_cluster, eks_cluster_name, keycloak_hostname, DoD CA path, TLS paths, etc.
   ```

2. **Set secrets (do not commit)**

   ```bash
   export TF_VAR_keycloak_admin_password="your-admin-password"
   export TF_VAR_keycloak_db_password="..."   # if using external DB
   # Optional: TF_VAR_dod_ca_cert_bundle_content="$(cat dod-ca-bundle.pem)"
   ```

3. **Plan and apply**

   ```bash
   terraform init
   terraform plan
   terraform apply
   ```

4. **Access Keycloak**

   - Ensure the Keycloak hostname (e.g. `auth.example.com`) resolves to the ingress (e.g. NLB/ALB or LoadBalancer service).
   - Clients must present a **DoD-issued client certificate** (e.g. CAC) for the request to pass the nginx mTLS check; then they can use Keycloak login (username/password, etc.) as normal.

## Main variables

| Variable | Description |
|----------|-------------|
| `create_eks_cluster` | If true, create EKS using [terraform-eks-cluster](https://github.com/timabiok/terraform-eks-cluster); if false, use existing cluster |
| `eks_cluster_name` | Existing cluster name, or name for the new cluster when `create_eks_cluster = true` |
| `keycloak_hostname` | Hostname for Keycloak (ingress + Keycloak config) |
| `dod_ca_cert_bundle_path` | Path to DoD CA bundle PEM (or use `dod_ca_cert_bundle_content`) |
| `mtls_verify_client` | `on`, `optional`, or `optional_no_ca` |
| `mtls_pass_certificate_to_upstream` | Pass client cert to Keycloak (e.g. X-SSL-Client-* headers) |
| `keycloak_db_host` | Leave empty for in-cluster PostgreSQL; set for RDS |
| `ingress_tls_secret_name` | Existing K8s TLS secret; or use `ingress_tls_crt_path` / `ingress_tls_key_path` |
| `create_nginx_ingress_controller` | Set `false` if the cluster already has an nginx ingress controller |
| `eks_cluster_*` | When `create_eks_cluster = true`, optional overrides for VPC/EKS (see example and [terraform-eks-cluster](https://github.com/timabiok/terraform-eks-cluster)) |

## Outputs

- `keycloak_namespace` – Namespace used for Keycloak and ingress
- `keycloak_hostname` – Hostname to point DNS at
- `ingress_name` – Name of the mTLS Ingress resource
- `eks_cluster_name` / `eks_cluster_endpoint` – EKS cluster info
- `eks_cluster_created` – True when EKS was created by this repo
- `eks_configure_kubectl` – Command to update kubeconfig (when cluster was created)
- `eks_vpc_id` / `eks_private_subnet_ids` – VPC/subnets (when cluster was created)

## Production notes

- **Secrets**: Prefer existing secrets for admin password and DB password (e.g. AWS Secrets Manager + External Secrets Operator) and reference them instead of storing in Terraform state.
- **TLS**: Use cert-manager or ACM (with appropriate controller) to provision the ingress server certificate and set `ingress_tls_secret_name` to that secret.
- **Database**: For HA, use an external PostgreSQL (e.g. RDS) and set `keycloak_db_*`.
- **Backend**: Configure a remote Terraform backend (e.g. S3 + DynamoDB) in `versions.tf`.

## License

Use according to your organization’s policies. DoD PKI usage must comply with DoD and DISA guidance.

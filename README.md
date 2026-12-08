# Laulima AI — Customer BYOC Installation Package

Welcome to the official **Laulima AI** customer-side installation package. This repository contains **only** the minimal Infrastructure-as-Code templates, installer CLI, and least-privilege Salesforce Security Package required to deploy and manage Laulima AI inside **your own cloud account** (GCP, AWS, or Azure).

> **Zero Vendor Custody & Zero Standing Access**
> - Your PostgreSQL database, Cloud Secret Manager credentials, Salesforce data, and LLM traffic stay **100% inside your own cloud perimeter**.
> - No BTI passwords or standing IAM access are required—you run everything in your own Cloud Shell.
> - Laulima AI blocks all Debug Log (`ApexLog` / `TraceFlag` / `DebugLevel`) queries and isolates Production metadata deployments behind human Admin approval + SHA-256 artifact checksum verification.

---

## Quick Start — Google Cloud Platform (GCP)

### 1. Open in Google Cloud Shell *(1-Click)*
While signed into **your target GCP Project** (with Billing enabled and `Owner`, or `Editor` + `Security Admin` + `Service Usage Admin` role), open this repository directly in Cloud Shell:

[![Open in Cloud Shell](https://gstatic.com/cloudssh/images/open-btn.svg)](https://shell.cloud.google.com/cloudshell/editor?cloudshell_git_repo=https://github.com/ed-btidata/laulima-client-installation)

Or clone manually in your Cloud Shell:
```bash
git clone https://github.com/ed-btidata/laulima-client-installation.git
cd laulima-client-installation
```

### 2. Run the Guided Installer
```bash
./scripts/install-gcp.sh
```
The installer will:
1. Auto-install Terraform `1.10.5` into `~/bin` if needed (no `sudo` required).
2. Prompt for 5 values (Project ID, Region, Brand Name, Initial Admin Email, and your BTI License Key).
3. Enable Cloud Run & create your project's Cloud Run Service Agent, then pause and display the 1-line keyless pull grant for your BTI consultant (zero static SA keys).
4. Provision Cloud Run, Cloud SQL PostgreSQL 16, Secret Manager shells, Cloud Scheduler crons, and isolated Cloud Build runners in an isolated local workspace (`~/.laulima-deploys/<project>`).
5. Wait for Cloud Run to boot, **automatically apply all PostgreSQL schema migrations**, and verify `HTTP 200` on `/login`.

### 3. Configure or Fix Google SSO & Magic Link Email (SMTP)
Run anytime to align `AUTH_URL`, wire Google OAuth SSO, and/or configure Magic Link SMTP (Gmail App Password, SendGrid, or custom SMTP stored securely in GCP Secret Manager):
```bash
./scripts/install-gcp.sh --configure-auth \
  --project <YOUR_GCP_PROJECT_ID> \
  --region us-central1
```

### 4. Connect Salesforce with Least-Privilege Permission Sets (API 62.0)
Sign in to your live Laulima AI URL and open **`/admin/setup`** (First-Run Setup Wizard), or deploy the audited Permission Sets directly via Salesforce CLI:
```bash
# Production Read-Only baseline (zero ViewAllData, zero ModifyAllData, zero Debug Logs)
./sf-security-setup/scripts/deploy-security-package.sh \
  --target-org <prod-org-alias> \
  --mode prod

# Non-Production Sandbox DevOps (Dev / QA / UAT Sandboxes only)
./sf-security-setup/scripts/deploy-security-package.sh \
  --target-org <dev-sandbox-alias> \
  --mode sandbox
```
See [`sf-security-setup/README.md`](./sf-security-setup/README.md) for full Permission Set details.

### 5. Upgrade an Existing GCP Deployment
You can trigger updates directly from **`/admin/settings` → Platform Updates**, or run from Cloud Shell:
```bash
cd ~/laulima-client-installation && git pull
./scripts/install-gcp.sh --upgrade-app \
  --project <YOUR_GCP_PROJECT_ID> \
  --region us-central1
```

---

## Multi-Cloud Terraform Modules
This package also includes matching Terraform modules for AWS and Azure:
- **GCP**: `terraform/gcp/` (Cloud Run + Cloud SQL PostgreSQL 16 + Secret Manager + Vertex AI)
- **AWS**: `terraform/aws/` (ECS Fargate + RDS PostgreSQL 16 + Secrets Manager + Amazon Bedrock)
- **Azure**: `terraform/azure/` (Container Apps + PostgreSQL Flexible Server + Key Vault + Azure OpenAI)

Copy `terraform/<cloud>/terraform.tfvars.example` to `terraform.tfvars` (never commit `terraform.tfvars` or `*.tfstate*`), populate your values, and run `terraform init && terraform apply`.

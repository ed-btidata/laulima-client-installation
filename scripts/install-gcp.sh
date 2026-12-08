#!/usr/bin/env bash
# =============================================================================
# Laulima AI — One-Command BYOC Installer for Google Cloud Platform (GCP)
# =============================================================================
# Deploys a complete, single-tenant Laulima AI instance into a customer's own
# GCP project with keyless Artifact Registry pull, Cloud SQL PostgreSQL 16,
# automatic startup DB migrations, Secret Manager 4-secret isolation, Cloud
# Scheduler crons, and isolated Cloud Build Production Release Runner.
#
# Usage:
#   Client install (interactive):
#     ./scripts/install-gcp.sh
#
#   Client install (non-interactive / scripted):
#     ./scripts/install-gcp.sh \
#       --project my-gcp-project \
#       --region us-central1 \
#       --brand "Acme Salesforce AI" \
#       --admin-email admin@acme.com \
#       --license-key "ohana_live_..." \
#       --yes
#
#   BTI consultant — grant keyless Artifact Registry pull to a client project:
#     ./scripts/install-gcp.sh --grant-bti-pull \
#       --client-project-number 1071044787812 \
#       --client-deployer admin@acme.com
#
#   Upgrade an existing client Cloud Run deployment to latest image digest:
#     ./scripts/install-gcp.sh --upgrade-app \
#       --project my-gcp-project \
#       --region us-central1
# =============================================================================

set -euo pipefail

# -----------------------------------------------------------------------------
# Defaults & Constants
# -----------------------------------------------------------------------------
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
TF_SOURCE_DIR="${REPO_ROOT}/terraform/gcp"

TERRAFORM_VERSION="1.10.5"
BTI_VENDOR_PROJECT_DEFAULT="bti-ai-consulting"
BTI_VENDOR_REGION_DEFAULT="us-central1"
BTI_VENDOR_REPO_DEFAULT="laulima-ai"
DEFAULT_IMAGE="${BTI_VENDOR_REGION_DEFAULT}-docker.pkg.dev/${BTI_VENDOR_PROJECT_DEFAULT}/${BTI_VENDOR_REPO_DEFAULT}/app:v1.0.0"
DEFAULT_LICENSE_URL="https://license.btidata.com"
CLOUD_RUN_SERVICE_NAME="laulima-ai-app"

MODE="install"
CLIENT_GCP_PROJECT="${CLIENT_GCP_PROJECT:-}"
CLIENT_GCP_REGION="${CLIENT_GCP_REGION:-us-central1}"
BRAND_NAME="${BRAND_NAME:-Laulima AI}"
INITIAL_ADMIN_EMAIL="${INITIAL_ADMIN_EMAIL:-}"
BTI_LICENSE_KEY="${BTI_LICENSE_KEY:-}"
BTI_LICENSE_SERVER_URL="${BTI_LICENSE_SERVER_URL:-$DEFAULT_LICENSE_URL}"
BTI_CONTAINER_IMAGE="${BTI_CONTAINER_IMAGE:-$DEFAULT_IMAGE}"
SF_ENV_SLUGS="${SF_ENV_SLUGS:-prod}"
CUSTOM_DOMAIN="${CUSTOM_DOMAIN:-}"
LLM_PROVIDER="${LLM_PROVIDER:-vertex_ai}"
GITHUB_REPO_OWNER="${GITHUB_REPO_OWNER:-example-org}"
GITHUB_REPO_NAME="${GITHUB_REPO_NAME:-salesforce-org}"
DELETION_PROTECTION="${DELETION_PROTECTION:-true}"

BTI_VENDOR_PROJECT="${BTI_VENDOR_PROJECT:-$BTI_VENDOR_PROJECT_DEFAULT}"
BTI_VENDOR_REGION="${BTI_VENDOR_REGION:-$BTI_VENDOR_REGION_DEFAULT}"
BTI_VENDOR_REPO="${BTI_VENDOR_REPO:-$BTI_VENDOR_REPO_DEFAULT}"
CLIENT_PROJECT_NUMBER=""
CLIENT_DEPLOYER=""

AUTO_YES=false
DRY_RUN=false
SKIP_REGISTRY_CHECK=false

# -----------------------------------------------------------------------------
# Pretty Logging Helpers
# -----------------------------------------------------------------------------
if [[ -t 1 ]]; then
  C_RESET="\033[0m"
  C_BOLD="\033[1m"
  C_BLUE="\033[1;34m"
  C_GREEN="\033[1;32m"
  C_YELLOW="\033[1;33m"
  C_RED="\033[1;31m"
  C_DIM="\033[2m"
else
  C_RESET="" C_BOLD="" C_BLUE="" C_GREEN="" C_YELLOW="" C_RED="" C_DIM=""
fi

info()    { printf "${C_BLUE}ℹ${C_RESET} %s\n" "$*"; }
success() { printf "${C_GREEN}✓${C_RESET} %s\n" "$*"; }
warn()    { printf "${C_YELLOW}⚠${C_RESET} %s\n" "$*"; }
err()     { printf "${C_RED}✗${C_RESET} %s\n" "$*" >&2; }
header()  { printf "\n${C_BOLD}==> %s${C_RESET}\n" "$*"; }

usage() {
  cat <<'EOF'
Laulima AI — One-Command GCP BYOC Installer

MODES:
  (default)                  Interactive BYOC install into a client's GCP project
  --configure-auth           Configure/fix Google SSO, AUTH_URL & Magic Link SMTP email
  --grant-bti-pull           BTI-side helper: grant keyless Artifact Registry pull
  --upgrade-app              Roll out a fresh Cloud Run revision pulling latest image
  -h, --help                 Show this help text

INSTALL OPTIONS:
  --project <id>             Target client GCP Project ID
  --region <region>          GCP region (default: us-central1)
  --brand <name>             Customer brand name (default: "Laulima AI")
  --admin-email <email>      Initial Laulima AI Admin email
  --license-key <key>        BTI tenant license key (or set BTI_LICENSE_KEY env)
  --license-url <url>        BTI License Control Plane URL (default: https://license.btidata.com)
  --image <uri>              Container image URI
  --env-slugs <csv>          Comma-separated Salesforce env slugs (default: prod)
  --custom-domain <domain>   Optional custom HTTPS domain
  --llm-provider <provider>  vertex_ai | gemini_api (default: vertex_ai)
  --github-owner <owner>     GitHub org/owner for SFDX repo (default: example-org)
  --github-repo <repo>       GitHub repo name for SFDX repo (default: salesforce-org)
  --no-deletion-protection   Allow easy teardown for sandbox/test deployments
  --skip-registry-check      Skip pre-flight Artifact Registry image check
  --dry-run                  Validate config & generate tfvars without applying
  -y, --yes                  Skip interactive confirmation prompts

GRANT-BTI-PULL OPTIONS:
  --client-project-number <num>   Client GCP Project Number (numeric)
  --client-deployer <email>       Client deployer Google email address
  --vendor-project <id>           BTI vendor GCP project (default: bti-ai-consulting)
  --vendor-region <region>        Artifact Registry region (default: us-central1)
  --vendor-repo <name>            Artifact Registry repo (default: laulima-ai)
EOF
}

# -----------------------------------------------------------------------------
# Parse CLI Arguments
# -----------------------------------------------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    --configure-auth)         MODE="configure_auth"; shift ;;
    --grant-bti-pull)         MODE="grant_bti_pull"; shift ;;
    --upgrade-app)            MODE="upgrade_app"; shift ;;
    --project)                CLIENT_GCP_PROJECT="$2"; shift 2 ;;
    --region)                 CLIENT_GCP_REGION="$2"; shift 2 ;;
    --brand)                  BRAND_NAME="$2"; shift 2 ;;
    --admin-email)            INITIAL_ADMIN_EMAIL="$2"; shift 2 ;;
    --license-key)            BTI_LICENSE_KEY="$2"; shift 2 ;;
    --license-url)            BTI_LICENSE_SERVER_URL="$2"; shift 2 ;;
    --image)                  BTI_CONTAINER_IMAGE="$2"; shift 2 ;;
    --env-slugs)              SF_ENV_SLUGS="$2"; shift 2 ;;
    --custom-domain)          CUSTOM_DOMAIN="$2"; shift 2 ;;
    --llm-provider)           LLM_PROVIDER="$2"; shift 2 ;;
    --github-owner)           GITHUB_REPO_OWNER="$2"; shift 2 ;;
    --github-repo)            GITHUB_REPO_NAME="$2"; shift 2 ;;
    --no-deletion-protection) DELETION_PROTECTION="false"; shift ;;
    --skip-registry-check)    SKIP_REGISTRY_CHECK=true; shift ;;
    --dry-run)                DRY_RUN=true; shift ;;
    -y|--yes)                 AUTO_YES=true; shift ;;
    --client-project-number)  CLIENT_PROJECT_NUMBER="$2"; shift 2 ;;
    --client-deployer)        CLIENT_DEPLOYER="$2"; shift 2 ;;
    --vendor-project)         BTI_VENDOR_PROJECT="$2"; shift 2 ;;
    --vendor-region)          BTI_VENDOR_REGION="$2"; shift 2 ;;
    --vendor-repo)            BTI_VENDOR_REPO="$2"; shift 2 ;;
    -h|--help)                usage; exit 0 ;;
    *)
      err "Unknown option: $1"
      usage
      exit 1
      ;;
  esac
done

# -----------------------------------------------------------------------------
# Helper Functions
# -----------------------------------------------------------------------------
require_cmd() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    err "Required CLI '${cmd}' is not installed. Please install it and retry."
    exit 1
  fi
}

ensure_terraform() {
  export PATH="$HOME/bin:$PATH"
  if command -v terraform >/dev/null 2>&1; then
    success "Terraform found: $(terraform version | head -n 1)"
    return 0
  fi

  local os arch
  os="$(uname -s | tr '[:upper:]' '[:lower:]')"
  arch="$(uname -m)"
  case "$arch" in
    x86_64|amd64) arch="amd64" ;;
    arm64|aarch64) arch="arm64" ;;
    *)
      err "Unsupported CPU architecture for auto-installing Terraform: $arch"
      exit 1
      ;;
  esac

  info "Terraform not found — installing Terraform ${TERRAFORM_VERSION} (${os}/${arch}) into ~/bin (no sudo required)..."
  require_cmd curl
  require_cmd unzip
  mkdir -p "$HOME/bin"
  local tmp_zip
  tmp_zip="$(mktemp /tmp/terraform-XXXXXX.zip)"
  curl -fsSL "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_${os}_${arch}.zip" -o "$tmp_zip"
  unzip -qo "$tmp_zip" -d "$HOME/bin"
  rm -f "$tmp_zip"
  chmod +x "$HOME/bin/terraform"
  if [[ -f "$HOME/.bashrc" ]] && ! grep -q 'HOME/bin' "$HOME/.bashrc"; then
    echo 'export PATH="$HOME/bin:$PATH"' >> "$HOME/.bashrc"
  fi
  success "Installed $(terraform version | head -n 1) into $HOME/bin/terraform"
}

hcl_escape() {
  local s="$1"
  s="${s//\\/\\\\}"
  s="${s//\"/\\\"}"
  printf '%s' "$s"
}

format_hcl_slug_list() {
  local csv="$1"
  local IFS=','
  local out=""
  local raw slug
  for raw in $csv; do
    slug="$(echo "$raw" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')"
    [[ -z "$slug" ]] && continue
    if [[ ! "$slug" =~ ^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$ ]]; then
      err "Invalid Salesforce environment slug '${slug}'. Must be 3-40 lowercase letters, digits, or hyphens."
      exit 1
    fi
    if [[ -n "$out" ]]; then
      out+=", "
    fi
    out+="\"${slug}\""
  done
  if [[ -z "$out" ]]; then
    err "At least one Salesforce environment slug is required (e.g., prod)."
    exit 1
  fi
  printf '[%s]' "$out"
}

prompt_default() {
  local var_name="$1"
  local prompt_text="$2"
  local default_val="$3"
  local current_val="${!var_name:-}"

  if [[ -n "$current_val" ]]; then
    return 0
  fi

  local input=""
  if [[ -n "$default_val" ]]; then
    read -r -p "${prompt_text} [${default_val}]: " input
    printf -v "$var_name" '%s' "${input:-$default_val}"
  else
    while [[ -z "$input" ]]; do
      read -r -p "${prompt_text}: " input
    done
    printf -v "$var_name" '%s' "$input"
  fi
}

prompt_secret() {
  local var_name="$1"
  local prompt_text="$2"
  local current_val="${!var_name:-}"
  if [[ -n "$current_val" ]]; then
    return 0
  fi
  local input=""
  while [[ -z "$input" ]]; do
    read -r -s -p "${prompt_text}: " input
    printf "\n"
  done
  printf -v "$var_name" '%s' "$input"
}

wait_for_login_200() {
  local app_url="$1"
  local max_wait_s="${2:-120}"
  local elapsed=0
  local code="000"

  info "Waiting for ${app_url}/login to return HTTP 200 (automatic startup DB migrations running)..."
  while (( elapsed < max_wait_s )); do
    code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 10 "${app_url}/login" || echo "000")"
    if [[ "$code" == "200" ]]; then
      success "Live health check passed: ${app_url}/login returned HTTP 200!"
      return 0
    fi
    printf "  ... HTTP %s (%ds/%ds)\n" "$code" "$elapsed" "$max_wait_s"
    sleep 5
    elapsed=$((elapsed + 5))
  done

  warn "Timed out waiting for HTTP 200 (last status: HTTP ${code}). Inspect Cloud Run logs with:"
  printf "  gcloud logging read 'resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"%s\"' --project='%s' --freshness=10m --limit=40 --order=asc --format='value(textPayload)'\n" \
    "$CLOUD_RUN_SERVICE_NAME" "$CLIENT_GCP_PROJECT"
  return 1
}

# -----------------------------------------------------------------------------
# MODE 1: BTI Vendor Keyless Artifact Registry Grant Helper
# -----------------------------------------------------------------------------
run_grant_bti_pull() {
  header "BTI Artifact Registry — Keyless Pull Grant"
  require_cmd gcloud

  if [[ -z "$CLIENT_PROJECT_NUMBER" ]]; then
    prompt_default CLIENT_PROJECT_NUMBER "Client GCP Project Number (numeric)" ""
  fi
  if [[ -z "$CLIENT_DEPLOYER" ]]; then
    prompt_default CLIENT_DEPLOYER "Client Deployer Google email" ""
  fi

  if [[ ! "$CLIENT_PROJECT_NUMBER" =~ ^[0-9]+$ ]]; then
    err "Client Project Number must be numeric (got: '${CLIENT_PROJECT_NUMBER}')."
    exit 1
  fi

  local active_acct
  active_acct="$(gcloud auth list --filter=status:ACTIVE --format='value(account)' | head -n 1 || true)"
  info "Active gcloud account: ${active_acct:-NONE}"
  info "Target BTI registry: ${BTI_VENDOR_REGION}-docker.pkg.dev/${BTI_VENDOR_PROJECT}/${BTI_VENDOR_REPO}"

  local run_agent="service-${CLIENT_PROJECT_NUMBER}@serverless-robot-prod.iam.gserviceaccount.com"
  info "Granting roles/artifactregistry.reader to Cloud Run Service Agent: ${run_agent}"
  gcloud artifacts repositories add-iam-policy-binding "$BTI_VENDOR_REPO" \
    --project="$BTI_VENDOR_PROJECT" \
    --location="$BTI_VENDOR_REGION" \
    --member="serviceAccount:${run_agent}" \
    --role="roles/artifactregistry.reader" \
    --quiet >/dev/null

  info "Granting roles/artifactregistry.reader to Client Deployer: ${CLIENT_DEPLOYER}"
  gcloud artifacts repositories add-iam-policy-binding "$BTI_VENDOR_REPO" \
    --project="$BTI_VENDOR_PROJECT" \
    --location="$BTI_VENDOR_REGION" \
    --member="user:${CLIENT_DEPLOYER}" \
    --role="roles/artifactregistry.reader" \
    --quiet >/dev/null

  success "Keyless Artifact Registry pull granted for project #${CLIENT_PROJECT_NUMBER} and deployer ${CLIENT_DEPLOYER}!"
  printf "\nThe client can now continue their install.\n"
}

# -----------------------------------------------------------------------------
# MODE 2: Upgrade Existing Client Cloud Run Service to Latest Image Digest
# -----------------------------------------------------------------------------
run_upgrade_app() {
  header "Laulima AI — Upgrade Cloud Run Revision"
  require_cmd gcloud
  require_cmd curl

  local default_proj
  default_proj="$(gcloud config get-value project 2>/dev/null || true)"
  [[ "$default_proj" == "(unset)" ]] && default_proj=""
  prompt_default CLIENT_GCP_PROJECT "Target Client GCP Project ID" "$default_proj"

  unset CLOUDSDK_CORE_PROJECT GOOGLE_CLOUD_QUOTA_PROJECT GOOGLE_CLOUD_PROJECT || true
  gcloud config set project "$CLIENT_GCP_PROJECT" --quiet >/dev/null

  info "Updating Cloud Run service '${CLOUD_RUN_SERVICE_NAME}' in ${CLIENT_GCP_PROJECT} (${CLIENT_GCP_REGION}) to ${BTI_CONTAINER_IMAGE}..."
  gcloud run services update "$CLOUD_RUN_SERVICE_NAME" \
    --project="$CLIENT_GCP_PROJECT" \
    --region="$CLIENT_GCP_REGION" \
    --image="$BTI_CONTAINER_IMAGE" \
    --update-labels="laulima-rollout=$(date +%s)" \
    --quiet

  local app_url
  app_url="$(gcloud run services describe "$CLOUD_RUN_SERVICE_NAME" \
    --project="$CLIENT_GCP_PROJECT" \
    --region="$CLIENT_GCP_REGION" \
    --format='value(status.url)')"

  success "Cloud Run revision updated: ${app_url}"
  wait_for_login_200 "$app_url" 120 || true
}

# -----------------------------------------------------------------------------
# MODE 2B: Configure / Fix Google SSO, AUTH_URL & Outbound SMTP (Magic Links)
# -----------------------------------------------------------------------------
ensure_secret_with_app_access() {
  local project="$1"
  local secret_id="$2"
  local secret_value="$3"
  local app_sa="laulima-ai-app@${project}.iam.gserviceaccount.com"

  if ! gcloud secrets describe "$secret_id" --project="$project" >/dev/null 2>&1; then
    info "Creating Secret Manager container '${secret_id}'..."
    gcloud secrets create "$secret_id" \
      --replication-policy="automatic" \
      --project="$project" \
      --quiet >/dev/null
  fi

  gcloud secrets add-iam-policy-binding "$secret_id" \
    --project="$project" \
    --member="serviceAccount:${app_sa}" \
    --role="roles/secretmanager.secretAccessor" \
    --quiet >/dev/null

  printf '%s' "$secret_value" | gcloud secrets versions add "$secret_id" \
    --data-file=- \
    --project="$project" \
    --quiet >/dev/null
}

run_configure_auth() {
  header "Laulima AI — Configure / Fix Google SSO & Magic Link Email (SMTP)"
  require_cmd gcloud
  require_cmd curl
  require_cmd jq

  local default_proj
  default_proj="$(gcloud config get-value project 2>/dev/null || true)"
  [[ "$default_proj" == "(unset)" ]] && default_proj=""
  prompt_default CLIENT_GCP_PROJECT "Target Client GCP Project ID" "$default_proj"
  prompt_default CLIENT_GCP_REGION "GCP Region" "$CLIENT_GCP_REGION"

  unset CLOUDSDK_CORE_PROJECT GOOGLE_CLOUD_QUOTA_PROJECT GOOGLE_CLOUD_PROJECT || true
  gcloud config set project "$CLIENT_GCP_PROJECT" --quiet >/dev/null

  info "Inspecting live Cloud Run service '${CLOUD_RUN_SERVICE_NAME}'..."
  local svc_json
  if ! svc_json="$(gcloud run services describe "$CLOUD_RUN_SERVICE_NAME" \
    --project="$CLIENT_GCP_PROJECT" \
    --region="$CLIENT_GCP_REGION" \
    --format=json 2>/dev/null)"; then
    err "Cloud Run service '${CLOUD_RUN_SERVICE_NAME}' not found in ${CLIENT_GCP_PROJECT} (${CLIENT_GCP_REGION})."
    exit 1
  fi

  local live_url effective_url
  live_url="$(echo "$svc_json" | jq -r '.status.url // ""')"
  if [[ -n "$CUSTOM_DOMAIN" ]]; then
    effective_url="https://${CUSTOM_DOMAIN}"
  else
    effective_url="$live_url"
  fi

  local cur_auth_url cur_google_id cur_google_secret cur_smtp_host cur_smtp_user cur_smtp_pass cur_email_from
  cur_auth_url="$(echo "$svc_json" | jq -r '.spec.template.spec.containers[0].env[]? | select(.name=="AUTH_URL") | .value // ""')"
  cur_google_id="$(echo "$svc_json" | jq -r '.spec.template.spec.containers[0].env[]? | select(.name=="AUTH_GOOGLE_ID") | .value // ""')"
  cur_google_secret="$(echo "$svc_json" | jq -r '.spec.template.spec.containers[0].env[]? | select(.name=="AUTH_GOOGLE_SECRET") | (.valueFrom.secretKeyRef.name // .value // "")')"
  cur_smtp_host="$(echo "$svc_json" | jq -r '.spec.template.spec.containers[0].env[]? | select(.name=="SMTP_HOST") | .value // ""')"
  cur_smtp_user="$(echo "$svc_json" | jq -r '.spec.template.spec.containers[0].env[]? | select(.name=="SMTP_USER") | .value // ""')"
  cur_smtp_pass="$(echo "$svc_json" | jq -r '.spec.template.spec.containers[0].env[]? | select(.name=="SMTP_PASS") | (.valueFrom.secretKeyRef.name // .value // "")')"
  cur_email_from="$(echo "$svc_json" | jq -r '.spec.template.spec.containers[0].env[]? | select(.name=="EMAIL_FROM") | .value // ""')"

  printf "\n${C_BOLD}Current Auth & Email Diagnostics:${C_RESET}\n"
  printf "  Live Cloud Run URL:   %s\n" "$live_url"
  printf "  Configured AUTH_URL:  %s" "${cur_auth_url:-(unset)}"
  if [[ "$cur_auth_url" != "$effective_url" ]]; then
    printf "  ${C_YELLOW}<-- MISMATCH (causes Google OAuth redirect_uri_mismatch!)${C_RESET}\n"
  else
    printf "  ${C_GREEN}(matches)${C_RESET}\n"
  fi
  printf "  Google SSO ID:        %s\n" "${cur_google_id:-(NOT SET — Google button hidden)}"
  printf "  Google SSO Secret:    %s\n" "${cur_google_secret:-(NOT MOUNTED)}"
  printf "  SMTP Host:            %s\n" "${cur_smtp_host:-(NOT SET — Magic Link fails with ECONNREFUSED localhost:587)}"
  printf "  SMTP User / Pass:     %s / %s\n" "${cur_smtp_user:-(not set)}" "${cur_smtp_pass:-(not mounted)}"
  printf "  From Address:         %s\n\n" "${cur_email_from:-(default noreply@laulima-ai.local)}"

  local -a env_updates=("AUTH_URL=${effective_url}")
  local -a secret_updates=()
  local changed=false
  if [[ "$cur_auth_url" != "$effective_url" ]]; then
    info "Will align AUTH_URL -> ${effective_url}"
    changed=true
  fi

  # --- Part 1: Google SSO ---
  local do_google=""
  read -r -p "Configure or update Google SSO? [Y/n]: " do_google
  if [[ -z "$do_google" || "$do_google" =~ ^[Yy]$ ]]; then
    printf "\n${C_BOLD}Google Cloud Console -> APIs & Services -> Credentials -> OAuth 2.0 Client ID (Web application):${C_RESET}\n"
    printf "  1. Authorized JavaScript origin:  ${C_GREEN}%s${C_RESET}\n" "$effective_url"
    printf "  2. Authorized redirect URI:       ${C_GREEN}%s/api/auth/callback/google${C_RESET}\n" "$effective_url"
    printf "  3. OAuth Consent Screen:          Add your Admin email under Test Users if app is in 'Testing' mode.\n\n"

    local google_id="" google_secret=""
    read -r -p "Google OAuth Client ID [${cur_google_id}]: " google_id
    google_id="${google_id:-$cur_google_id}"
    read -r -s -p "Google OAuth Client Secret (input hidden; leave blank to keep existing): " google_secret
    printf "\n"

    if [[ -n "$google_id" ]]; then
      env_updates+=("AUTH_GOOGLE_ID=${google_id}")
      changed=true
    fi
    if [[ -n "$google_secret" ]]; then
      info "Storing Google OAuth Client Secret in Secret Manager (laulima-ai-google-oauth-secret)..."
      ensure_secret_with_app_access "$CLIENT_GCP_PROJECT" "laulima-ai-google-oauth-secret" "$google_secret"
      secret_updates+=("AUTH_GOOGLE_SECRET=laulima-ai-google-oauth-secret:latest")
      changed=true
    elif [[ -n "$google_id" && -z "$cur_google_secret" ]]; then
      if gcloud secrets versions access latest --secret="laulima-ai-google-oauth-secret" --project="$CLIENT_GCP_PROJECT" >/dev/null 2>&1; then
        secret_updates+=("AUTH_GOOGLE_SECRET=laulima-ai-google-oauth-secret:latest")
        changed=true
      else
        warn "laulima-ai-google-oauth-secret has no version yet; Google SSO requires a Client Secret."
      fi
    fi
  fi

  # --- Part 2: Outbound Email / Magic Link SMTP ---
  printf "\n"
  local do_smtp=""
  read -r -p "Configure or update Outbound Email (SMTP) for Magic Links? [Y/n]: " do_smtp
  if [[ -z "$do_smtp" || "$do_smtp" =~ ^[Yy]$ ]]; then
    printf "\nChoose an SMTP provider preset:\n"
    printf "  [1] Gmail / Google Workspace (smtp.gmail.com:587 — requires 16-char Google App Password)\n"
    printf "  [2] SendGrid                 (smtp.sendgrid.net:587 — user: apikey)\n"
    printf "  [3] Custom SMTP              (Postmark / Mailgun / Office 365 / Corporate Relay)\n"
    local smtp_choice=""
    read -r -p "Select [1/2/3] (default 1): " smtp_choice
    smtp_choice="${smtp_choice:-1}"

    local smtp_host="" smtp_port="587" smtp_secure="false" smtp_user="" smtp_pass="" email_from=""
    case "$smtp_choice" in
      1)
        smtp_host="smtp.gmail.com"
        smtp_port="587"
        smtp_secure="false"
        printf "\n${C_DIM}Tip: Create a 16-character Google App Password at https://myaccount.google.com/apppasswords (requires 2-Step Verification).${C_RESET}\n"
        read -r -p "Gmail / Workspace email address [${cur_smtp_user}]: " smtp_user
        smtp_user="${smtp_user:-$cur_smtp_user}"
        read -r -s -p "16-character Google App Password (spaces auto-removed, input hidden): " smtp_pass
        printf "\n"
        smtp_pass="${smtp_pass// /}"
        email_from="$smtp_user"
        ;;
      2)
        smtp_host="smtp.sendgrid.net"
        smtp_port="587"
        smtp_secure="false"
        smtp_user="apikey"
        read -r -s -p "SendGrid API Key (input hidden): " smtp_pass
        printf "\n"
        read -r -p "Verified From email address (e.g. noreply@yourdomain.com) [${cur_email_from}]: " email_from
        email_from="${email_from:-$cur_email_from}"
        ;;
      *)
        read -r -p "SMTP Host [${cur_smtp_host}]: " smtp_host
        smtp_host="${smtp_host:-$cur_smtp_host}"
        read -r -p "SMTP Port [587]: " smtp_port
        smtp_port="${smtp_port:-587}"
        if [[ "$smtp_port" == "465" ]]; then
          smtp_secure="true"
        else
          smtp_secure="false"
        fi
        read -r -p "SMTP Username [${cur_smtp_user}]: " smtp_user
        smtp_user="${smtp_user:-$cur_smtp_user}"
        read -r -s -p "SMTP Password / API Key (input hidden): " smtp_pass
        printf "\n"
        read -r -p "From email address [${cur_email_from:-$smtp_user}]: " email_from
        email_from="${email_from:-${cur_email_from:-$smtp_user}}"
        ;;
    esac

    if [[ -n "$smtp_host" && -n "$smtp_user" && -n "$smtp_pass" ]]; then
      info "Storing SMTP password securely in Secret Manager (laulima-ai-smtp-pass)..."
      ensure_secret_with_app_access "$CLIENT_GCP_PROJECT" "laulima-ai-smtp-pass" "$smtp_pass"
      secret_updates+=("SMTP_PASS=laulima-ai-smtp-pass:latest")
      env_updates+=(
        "MAILER_PROVIDER=smtp"
        "SMTP_HOST=${smtp_host}"
        "SMTP_PORT=${smtp_port}"
        "SMTP_SECURE=${smtp_secure}"
        "SMTP_USER=${smtp_user}"
        "EMAIL_FROM=${email_from:-$smtp_user}"
      )
      changed=true
    else
      warn "Skipping SMTP update because host, username, or password was left empty."
    fi
  fi

  if [[ "$changed" != "true" ]]; then
    info "No changes requested."
    return 0
  fi

  # Apply all env & secret updates in a single atomic Cloud Run rollout
  local env_csv secret_csv
  env_csv="$(IFS=','; echo "${env_updates[*]}")"
  local -a update_cmd=(
    gcloud run services update "$CLOUD_RUN_SERVICE_NAME"
    --project="$CLIENT_GCP_PROJECT"
    --region="$CLIENT_GCP_REGION"
    --update-env-vars="$env_csv"
    --quiet
  )
  if (( ${#secret_updates[@]} > 0 )); then
    secret_csv="$(IFS=','; echo "${secret_updates[*]}")"
    update_cmd+=(--update-secrets="$secret_csv")
  fi

  info "Updating Cloud Run service '${CLOUD_RUN_SERVICE_NAME}'..."
  "${update_cmd[@]}"

  wait_for_login_200 "$effective_url" 90 || true

  # Verify live NextAuth providers endpoint
  local providers_json
  providers_json="$(curl -sS --max-time 10 "${effective_url}/api/auth/providers" 2>/dev/null || true)"
  if echo "$providers_json" | grep -q '"google"'; then
    success "Verified live /api/auth/providers: Google SSO is ENABLED!"
  else
    info "Live /api/auth/providers check: Google SSO is not enabled (Magic Link only)."
  fi

  printf "\n${C_GREEN}${C_BOLD}Auth & Email configuration updated!${C_RESET}\n"
  printf "  Sign in here:                 %s/login\n" "$effective_url"
  printf "  Google OAuth Redirect URI:    %s/api/auth/callback/google\n" "$effective_url"
  printf "  (Make sure that exact Redirect URI is saved in Google Cloud Console -> Credentials.)\n\n"
}

# -----------------------------------------------------------------------------
# MODE 3: Full Guided Client BYOC Install
# -----------------------------------------------------------------------------
run_client_install() {
  printf "${C_BOLD}\n"
  printf "===================================================================\n"
  printf "  Laulima AI — Single-Tenant BYOC Installer for Google Cloud (GCP)\n"
  printf "===================================================================\n"
  printf "${C_RESET}"

  if [[ ! -d "$TF_SOURCE_DIR" ]]; then
    err "Terraform module not found at ${TF_SOURCE_DIR}. Run this script from the Laulima AI repository."
    exit 1
  fi

  # 1. Prerequisites
  header "Step 1/6 — Checking CLI Prerequisites"
  require_cmd gcloud
  require_cmd curl
  ensure_terraform

  local active_acct
  active_acct="$(gcloud auth list --filter=status:ACTIVE --format='value(account)' | head -n 1 || true)"
  if [[ -z "$active_acct" ]]; then
    err "No active gcloud account found. Run 'gcloud auth login' first, then re-run this script."
    exit 1
  fi
  success "Authenticated as: ${active_acct}"

  # 2. Gather Deployment Configuration
  header "Step 2/6 — Deployment Configuration"
  local detected_project
  detected_project="$(gcloud config get-value project 2>/dev/null || true)"
  [[ "$detected_project" == "(unset)" ]] && detected_project=""

  prompt_default CLIENT_GCP_PROJECT "Client GCP Project ID" "$detected_project"
  prompt_default CLIENT_GCP_REGION "GCP Region" "$CLIENT_GCP_REGION"
  prompt_default BRAND_NAME "Organization / Brand Name" "$BRAND_NAME"
  prompt_default INITIAL_ADMIN_EMAIL "Initial Laulima AI Admin Email" "$active_acct"
  if [[ "$DRY_RUN" == "true" && -z "$BTI_LICENSE_KEY" ]]; then
    BTI_LICENSE_KEY="REPLACE_WITH_BTI_LICENSE_KEY"
  else
    prompt_secret BTI_LICENSE_KEY "BTI Tenant License Key (input hidden)"
  fi

  local hcl_env_slugs
  hcl_env_slugs="$(format_hcl_slug_list "$SF_ENV_SLUGS")"

  printf "\n${C_BOLD}Deployment Summary:${C_RESET}\n"
  printf "  GCP Project:         %s\n" "$CLIENT_GCP_PROJECT"
  printf "  GCP Region:          %s\n" "$CLIENT_GCP_REGION"
  printf "  Brand Name:          %s\n" "$BRAND_NAME"
  printf "  Initial Admin:       %s\n" "$INITIAL_ADMIN_EMAIL"
  printf "  Salesforce Envs:     %s\n" "$hcl_env_slugs"
  printf "  LLM Provider:        %s\n" "$LLM_PROVIDER"
  printf "  Container Image:     %s\n" "$BTI_CONTAINER_IMAGE"
  printf "  License Server:      %s\n" "$BTI_LICENSE_SERVER_URL"
  printf "  Deletion Protection: %s\n" "$DELETION_PROTECTION"
  [[ -n "$CUSTOM_DOMAIN" ]] && printf "  Custom Domain:       %s\n" "$CUSTOM_DOMAIN"

  if [[ "$AUTO_YES" != "true" && "$DRY_RUN" != "true" ]]; then
    local confirm=""
    read -r -p $'\nProceed with GCP pre-flight checks and Terraform deployment? [Y/n]: ' confirm
    if [[ -n "$confirm" && ! "$confirm" =~ ^[Yy]$ ]]; then
      info "Cancelled by user."
      exit 0
    fi
  fi

  # 3. Prepare Isolated Terraform Workspace & tfvars
  header "Step 3/6 — Preparing Isolated Client Terraform Workspace"
  local work_dir="${HOME}/.laulima-deploys/${CLIENT_GCP_PROJECT}"
  mkdir -p "$work_dir"
  cp "${TF_SOURCE_DIR}"/*.tf "$work_dir/"

  local tfvars_path="${work_dir}/terraform.tfvars"
  umask 077
  cat > "$tfvars_path" <<EOF
# Generated by scripts/install-gcp.sh for ${CLIENT_GCP_PROJECT}
gcp_project_id         = "$(hcl_escape "$CLIENT_GCP_PROJECT")"
gcp_region             = "$(hcl_escape "$CLIENT_GCP_REGION")"
brand_name             = "$(hcl_escape "$BRAND_NAME")"
initial_admin_email    = "$(hcl_escape "$INITIAL_ADMIN_EMAIL")"
bti_container_image    = "$(hcl_escape "$BTI_CONTAINER_IMAGE")"
registry_auth_mode     = "gcp_iam_keyless"
bti_license_server_url = "$(hcl_escape "$BTI_LICENSE_SERVER_URL")"
bti_license_key        = "$(hcl_escape "$BTI_LICENSE_KEY")"
llm_provider           = "$(hcl_escape "$LLM_PROVIDER")"
custom_domain          = "$(hcl_escape "$CUSTOM_DOMAIN")"
sf_environment_slugs   = ${hcl_env_slugs}
github_repo_owner      = "$(hcl_escape "$GITHUB_REPO_OWNER")"
github_repo_name       = "$(hcl_escape "$GITHUB_REPO_NAME")"
deletion_protection    = ${DELETION_PROTECTION}
EOF
  chmod 600 "$tfvars_path"
  success "Wrote locked-down Terraform config: ${tfvars_path} (mode 600)"

  if [[ "$DRY_RUN" == "true" ]]; then
    info "Dry-run mode enabled: validating Terraform configuration without contacting GCP..."
    (
      cd "$work_dir"
      terraform init -backend=false -input=false -no-color >/dev/null
      terraform validate -no-color
    )
    success "Dry-run validation passed! Workspace ready at ${work_dir}."
    exit 0
  fi

  # 4. GCP Auth, Billing, Cloud Run Service Agent & Keyless Registry Verification
  header "Step 4/6 — GCP Project Pre-Flight & Keyless Registry Check"
  unset CLOUDSDK_CORE_PROJECT GOOGLE_CLOUD_QUOTA_PROJECT GOOGLE_CLOUD_PROJECT GOOGLE_APPLICATION_CREDENTIALS || true
  gcloud config set project "$CLIENT_GCP_PROJECT" --quiet >/dev/null

  local project_number
  project_number="$(gcloud projects describe "$CLIENT_GCP_PROJECT" --format='value(projectNumber)')"
  if [[ -z "$project_number" ]]; then
    err "Could not resolve GCP Project Number for '${CLIENT_GCP_PROJECT}'. Verify permissions and Project ID."
    exit 1
  fi
  success "Resolved GCP Project Number: ${project_number}"

  local billing_enabled
  billing_enabled="$(gcloud billing projects describe "$CLIENT_GCP_PROJECT" --format='value(billingEnabled)' 2>/dev/null || echo "unknown")"
  if [[ "$billing_enabled" == "False" || "$billing_enabled" == "false" ]]; then
    err "Billing is NOT enabled on project '${CLIENT_GCP_PROJECT}'."
    err "Enable billing here and re-run: https://console.cloud.google.com/billing/linkedaccount?project=${CLIENT_GCP_PROJECT}"
    exit 1
  fi

  info "Ensuring Cloud Run API and Service Agent identity exist..."
  gcloud services enable run.googleapis.com --project="$CLIENT_GCP_PROJECT" --quiet
  gcloud beta services identity create --service=run.googleapis.com --project="$CLIENT_GCP_PROJECT" --quiet >/dev/null 2>&1 || true
  local run_agent="service-${project_number}@serverless-robot-prod.iam.gserviceaccount.com"
  success "Cloud Run Service Agent ready: ${run_agent}"

  if [[ "$SKIP_REGISTRY_CHECK" != "true" ]]; then
    info "Verifying keyless pull access to ${BTI_CONTAINER_IMAGE}..."
    while ! gcloud artifacts docker images describe "$BTI_CONTAINER_IMAGE" >/dev/null 2>&1; do
      warn "Access to BTI's container registry is not yet granted for this project/deployer."
      printf "\n${C_BOLD}Ask your BTI consultant to run this one command in BTI's GCP account:${C_RESET}\n\n"
      printf "  ./scripts/install-gcp.sh --grant-bti-pull \\\n"
      printf "    --client-project-number %s \\\n" "$project_number"
      printf "    --client-deployer %s\n\n" "$active_acct"
      if [[ "$AUTO_YES" == "true" ]]; then
        err "Registry access missing in --yes non-interactive mode. Grant pull access first and re-run."
        exit 1
      fi
      read -r -p "Press [Enter] once BTI has granted pull access (or Ctrl+C to exit)... " _
    done
    success "Keyless Artifact Registry access verified!"
  fi

  # Bind Terraform Google provider explicitly to the active client gcloud OAuth token
  # (prevents Cloud Shell host metadata from overriding ADC in cross-account sessions).
  export GOOGLE_OAUTH_ACCESS_TOKEN
  GOOGLE_OAUTH_ACCESS_TOKEN="$(gcloud auth print-access-token)"

  # 5. Terraform Init, Plan & Apply
  header "Step 5/6 — Provisioning GCP Infrastructure via Terraform (~6-10 mins)"
  (
    cd "$work_dir"
    terraform init -upgrade -input=false
    terraform plan -out=tfplan -input=false
    terraform apply -input=false tfplan
    rm -f tfplan
  )

  local app_url db_conn
  app_url="$(cd "$work_dir" && terraform output -raw app_url)"
  db_conn="$(cd "$work_dir" && terraform output -raw database_host)"
  success "Infrastructure provisioned!"

  # Align AUTH_URL to the actual live Cloud Run URL so OAuth callbacks never mismatch
  gcloud run services update "$CLOUD_RUN_SERVICE_NAME" \
    --project="$CLIENT_GCP_PROJECT" \
    --region="$CLIENT_GCP_REGION" \
    --update-env-vars="AUTH_URL=${app_url}" \
    --quiet >/dev/null || true

  # 6. Verify Live Container & Automatic Startup DB Migrations
  header "Step 6/6 — Verifying Live App & Automatic Startup DB Migrations"
  wait_for_login_200 "$app_url" 120 || true

  # Optional Interactive Google SSO + Magic Link SMTP Wiring
  if [[ "$AUTO_YES" != "true" ]]; then
    printf "\n"
    local setup_auth=""
    read -r -p "Would you like to configure Google SSO and/or Magic Link Email (SMTP) right now? [Y/n]: " setup_auth
    if [[ -z "$setup_auth" || "$setup_auth" =~ ^[Yy]$ ]]; then
      run_configure_auth
    fi
  fi

  printf "\n${C_GREEN}${C_BOLD}"
  printf "===================================================================\n"
  printf "  Laulima AI Deployment Complete!\n"
  printf "===================================================================\n"
  printf "${C_RESET}"
  printf "  Live App URL:           %s/login\n" "$app_url"
  printf "  Google OAuth Callback:  %s/api/auth/callback/google\n" "$app_url"
  printf "  Initial Admin Email:    %s\n" "$INITIAL_ADMIN_EMAIL"
  printf "  Cloud SQL Instance:     %s\n" "$db_conn"
  printf "  Terraform State Dir:    %s\n" "$work_dir"
  printf "\nNext Steps:\n"
  printf "  1. Open %s/login and sign in as %s.\n" "$app_url" "$INITIAL_ADMIN_EMAIL"
  printf "  2. Open %s/admin/setup to connect your Salesforce org & GitHub repo.\n" "$app_url"
  printf "  3. To reconfigure SSO or SMTP anytime, run:\n"
  printf "     ./scripts/install-gcp.sh --configure-auth --project %s --region %s\n\n" "$CLIENT_GCP_PROJECT" "$CLIENT_GCP_REGION"
}

# -----------------------------------------------------------------------------
# Entrypoint Dispatch
# -----------------------------------------------------------------------------
case "$MODE" in
  configure_auth) run_configure_auth ;;
  grant_bti_pull) run_grant_bti_pull ;;
  upgrade_app)    run_upgrade_app ;;
  install)        run_client_install ;;
  *)
    err "Invalid mode: $MODE"
    exit 1
    ;;
esac

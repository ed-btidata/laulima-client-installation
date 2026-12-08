#!/usr/bin/env bash
# =============================================================================
# Laulima AI — Least-Privilege Salesforce Security Package Deployer
# =============================================================================
# Deploys the exact Permission Sets needed for Laulima AI's 4-secret isolation
# model using Salesforce CLI (sf).
#
# Usage:
#   Production (Read-Only baseline):
#     ./sf-security-setup/scripts/deploy-security-package.sh \
#       --target-org prod-alias --mode prod
#
#   Production (with optional Support Intake + Isolated Release Deploy):
#     ./sf-security-setup/scripts/deploy-security-package.sh \
#       --target-org prod-alias --mode prod --include-support --include-release
#
#   Non-Production Sandbox (Dev / QA / UAT):
#     ./sf-security-setup/scripts/deploy-security-package.sh \
#       --target-org dev-sandbox --mode sandbox
# =============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
PERMSET_DIR="${PKG_ROOT}/force-app/main/default/permissionsets"

TARGET_ORG=""
MODE=""
INCLUDE_SUPPORT=false
INCLUDE_RELEASE=false
DRY_RUN=false

usage() {
  cat <<'EOF'
Laulima AI — Least-Privilege Salesforce Security Package Deployer

REQUIRED:
  --target-org <alias>    Authenticated Salesforce CLI org alias or username
  --mode <prod|sandbox>   Deployment scope (prod or sandbox)

OPTIONS (prod mode):
  --include-support       Also deploy Laulima_Prod_Support_Intake (scoped Case)
  --include-release       Also deploy Laulima_Prod_Release_Deploy (isolated CI)

GENERAL:
  --dry-run               Validate metadata with --dry-run (no org mutation)
  -h, --help              Show this help text
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target-org)      TARGET_ORG="$2"; shift 2 ;;
    --mode)            MODE="$2"; shift 2 ;;
    --include-support) INCLUDE_SUPPORT=true; shift ;;
    --include-release) INCLUDE_RELEASE=true; shift ;;
    --dry-run)         DRY_RUN=true; shift ;;
    -h|--help)         usage; exit 0 ;;
    *)
      echo "ERROR: Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
done

if [[ -z "$TARGET_ORG" || -z "$MODE" ]]; then
  echo "ERROR: Both --target-org and --mode (prod|sandbox) are required." >&2
  usage
  exit 1
fi

if [[ "$MODE" != "prod" && "$MODE" != "sandbox" ]]; then
  echo "ERROR: --mode must be 'prod' or 'sandbox' (got: '${MODE}')." >&2
  exit 1
fi

if ! command -v sf >/dev/null 2>&1; then
  echo "ERROR: Salesforce CLI ('sf') is not installed. Run: npm install -g @salesforce/cli" >&2
  exit 1
fi

SOURCE_PATHS=()

if [[ "$MODE" == "sandbox" ]]; then
  # Guardrail: refuse deploying Laulima_Sandbox_DevOps to a Production org
  ORG_JSON="$(sf org display --target-org "$TARGET_ORG" --json 2>/dev/null || true)"
  if [[ -n "$ORG_JSON" ]] && command -v jq >/dev/null 2>&1; then
    INSTANCE_URL="$(echo "$ORG_JSON" | jq -r '.result.instanceUrl // ""')"
    IS_SANDBOX="$(echo "$ORG_JSON" | jq -r '.result.isSandbox // false')"
    IS_SCRATCH="$(echo "$ORG_JSON" | jq -r '.result.isScratch // false')"
    if [[ "$IS_SANDBOX" != "true" && "$IS_SCRATCH" != "true" && "$INSTANCE_URL" != *".sandbox."* && "$INSTANCE_URL" != *".scratch."* ]]; then
      echo "ERROR: Refusing to deploy Laulima_Sandbox_DevOps to non-sandbox org '${TARGET_ORG}' (${INSTANCE_URL})." >&2
      echo "       Use --mode prod for Production orgs." >&2
      exit 1
    fi
  fi
  SOURCE_PATHS+=("${PERMSET_DIR}/Laulima_Sandbox_DevOps.permissionset-meta.xml")
else
  SOURCE_PATHS+=("${PERMSET_DIR}/Laulima_Prod_ReadOnly.permissionset-meta.xml")
  if [[ "$INCLUDE_SUPPORT" == "true" ]]; then
    SOURCE_PATHS+=("${PERMSET_DIR}/Laulima_Prod_Support_Intake.permissionset-meta.xml")
  fi
  if [[ "$INCLUDE_RELEASE" == "true" ]]; then
    SOURCE_PATHS+=("${PERMSET_DIR}/Laulima_Prod_Release_Deploy.permissionset-meta.xml")
  fi
fi

CMD=(sf project deploy start --target-org "$TARGET_ORG")
for p in "${SOURCE_PATHS[@]}"; do
  CMD+=(--source-dir "$p")
done
if [[ "$DRY_RUN" == "true" ]]; then
  CMD+=(--dry-run)
fi

echo "==> Deploying Laulima AI least-privilege Permission Sets (mode=${MODE}, target=${TARGET_ORG}):"
for p in "${SOURCE_PATHS[@]}"; do
  echo "    - $(basename "$p")"
done

(
  cd "$PKG_ROOT"
  "${CMD[@]}"
)

echo "✓ Deployment complete!"
echo "  Next: Assign each Permission Set to its dedicated Integration User (Profile: 'Minimum Access - API Only Integrations')."

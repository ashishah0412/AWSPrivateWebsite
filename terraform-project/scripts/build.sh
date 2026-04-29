#!/usr/bin/env bash
###############################################################################
# scripts/build.sh
#
# Prepares artefacts that Terraform references before `terraform apply`:
#   - Zips each Lambda function source into deployment packages
#   - Builds the React app with the correct .env for the chosen option
#   - Uploads the React build to S3 (post-apply step)
#
# Usage:
#   ./scripts/build.sh lambda            # zip Lambda functions only
#   ./scripts/build.sh react-a           # build React for Option A
#   ./scripts/build.sh react-b           # build React for Option B
#   ./scripts/build.sh all-a             # lambda + react for Option A
#   ./scripts/build.sh all-b             # lambda + react for Option B
#   ./scripts/build.sh upload-react      # sync react-app/build/ to S3
#   ./scripts/build.sh verify            # verify all zips exist
###############################################################################
set -euo pipefail

# ─── Resolve paths relative to this script ────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
COGNITO_DIR="$ROOT_DIR/lambda-functions/customer-handler-cognito"
ALB_DIR="$ROOT_DIR/lambda-functions/customer-handler-alb"
REACT_DIR="$ROOT_DIR/react-app"

# ─── Colours (disabled if not a tty) ─────────────────────────────────────
if [[ -t 1 ]]; then
  RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
else
  RED=''; GREEN=''; YELLOW=''; NC=''
fi
ok()   { echo -e "  ${GREEN}✓${NC} $1"; }
warn() { echo -e "  ${YELLOW}⚠${NC} $1"; }
fail() { echo -e "  ${RED}✗${NC} $1"; }

# ─── Prerequisite checks ─────────────────────────────────────────────────
check_zip() {
  echo "──── Checking prerequisites ────"
  if command -v zip &>/dev/null; then
    ok "zip found: $(which zip)"
  else
    fail "zip is NOT installed.  Install it first:"
    echo "       Ubuntu/Debian : sudo apt-get install -y zip"
    echo "       Amazon Linux  : sudo yum install -y zip"
    echo "       macOS         : brew install zip   (may already be present)"
    exit 1
  fi
  echo ""
}

# ═══════════════════════════════════════════════════════════════════════════
# Lambda zip builder
# ═══════════════════════════════════════════════════════════════════════════
build_lambda() {
  check_zip

  echo "──── Zipping Lambda functions ────"
  echo ""
  echo "  Source directories:"
  echo "    Option A  : $COGNITO_DIR"
  echo "    Option B  : $ALB_DIR"
  echo ""

  local errors=0

  # --- Option A: 4 individual functions ---
  echo "  ── Option A (Cognito) — 4 functions ──"
  for fn in create read update delete; do
    local src="$COGNITO_DIR/${fn}.mjs"
    local dst="$COGNITO_DIR/${fn}.zip"

    if [[ ! -f "$src" ]]; then
      fail "Source file not found: $src"
      errors=$((errors + 1))
      continue
    fi

    rm -f "$dst"

    if (cd "$COGNITO_DIR" && zip -j "${fn}.zip" "${fn}.mjs"); then
      ok "${fn}.zip  ($(wc -c < "$dst") bytes)"
    else
      fail "zip command failed for ${fn}.zip"
      errors=$((errors + 1))
    fi
  done

  echo ""

  # --- Option B: single unified handler ---
  echo "  ── Option B (ALB) — 1 unified function ──"
  local alb_src="$ALB_DIR/index.mjs"
  local alb_dst="$ALB_DIR/handler.zip"

  if [[ ! -f "$alb_src" ]]; then
    fail "Source file not found: $alb_src"
    errors=$((errors + 1))
  else
    rm -f "$alb_dst"
    if (cd "$ALB_DIR" && zip -j handler.zip index.mjs); then
      ok "handler.zip  ($(wc -c < "$alb_dst") bytes)"
    else
      fail "zip command failed for handler.zip"
      errors=$((errors + 1))
    fi
  fi

  echo ""

  # --- Summary ---
  if [[ $errors -gt 0 ]]; then
    echo -e "${RED}$errors error(s) — see messages above.${NC}"
    exit 1
  fi

  echo -e "${GREEN}All 5 Lambda zip packages created successfully:${NC}"
  echo ""
  find "$ROOT_DIR/lambda-functions" -name "*.zip" -exec ls -lh {} \; | sed 's/^/    /'
  echo ""
  echo "  Next steps:"
  echo "    cd option-a-oidc-cognito   # or option-b-alb-oauth"
  echo "    cp terraform.tfvars.example terraform.tfvars"
  echo "    # fill in your Azure Entra ID values in terraform.tfvars"
  echo "    terraform init"
  echo "    terraform apply"
  echo ""
}

# ═══════════════════════════════════════════════════════════════════════════
# Verify zips exist (useful before terraform plan/apply)
# ═══════════════════════════════════════════════════════════════════════════
verify_zips() {
  echo "──── Verifying Lambda zip packages ────"
  local missing=0

  local expected_files=(
    "$COGNITO_DIR/create.zip"
    "$COGNITO_DIR/read.zip"
    "$COGNITO_DIR/update.zip"
    "$COGNITO_DIR/delete.zip"
    "$ALB_DIR/handler.zip"
  )

  for f in "${expected_files[@]}"; do
    if [[ -f "$f" ]]; then
      local sz
      sz=$(wc -c < "$f")
      if [[ "$sz" -gt 0 ]]; then
        ok "$(basename "$f")  ($sz bytes)  ← $f"
      else
        fail "EMPTY: $f  (0 bytes — re-run './scripts/build.sh lambda')"
        missing=$((missing + 1))
      fi
    else
      fail "MISSING: $f"
      missing=$((missing + 1))
    fi
  done

  echo ""
  if [[ $missing -gt 0 ]]; then
    echo -e "${RED}$missing zip(s) missing or empty.${NC}"
    echo "  Run:  ./scripts/build.sh lambda"
    exit 1
  else
    echo -e "${GREEN}All 5 zips present and non-empty — ready for terraform apply.${NC}"
  fi
}

# ═══════════════════════════════════════════════════════════════════════════
# React build
# ═══════════════════════════════════════════════════════════════════════════
build_react() {
  local option="${1:-a}"
  echo "──── Building React app (Option ${option^^}) ────"

  for cmd in node npm; do
    if ! command -v $cmd &>/dev/null; then
      echo -e "${RED}$cmd is required for React build.  Install Node.js >= 18.${NC}"
      exit 1
    fi
  done

  local env_file="$REACT_DIR/.env"

  if [[ "$option" == "a" ]]; then
    local tf_dir="$ROOT_DIR/option-a-oidc-cognito"
    local cognito_domain="PLACEHOLDER.auth.us-east-1.amazoncognito.com"
    local client_id="PLACEHOLDER"
    local tenant_id="PLACEHOLDER"

    if [[ -d "$tf_dir/.terraform" ]]; then
      echo "  Reading Terraform outputs…"
      cognito_domain=$(cd "$tf_dir" && terraform output -raw cognito_domain 2>/dev/null) || true
      client_id=$(cd "$tf_dir" && terraform output -raw cognito_app_client_id 2>/dev/null) || true
      tenant_id=$(cd "$tf_dir" && terraform output -raw entra_tenant_id 2>/dev/null) || true
    else
      warn "Terraform not yet initialised in $tf_dir"
      warn "Using placeholder values — rebuild after 'terraform apply'"
    fi

    cat > "$env_file" <<EOF
REACT_APP_AUTH_MODE=cognito
REACT_APP_COGNITO_DOMAIN=${cognito_domain}
REACT_APP_COGNITO_CLIENT_ID=${client_id}
REACT_APP_COGNITO_REDIRECT_URI=https://myinternalprivatewebsite.local/callback
REACT_APP_COGNITO_LOGOUT_URI=https://myinternalprivatewebsite.local/logout
REACT_APP_API_BASE_URL=https://myinternalprivatewebsite.local/api
REACT_APP_ENTRA_TENANT_ID=${tenant_id}
EOF

  elif [[ "$option" == "b" ]]; then
    local tf_dir="$ROOT_DIR/option-b-alb-oauth"
    local tenant_id="PLACEHOLDER"

    if [[ -d "$tf_dir/.terraform" ]]; then
      tenant_id=$(cd "$tf_dir" && terraform output -raw entra_tenant_id 2>/dev/null) || true
    fi

    cat > "$env_file" <<EOF
REACT_APP_AUTH_MODE=alb
REACT_APP_API_BASE_URL=/api
REACT_APP_ENTRA_TENANT_ID=${tenant_id}
EOF
  else
    echo -e "${RED}Unknown option: $option  (use 'a' or 'b')${NC}"
    exit 1
  fi

  echo ""
  echo "  .env written ($env_file):"
  cat "$env_file" | sed 's/^/    /'
  echo ""

  echo "  Running: npm ci …"
  (cd "$REACT_DIR" && npm ci --silent)

  echo "  Running: npm run build …"
  (cd "$REACT_DIR" && npm run build)

  echo ""
  ok "React build complete → react-app/build/"
  echo ""
  echo "  Next step:  ./scripts/build.sh upload-react myinternalprivatewebsite.local"
  echo ""
}

# ═══════════════════════════════════════════════════════════════════════════
# Upload React build to S3
# ═══════════════════════════════════════════════════════════════════════════
upload_react() {
  local bucket="${1:-myinternalprivatewebsite.local}"

  if ! command -v aws &>/dev/null; then
    echo -e "${RED}aws CLI is required.  Install AWS CLI v2.${NC}"
    exit 1
  fi

  local build_dir="$REACT_DIR/build"
  if [[ ! -d "$build_dir" ]]; then
    echo -e "${RED}react-app/build/ does not exist.${NC}"
    echo "  Run './scripts/build.sh react-a' or 'react-b' first."
    exit 1
  fi

  echo "──── Uploading React build to s3://${bucket} ────"
  aws s3 sync "$build_dir" "s3://${bucket}/" --delete
  ok "Upload complete → s3://${bucket}/"
  echo ""
}

# ═══════════════════════════════════════════════════════════════════════════
# Main dispatcher
# ═══════════════════════════════════════════════════════════════════════════
case "${1:-help}" in
  lambda)        build_lambda ;;
  react-a)       build_react a ;;
  react-b)       build_react b ;;
  all-a)         build_lambda; build_react a ;;
  all-b)         build_lambda; build_react b ;;
  upload-react)  upload_react "${2:-myinternalprivatewebsite.local}" ;;
  verify)        verify_zips ;;
  *)
    echo ""
    echo "Usage: ./scripts/build.sh <command>"
    echo ""
    echo "Commands:"
    echo "  lambda         Zip all Lambda function source files into .zip packages"
    echo "  verify         Check that all required .zip files exist and are non-empty"
    echo "  react-a        Build React app configured for Option A (OIDC + Cognito)"
    echo "  react-b        Build React app configured for Option B (ALB native OAuth)"
    echo "  all-a          Run 'lambda' then 'react-a'"
    echo "  all-b          Run 'lambda' then 'react-b'"
    echo "  upload-react   aws s3 sync react-app/build/ to S3 bucket"
    echo ""
    echo "Typical workflow (Option A):"
    echo "  1.  ./scripts/build.sh lambda"
    echo "  2.  ./scripts/build.sh verify"
    echo "  3.  cd option-a-oidc-cognito"
    echo "  4.  cp terraform.tfvars.example terraform.tfvars   # fill in Azure values"
    echo "  5.  terraform init && terraform apply"
    echo "  6.  cd .."
    echo "  7.  ./scripts/build.sh react-a"
    echo "  8.  ./scripts/build.sh upload-react myinternalprivatewebsite.local"
    echo ""
    exit 1 ;;
esac

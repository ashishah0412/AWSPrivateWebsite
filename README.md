# AWS Private Website — Azure Entra ID Authentication

Production-grade, modularized Terraform implementation of an **internal-only HTTPS website** on AWS with **Azure Entra ID** authentication and a **ReactJS Customer CRUD application** backed by **Lambda + DynamoDB**.

Two independently deployable options are provided:

| | Option A | Option B |
|---|---|---|
| **Auth pattern** | OIDC via AWS Cognito | ALB native `authenticate-oidc` |
| **Identity broker** | Cognito User Pool | ALB itself |
| **API layer** | Private API Gateway + Cognito Authorizer | ALB → Lambda Target Group |
| **Token handling** | Client-side (React manages JWT) | Server-side (ALB session cookie) |
| **Cognito required** | Yes | No |
| **AWS services count** | Higher (Cognito, API GW, extra VPCEs) | Lower |
| **Complexity** | Medium-High | Low-Medium |

---

## Table of Contents

1. [Repository Structure](#1-repository-structure)
2. [Architecture Diagrams](#2-architecture-diagrams)
3. [Prerequisites](#3-prerequisites)
4. [Azure Entra ID Setup (Do This First)](#4-azure-entra-id-setup-do-this-first)
5. [Deploying Option A — OIDC + Cognito](#5-deploying-option-a--oidc--cognito)
6. [Deploying Option B — ALB Native OAuth](#6-deploying-option-b--alb-native-oauth)
7. [Building and Uploading the React App](#7-building-and-uploading-the-react-app)
8. [Testing Guide](#8-testing-guide)
9. [Cleanup / Destroy](#9-cleanup--destroy)
10. [Module Reference](#10-module-reference)
11. [Troubleshooting](#11-troubleshooting)
12. [Security Considerations](#12-security-considerations)

---

## 1. Repository Structure

```
├── modules/                         # Reusable Terraform modules
│   ├── networking/                  #   VPC, subnets, IGW, route tables
│   ├── security-groups/             #   All security groups
│   ├── vpc-endpoints/               #   S3 Interface, DynamoDB Gateway, API GW, Cognito
│   ├── nat-gateway/                 #   NAT GW for outbound to Azure Entra ID
│   ├── acm-certificate/             #   Self-signed TLS cert via Terraform TLS provider
│   ├── s3-private-website/          #   Private S3 bucket + bucket policy
│   ├── dynamodb/                    #   Customers table
│   ├── lambda/                      #   Lambda functions + IAM role
│   ├── cognito/                     #   User Pool + Entra ID OIDC IdP (Option A only)
│   ├── api-gateway/                 #   Private REST API + Cognito Authorizer (Option A only)
│   ├── alb/                         #   Internal ALB, target groups, listener rules
│   └── route53/                     #   Private hosted zone + A-alias record
│
├── option-a-oidc-cognito/           # Root config: Option A
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
│
├── option-b-alb-oauth/              # Root config: Option B
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
│
├── lambda-functions/
│   ├── customer-handler-cognito/    # 4 individual .mjs files (Option A)
│   │   ├── create.mjs
│   │   ├── read.mjs
│   │   ├── update.mjs
│   │   └── delete.mjs
│   └── customer-handler-alb/        # Single unified handler (Option B)
│       └── index.mjs
│
├── react-app/                       # Shared React CRUD app (both options)
│   ├── public/index.html
│   ├── src/
│   │   ├── auth/AuthProvider.js     # Dual-mode: "cognito" or "alb" via env var
│   │   ├── components/
│   │   │   ├── Navbar.js
│   │   │   ├── CustomerForm.js
│   │   │   └── CustomerList.js
│   │   ├── services/api.js
│   │   ├── App.js
│   │   └── index.js
│   ├── package.json
│   ├── .env.option-a.example
│   └── .env.option-b.example
│
├── scripts/
│   └── build.sh                     # Zip Lambda + build React helper
│
├── .gitignore
└── README.md                        # ← You are here
```

---

## 2. Architecture Diagrams

### Option A — OIDC + Cognito

```
   Internal User
        │
        ▼
   Route 53 (Private Zone)
        │
        ▼
   ┌─────────────────────────────────────────────┐
   │          Internal ALB (HTTPS:443)            │
   │  ┌─────────┬──────────────┐                  │
   │  │ /       │ /api/*       │                  │
   │  │ static  │ forward to   │                  │
   │  │ → S3 TG │ API GW TG   │                  │
   │  └────┬────┴──────┬───────┘                  │
   └───────┼───────────┼──────────────────────────┘
           │           │
     S3 Bucket    Private API Gateway
     (PrivateLink) (VPC Endpoint)
                       │
                  Cognito Authorizer ← validates JWT
                       │
              ┌────────┼────────┐
              ▼        ▼        ▼
          Lambda    Lambda    Lambda    → DynamoDB
          create    read      update      (VPC GW Endpoint)
                              delete

   Cognito User Pool ←── OIDC federation ──→ Azure Entra ID
                                              (via NAT Gateway)
```

### Option B — ALB Native OAuth

```
   Internal User
        │
        ▼
   Route 53 (Private Zone)
        │
        ▼
   ┌──────────────────────────────────────────────┐
   │          Internal ALB (HTTPS:443)             │
   │                                               │
   │  authenticate-oidc action → Azure Entra ID    │
   │  (via NAT Gateway)                            │
   │                                               │
   │  ┌──────────┬─────────────┐                   │
   │  │ /*       │ /api/*      │                   │
   │  │ auth+fwd │ auth+fwd   │                   │
   │  │ → S3 TG  │ → Lambda TG│                   │
   │  └────┬─────┴──────┬──────┘                   │
   └───────┼────────────┼─────────────────────────┘
           │            │
     S3 Bucket     Lambda (unified handler)
     (PrivateLink)  reads x-amzn-oidc-data header
                         │
                         ▼
                      DynamoDB
                      (VPC GW Endpoint)
```

---

## 3. Prerequisites

| Tool | Version | Purpose |
|------|---------|---------|
| **Terraform** | ≥ 1.5 | Infrastructure provisioning |
| **AWS CLI** | v2 | S3 uploads, verification |
| **Node.js** | ≥ 18 | React build, Lambda runtime |
| **npm** | ≥ 9 | React dependencies |
| **zip** | any | Lambda packaging |
| **Azure access** | Global Admin or Application Admin | Entra ID app registration |
| **AWS account** | IAM user/role with admin privileges | Resource creation |

Ensure your AWS CLI is configured:

```bash
aws configure
# or
export AWS_PROFILE=your-profile
```

---

## 4. Azure Entra ID Setup (Do This First)

You **must** complete the Azure configuration before running Terraform.

### 4.1 — For Option A (OIDC + Cognito)

#### Step 1: Register the Application

1. Open [Azure Portal](https://portal.azure.com) → **Microsoft Entra ID** → **App registrations** → **New registration**
2. Fill in:
   - **Name:** `AWS-Private-Website-OIDC`
   - **Supported account types:** *Accounts in this organizational directory only (Single tenant)*
   - **Redirect URI:** Leave blank for now (you will add it after `terraform apply`)
3. Click **Register**
4. On the **Overview** page, copy:
   - **Application (client) ID** → this is your `entra_client_id`
   - **Directory (tenant) ID** → this is your `entra_tenant_id`

#### Step 2: Create a Client Secret

1. Go to **Certificates & secrets** → **Client secrets** → **New client secret**
2. Description: `terraform-managed`
3. Expiry: choose 12 or 24 months
4. Click **Add**
5. **Immediately copy** the **Value** column → this is your `entra_client_secret`
   > ⚠️ You can only see this value once. If you lose it, you must create a new secret.

#### Step 3: Configure Token Claims

1. Go to **Token configuration** → **Add optional claim**
2. Token type: **ID**
3. Select: `email`, `preferred_username`, `given_name`, `family_name`
4. Click **Add** (accept the Microsoft Graph permission prompt)

#### Step 4: Configure API Permissions

1. Go to **API permissions** → **Add a permission**
2. Select **Microsoft Graph** → **Delegated permissions**
3. Add: `openid`, `profile`, `email`
4. Click **Grant admin consent for [Your Org]** ← **This is critical**
5. Verify all three permissions show a green ✓ under "Status"

#### Step 5: Add the Redirect URI (After Terraform Apply)

After running `terraform apply` for Option A, Terraform outputs `entra_redirect_uri`. Go back to:

1. **App registrations** → your app → **Authentication** → **Add a platform** → **Web**
2. Redirect URI: paste the value from `terraform output entra_redirect_uri`
   - It will look like: `https://pvt-website-auth.auth.us-east-1.amazoncognito.com/oauth2/idpresponse`
3. Click **Configure**

---

### 4.2 — For Option B (ALB Native OAuth)

#### Step 1: Register the Application

1. **Microsoft Entra ID** → **App registrations** → **New registration**
2. Fill in:
   - **Name:** `AWS-Private-Website-ALB-OAuth`
   - **Supported account types:** *Single tenant*
   - **Redirect URI:** Web → `https://myinternalprivatewebsite.local/oauth2/idpresponse`
     > This is the ALB's built-in OIDC callback path. You can enter it now because the domain is known.
3. Click **Register**
4. Copy **Application (client) ID** and **Directory (tenant) ID**

#### Step 2: Create a Client Secret

Same as Option A Step 2 above. Copy the **Value**.

#### Step 3: Token Configuration

Same as Option A Step 3 above.

#### Step 4: API Permissions

Same as Option A Step 4 above — add `openid`, `profile`, `email` and grant admin consent.

---

### 4.3 — Summary of Values Needed for Terraform

After completing the Azure steps you should have three values:

| Variable | Where to find it |
|----------|-----------------|
| `entra_tenant_id` | App registration → Overview → Directory (tenant) ID |
| `entra_client_id` | App registration → Overview → Application (client) ID |
| `entra_client_secret` | App registration → Certificates & secrets → Client secret Value |

---

## 5. Deploying Option A — OIDC + Cognito

### Step 1: Zip Lambda Functions

```bash
cd /path/to/terraform-project
./scripts/build.sh lambda
```

This creates:
- `lambda-functions/customer-handler-cognito/create.zip`
- `lambda-functions/customer-handler-cognito/read.zip`
- `lambda-functions/customer-handler-cognito/update.zip`
- `lambda-functions/customer-handler-cognito/delete.zip`
- `lambda-functions/customer-handler-alb/handler.zip`

### Step 2: Create terraform.tfvars

```bash
cd option-a-oidc-cognito
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` and fill in your Azure Entra ID values:

```hcl
entra_tenant_id     = "abcd1234-...your real tenant ID..."
entra_client_id     = "efgh5678-...your real client ID..."
entra_client_secret = "your~actual~secret~value"
```

### Step 3: Terraform Init and Apply

```bash
terraform init
terraform plan          # review the plan — expect ~45 resources
terraform apply         # type "yes" to confirm
```

### Step 4: Add Redirect URI to Azure (Post-Apply)

```bash
terraform output entra_redirect_uri
```

Copy the output and add it as a Redirect URI in your Azure Entra ID app registration (see section 4.1 Step 5 above).

### Step 5: Build and Upload React App

```bash
cd ..
./scripts/build.sh react-a    # reads Cognito config from terraform output
./scripts/build.sh upload-react myinternalprivatewebsite.local
```

Or manually:
```bash
cd react-app
cp .env.option-a.example .env
# Edit .env with values from: terraform output react_env_file_content
npm ci
npm run build
aws s3 sync build/ s3://myinternalprivatewebsite.local/ --delete
```

### Step 6: Verify

From an EC2 instance inside the VPC:

```bash
curl -v -k -L https://myinternalprivatewebsite.local
```

Open a browser (via SSM Session Manager port-forwarding or VPN) and navigate to `https://myinternalprivatewebsite.local`. You should see the login page → click "Login with Azure AD" → redirected to Microsoft login → back to the Customer CRUD app.

---

## 6. Deploying Option B — ALB Native OAuth

### Step 1: Zip Lambda Functions

```bash
cd /path/to/terraform-project
./scripts/build.sh lambda     # same command — zips both option sets
```

### Step 2: Create terraform.tfvars

```bash
cd option-b-alb-oauth
cp terraform.tfvars.example terraform.tfvars
```

Edit with your Azure values (same three values as Option A, but from the **separate** app registration if you created one, or the same one if reusing).

### Step 3: Terraform Init and Apply

```bash
terraform init
terraform plan          # expect ~30 resources (fewer than Option A)
terraform apply
```

### Step 4: Verify Redirect URI in Azure

For Option B the redirect URI `https://myinternalprivatewebsite.local/oauth2/idpresponse` should already be set from section 4.2 Step 1. If not, add it now.

### Step 5: Build and Upload React App

```bash
cd ..
./scripts/build.sh react-b
./scripts/build.sh upload-react myinternalprivatewebsite.local
```

### Step 6: Verify

From an EC2 instance inside the VPC, open a browser to `https://myinternalprivatewebsite.local`. The ALB immediately redirects you to Azure Entra ID login. After authentication, the CRUD app loads automatically — no "Login" button needed (the ALB handles everything).

---

## 7. Building and Uploading the React App

The React app is **shared** between both options. The `REACT_APP_AUTH_MODE` environment variable (set in `.env`) controls which auth flow runs at runtime.

| Build command | Auth mode | Notes |
|---|---|---|
| `./scripts/build.sh react-a` | `cognito` | Needs Cognito domain + client ID from terraform output |
| `./scripts/build.sh react-b` | `alb` | Only needs tenant ID |

After building:

```bash
# Upload to S3 (run from inside VPC or with VPC endpoint access)
aws s3 sync react-app/build/ s3://myinternalprivatewebsite.local/ --delete
```

---

## 8. Testing Guide

### 8.1 Prerequisites for Testing

Since this is an **internal** website, you must test from **inside the VPC**. Options:

1. **EC2 instance in the VPC** with a desktop environment (Amazon Linux + MATE)
2. **SSM Session Manager** with port forwarding:
   ```bash
   aws ssm start-session \
     --target i-0abc123def456 \
     --document-name AWS-StartPortForwardingSessionToRemoteHost \
     --parameters '{"host":["myinternalprivatewebsite.local"],"portNumber":["443"],"localPortNumber":["8443"]}'
   ```
   Then open `https://localhost:8443` in your local browser (accept self-signed cert warning)
3. **AWS Client VPN** or **Site-to-Site VPN** connected to the VPC

### 8.2 Testing Option A (OIDC + Cognito)

#### Test 1: Static Page Loads

```bash
# From inside VPC
curl -v -k -L https://myinternalprivatewebsite.local
# Expected: HTTP 301 redirect / → /index.html, then 200 with HTML content
```

#### Test 2: Cognito Redirect

Open browser to `https://myinternalprivatewebsite.local`. Click **"Login with Azure AD"**.

**Expected flow:**
1. Browser redirects to Cognito hosted UI: `https://pvt-website-auth.auth.us-east-1.amazoncognito.com/...`
2. Cognito immediately redirects to Azure: `https://login.microsoftonline.com/...`
3. You enter Azure credentials
4. Azure redirects back to Cognito (the `/oauth2/idpresponse` callback)
5. Cognito redirects back to `https://myinternalprivatewebsite.local/callback?code=...`
6. React app exchanges the code for tokens, shows the customer list

#### Test 3: CRUD Operations

After logging in:
1. Click **"+ Add Customer"** → fill form → click **Create** → row appears in table
2. Click **Edit** on any row → modify fields → click **Update** → table refreshes
3. Click **Delete** → confirm → row removed

#### Test 4: API Direct Call

```bash
# Get a valid access token first (from browser dev tools: Application → Session Storage → access_token)
TOKEN="eyJraWQ..."

curl -k -H "Authorization: Bearer $TOKEN" \
  https://myinternalprivatewebsite.local/api/customers

# Expected: JSON array of customers
```

#### Test 5: Unauthorized Access Rejected

```bash
curl -k https://myinternalprivatewebsite.local/api/customers
# Expected: 401 Unauthorized (no token)

curl -k -H "Authorization: Bearer invalid-token" \
  https://myinternalprivatewebsite.local/api/customers
# Expected: 401 Unauthorized (bad token)
```

---

### 8.3 Testing Option B (ALB Native OAuth)

#### Test 1: ALB Redirects to Azure Automatically

```bash
curl -v -k https://myinternalprivatewebsite.local/index.html
# Expected: HTTP 302 redirect to login.microsoftonline.com
#           (ALB's authenticate-oidc action triggers before forwarding)
```

#### Test 2: Full Login Flow

Open browser to `https://myinternalprivatewebsite.local`.

**Expected flow:**
1. ALB immediately redirects to `https://login.microsoftonline.com/...`
2. You enter Azure credentials
3. Azure redirects to `https://myinternalprivatewebsite.local/oauth2/idpresponse` (ALB callback)
4. ALB sets `AWSELBAuthSessionCookie` and serves the React app
5. React calls `/api/me` → gets user info → shows customer list

#### Test 3: CRUD Operations

Same as Option A Test 3 — the UI is identical.

#### Test 4: Session Cookie Verification

In browser dev tools → Application → Cookies → look for `AWSELBAuthSessionCookie-0`.
This is the encrypted session cookie managed by the ALB.

#### Test 5: API Without Session

```bash
curl -k https://myinternalprivatewebsite.local/api/customers
# Expected: HTTP 302 redirect to Azure login (no session cookie)
```

---

### 8.4 DynamoDB Verification

```bash
# Check data was written
aws dynamodb scan --table-name Customers --region us-east-1
```

---

## 9. Cleanup / Destroy

> ⚠️ **Destroy one option at a time.** If you deployed both, destroy them separately.

```bash
# Option A
cd option-a-oidc-cognito
terraform destroy    # type "yes"

# Option B
cd option-b-alb-oauth
terraform destroy    # type "yes"
```

**Post-destroy Azure cleanup:**
1. Go to **Azure Portal** → **Microsoft Entra ID** → **App registrations**
2. Find and delete the app registration(s) you created
3. Also check **Enterprise applications** and delete any related service principals

---

## 10. Module Reference

| Module | Resources Created | Used By |
|--------|-------------------|---------|
| `networking` | VPC, 2 public subnets, 2 private subnets, IGW, route tables | Both |
| `security-groups` | ALB SG, S3 VPCE SG, Lambda SG, optional API GW VPCE SG, optional Cognito VPCE SG | Both |
| `vpc-endpoints` | S3 Interface VPCE, DynamoDB Gateway VPCE, optional API GW VPCE, optional Cognito VPCE | Both |
| `nat-gateway` | EIP, NAT Gateway, private route to NAT | Both |
| `acm-certificate` | TLS private key, self-signed cert, ACM import | Both |
| `s3-private-website` | S3 bucket, versioning, encryption, public access block, bucket policy, index.html | Both |
| `dynamodb` | Customers table with PITR and encryption | Both |
| `lambda` | IAM role + policy, CloudWatch log groups, Lambda function(s) in VPC | Both |
| `cognito` | User Pool, domain, Entra ID OIDC IdP, App Client | Option A only |
| `api-gateway` | Private REST API, Cognito Authorizer, /customers resources, CORS, deployment, stage | Option A only |
| `alb` | Internal ALB, HTTPS listener, S3 TG, redirect rule, + option-specific TGs and rules | Both |
| `route53` | Private hosted zone, A-alias record | Both |

---

## 11. Troubleshooting

### "invalid_request" from Cognito during login (Option A)

- **Cause:** Redirect URI mismatch between Azure and Cognito
- **Fix:** Run `terraform output entra_redirect_uri` and ensure this exact value is in Azure → App registration → Authentication → Redirect URIs

### ALB returns 502 Bad Gateway

- **Cause:** Target group IPs are stale or health checks failing
- **Fix:**
  ```bash
  # Check target health
  aws elbv2 describe-target-health --target-group-arn <arn>
  ```
  If unhealthy, verify the VPC endpoint ENI IPs match the registered targets. A `terraform apply` will reconcile.

### CORS Errors in Browser Console

- **Cause:** `Access-Control-Allow-Origin` header mismatch
- **Fix:** Ensure Lambda environment variable `ALLOWED_ORIGIN` is exactly `https://myinternalprivatewebsite.local` (with `https://`, no trailing slash)

### Lambda Timeout / Cannot Reach DynamoDB

- **Cause:** Missing DynamoDB VPC Gateway Endpoint or wrong route table association
- **Fix:** Verify:
  ```bash
  aws ec2 describe-vpc-endpoints --filters "Name=service-name,Values=com.amazonaws.us-east-1.dynamodb"
  ```

### "Access Denied" from S3

- **Cause:** Bucket policy references wrong VPC Endpoint ID
- **Fix:** The Terraform module automatically uses the correct VPCE ID. Run `terraform apply` to reconcile.

### ALB OIDC Action Fails (Option B) — No Redirect

- **Cause:** ALB cannot reach `login.microsoftonline.com` for token exchange
- **Fix:** Verify NAT Gateway is working:
  ```bash
  # From EC2 in private subnet
  curl -v https://login.microsoftonline.com
  ```

### "Cannot read properties of null" in React

- **Cause:** `.env` file has placeholder values or was not created before `npm run build`
- **Fix:** Recreate `.env` with real values from `terraform output react_env_file_content`, rebuild, re-upload

---

## 12. Security Considerations

| Aspect | Implementation |
|--------|---------------|
| **Network isolation** | Internal ALB, private subnets, no public IPs on any resource |
| **S3 access** | Bucket policy restricts to VPC Endpoint ID only; all public access blocked |
| **API authorization** | Option A: Cognito JWT validation; Option B: ALB OIDC session |
| **Encryption at rest** | S3 SSE-AES256, DynamoDB SSE enabled |
| **Encryption in transit** | HTTPS everywhere (ALB → S3 via VPCE, ALB → API GW via VPCE) |
| **Secret management** | Terraform `sensitive = true` on all secrets; use `terraform.tfvars` (gitignored) |
| **Lambda VPC** | All functions run inside private subnets — no internet access except via NAT |
| **DynamoDB access** | Via VPC Gateway Endpoint — traffic never leaves AWS network |
| **Outbound internet** | NAT Gateway in public subnet, used only for Azure Entra ID token exchange |
| **Least privilege IAM** | Lambda role has only DynamoDB CRUD + CloudWatch Logs + VPC ENI permissions |

### Recommendations for Production

1. **Replace self-signed cert** with a private CA cert (AWS Private CA or your organization's CA)
2. **Enable WAF** on the ALB for additional request filtering
3. **Add CloudTrail** logging for DynamoDB and Cognito events
4. **Use Secrets Manager** to store `entra_client_secret` instead of tfvars
5. **Enable VPC Flow Logs** for network auditing
6. **Add DynamoDB auto-scaling** if you expect high traffic
7. **Set up CloudWatch Alarms** on Lambda errors and ALB 5xx rates
8. **Use Terraform remote state** (S3 + DynamoDB lock) for team workflows

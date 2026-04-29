<#
.SYNOPSIS
    Build script for AWS Private Website — Windows (PowerShell 5.1+)

.DESCRIPTION
    Prepares artefacts that Terraform references before 'terraform apply':
      - Zips each Lambda function source into deployment packages
      - Builds the React app with the correct .env for the chosen option
      - Uploads the React build to S3 (post-apply step)

.EXAMPLE
    .\scripts\build.ps1 lambda
    .\scripts\build.ps1 verify
    .\scripts\build.ps1 react-a
    .\scripts\build.ps1 react-b
    .\scripts\build.ps1 upload-react
    .\scripts\build.ps1 upload-react myinternalprivatewebsite.local
#>

param(
    [Parameter(Position=0)]
    [ValidateSet("lambda","verify","react-a","react-b","all-a","all-b","upload-react","help")]
    [string]$Command = "help",

    [Parameter(Position=1)]
    [string]$BucketName = "myinternalprivatewebsite.local"
)

$ErrorActionPreference = "Stop"

# ── Resolve paths ─────────────────────────────────────────────────────────
$ScriptDir   = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir     = Split-Path -Parent $ScriptDir
$CognitoDir  = Join-Path $RootDir "lambda-functions\customer-handler-cognito"
$AlbDir      = Join-Path $RootDir "lambda-functions\customer-handler-alb"
$TokenExchangeDir = Join-Path $RootDir "lambda-functions\token-exchange"
$ReactDir    = Join-Path $RootDir "react-app"

# ── Helpers ───────────────────────────────────────────────────────────────
function Write-OK   { param($Msg) Write-Host "  [OK] $Msg" -ForegroundColor Green }
function Write-WARN { param($Msg) Write-Host "  [!!] $Msg" -ForegroundColor Yellow }
function Write-FAIL { param($Msg) Write-Host "  [XX] $Msg" -ForegroundColor Red }

# ═══════════════════════════════════════════════════════════════════════════
# Create a zip from a single file using .NET (no external zip tool needed)
# ═══════════════════════════════════════════════════════════════════════════
function New-LambdaZip {
    param(
        [string]$SourceFile,
        [string]$ZipFile
    )

    if (-not (Test-Path $SourceFile)) {
        Write-FAIL "Source not found: $SourceFile"
        return $false
    }

    # Remove old zip
    if (Test-Path $ZipFile) { Remove-Item $ZipFile -Force }

    try {
        # Use .NET System.IO.Compression (available in PowerShell 5.1+ / .NET 4.5+)
        Add-Type -AssemblyName System.IO.Compression.FileSystem

        # Create zip in memory then write — ensures just the filename, no directory path
        $zip = [System.IO.Compression.ZipFile]::Open($ZipFile, 'Create')
        $entryName = [System.IO.Path]::GetFileName($SourceFile)
        [System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $SourceFile, $entryName, [System.IO.Compression.CompressionLevel]::Optimal
        ) | Out-Null
        $zip.Dispose()

        $size = (Get-Item $ZipFile).Length
        Write-OK "$([System.IO.Path]::GetFileName($ZipFile))  ($size bytes)"
        return $true
    }
    catch {
        Write-FAIL "Failed to create $ZipFile : $_"
        return $false
    }
}

# ═══════════════════════════════════════════════════════════════════════════
# Lambda zip builder
# ═══════════════════════════════════════════════════════════════════════════
function Build-Lambda {
    Write-Host ""
    Write-Host "---- Zipping Lambda functions ----" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Source directories:"
    Write-Host "    Option A : $CognitoDir"
    Write-Host "    Option B : $AlbDir"
    Write-Host ""

    $errors = 0

    # Option A: 4 individual functions
    Write-Host "  -- Option A (Cognito) -- 4 functions --"
    foreach ($fn in @("create", "read", "update", "delete")) {
        $src = Join-Path $CognitoDir "$fn.mjs"
        $dst = Join-Path $CognitoDir "$fn.zip"
        if (-not (New-LambdaZip -SourceFile $src -ZipFile $dst)) { $errors++ }
    }

    Write-Host ""

    # Option B: 1 unified handler
    Write-Host "  -- Option B (ALB) -- 1 unified function --"
    $src = Join-Path $AlbDir "index.mjs"
    $dst = Join-Path $AlbDir "handler.zip"
    if (-not (New-LambdaZip -SourceFile $src -ZipFile $dst)) { $errors++ }

    Write-Host ""

    # Token Exchange: 1 function
    Write-Host "  -- Token Exchange (Option A) -- 1 function --"
    $src = Join-Path $TokenExchangeDir "index.mjs"
    $dst = Join-Path $TokenExchangeDir "index.zip"
    if (-not (New-LambdaZip -SourceFile $src -ZipFile $dst)) { $errors++ }

    Write-Host ""

    if ($errors -gt 0) {
        Write-FAIL "$errors error(s) - see messages above."
        exit 1
    }

    Write-Host "All Lambda zip packages created successfully." -ForegroundColor Green
    Write-Host ""
    Write-Host "  Created files:"
    Get-ChildItem -Path "$RootDir\lambda-functions" -Recurse -Filter "*.zip" |
        ForEach-Object { Write-Host "    $($_.FullName)  ($($_.Length) bytes)" }
    Write-Host ""
    Write-Host "  Next steps:"
    Write-Host "    cd option-a-oidc-cognito   # or option-b-alb-oauth"
    Write-Host "    cp terraform.tfvars.example terraform.tfvars"
    Write-Host "    # fill in your Azure Entra ID values"
    Write-Host "    terraform init"
    Write-Host "    terraform apply"
    Write-Host ""
}

# ═══════════════════════════════════════════════════════════════════════════
# Verify zips exist
# ═══════════════════════════════════════════════════════════════════════════
function Test-Zips {
    Write-Host ""
    Write-Host "---- Verifying Lambda zip packages ----" -ForegroundColor Cyan
    $missing = 0

    $expected = @(
        (Join-Path $CognitoDir "create.zip"),
        (Join-Path $CognitoDir "read.zip"),
        (Join-Path $CognitoDir "update.zip"),
        (Join-Path $CognitoDir "delete.zip"),
        (Join-Path $AlbDir     "handler.zip")
    )

    foreach ($f in $expected) {
        if (Test-Path $f) {
            $size = (Get-Item $f).Length
            if ($size -gt 0) {
                Write-OK "$([System.IO.Path]::GetFileName($f))  ($size bytes)"
            } else {
                Write-FAIL "EMPTY: $f (0 bytes - re-run '.\scripts\build.ps1 lambda')"
                $missing++
            }
        } else {
            Write-FAIL "MISSING: $f"
            $missing++
        }
    }

    Write-Host ""
    if ($missing -gt 0) {
        Write-FAIL "$missing zip(s) missing or empty."
        Write-Host "  Run:  .\scripts\build.ps1 lambda"
        exit 1
    } else {
        Write-Host "All 5 zips present and non-empty - ready for terraform apply." -ForegroundColor Green
    }
}

# ═══════════════════════════════════════════════════════════════════════════
# React build
# ═══════════════════════════════════════════════════════════════════════════
function Build-React {
    param([string]$Option = "a")

    Write-Host ""
    Write-Host "---- Building React app (Option $($Option.ToUpper())) ----" -ForegroundColor Cyan

    # Check node/npm
    foreach ($cmd in @("node", "npm")) {
        if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
            Write-FAIL "$cmd is required. Install Node.js >= 18 from https://nodejs.org"
            exit 1
        }
    }

    $envFile = Join-Path $ReactDir ".env"

    if ($Option -eq "a") {
        $tfDir = Join-Path $RootDir "option-a-oidc-cognito"
        $cognitoDomain   = "PLACEHOLDER.auth.us-east-1.amazoncognito.com"
        $clientId        = "PLACEHOLDER"
        $tenantId        = "PLACEHOLDER"
        $apiGwVpceDns    = "PLACEHOLDER.execute-api.us-east-1.vpce.amazonaws.com"

        if (Test-Path (Join-Path $tfDir ".terraform")) {
            Write-Host "  Reading Terraform outputs..."
            
            $output = & terraform -chdir="$tfDir" output -json 2>$null
            if ($output) {
                $outputs = $output | ConvertFrom-Json
                $cognitoDomain   = $outputs.cognito_domain.value 2>$null
                $clientId        = $outputs.cognito_app_client_id.value 2>$null
                $tenantId        = $outputs.entra_tenant_id.value 2>$null
                $apiGwVpceDns    = $outputs.api_gateway_vpce_dns.value 2>$null
                
                if ($cognitoDomain) { Write-OK "cognito_domain: $cognitoDomain" }
                else { Write-WARN "cognito_domain output not found - check terraform apply" }
                if ($clientId) { Write-OK "cognito_app_client_id: $clientId" }
                else { Write-WARN "cognito_app_client_id output not found - check terraform apply" }
                if ($tenantId) { Write-OK "entra_tenant_id: $tenantId" }
                else { Write-WARN "entra_tenant_id output not found - add it to outputs.tf" }
                if ($apiGwVpceDns) { Write-OK "api_gateway_vpce_dns: $apiGwVpceDns" }
                else { Write-WARN "api_gateway_vpce_dns output not found - using ALB fallback" }
            } else {
                Write-WARN "Could not read Terraform outputs - check terraform state"
                Write-WARN "Rebuild after fixing terraform"
            }
        } else {
            Write-WARN "Terraform not initialised in $tfDir - using placeholders"
            Write-WARN "Rebuild after 'terraform apply'"
        }

        @"
REACT_APP_AUTH_MODE=cognito
REACT_APP_COGNITO_DOMAIN=$cognitoDomain
REACT_APP_COGNITO_CLIENT_ID=$clientId
REACT_APP_COGNITO_REDIRECT_URI=https://myinternalprivatewebsite.local/callback
REACT_APP_COGNITO_LOGOUT_URI=https://myinternalprivatewebsite.local/logout
REACT_APP_API_BASE_URL=https://$apiGwVpceDns/prod
REACT_APP_ENTRA_TENANT_ID=$tenantId
"@ | Set-Content $envFile -Encoding UTF8

    } elseif ($Option -eq "b") {
        $tfDir    = Join-Path $RootDir "option-b-alb-oauth"
        $tenantId = "PLACEHOLDER"

        if (Test-Path (Join-Path $tfDir ".terraform")) {
            Write-Host "  Reading Terraform outputs..."
            $output = & terraform -chdir="$tfDir" output -json 2>$null
            if ($output) {
                $outputs = $output | ConvertFrom-Json
                $tenantId = $outputs.entra_tenant_id.value 2>$null
                
                if ($tenantId) { Write-OK "entra_tenant_id: $tenantId" }
                else { Write-WARN "entra_tenant_id output not found - check outputs.tf" }
            } else {
                Write-WARN "Could not read Terraform outputs - check terraform state"
            }
        } else {
            Write-WARN "Terraform not initialised in $tfDir - using placeholders"
        }

        @"
REACT_APP_AUTH_MODE=alb
REACT_APP_API_BASE_URL=/api
REACT_APP_ENTRA_TENANT_ID=$tenantId
"@ | Set-Content $envFile -Encoding UTF8

    } else {
        Write-FAIL "Unknown option: $Option (use 'a' or 'b')"
        exit 1
    }

    Write-Host ""
    Write-Host "  .env written ($envFile):"
    Get-Content $envFile | ForEach-Object { Write-Host "    $_" }
    Write-Host ""

    Write-Host "  Running: npm ci ..."
    Push-Location $ReactDir
    & npm ci --silent
    Write-Host "  Running: npm run build ..."
    & npm run build
    Pop-Location

    Write-Host ""
    Write-OK "React build complete -> react-app\build\"
    Write-Host "  Next step: .\scripts\build.ps1 upload-react $BucketName"
    Write-Host ""
}

# ═══════════════════════════════════════════════════════════════════════════
# Upload React to S3
# ═══════════════════════════════════════════════════════════════════════════
function Upload-React {
    param([string]$Bucket = "myinternalprivatewebsite.local")

    if (-not (Get-Command aws -ErrorAction SilentlyContinue)) {
        Write-FAIL "aws CLI is required. Install from https://aws.amazon.com/cli/"
        exit 1
    }

    $buildDir = Join-Path $ReactDir "build"
    if (-not (Test-Path $buildDir)) {
        Write-FAIL "react-app\build\ does not exist."
        Write-Host "  Run '.\scripts\build.ps1 react-a' or 'react-b' first."
        exit 1
    }

    Write-Host "---- Uploading React build to s3://$Bucket ----" -ForegroundColor Cyan
    & aws s3 sync $buildDir "s3://$Bucket/" --delete
    Write-OK "Upload complete -> s3://$Bucket/"
    Write-Host ""
}

# ═══════════════════════════════════════════════════════════════════════════
# Help
# ═══════════════════════════════════════════════════════════════════════════
function Show-Help {
    Write-Host ""
    Write-Host "Usage: .\scripts\build.ps1 <command>" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Commands:"
    Write-Host "  lambda         Zip all Lambda function source files into .zip packages"
    Write-Host "  verify         Check that all required .zip files exist and are non-empty"
    Write-Host "  react-a        Build React app configured for Option A (OIDC + Cognito)"
    Write-Host "  react-b        Build React app configured for Option B (ALB native OAuth)"
    Write-Host "  all-a          Run 'lambda' then 'react-a'"
    Write-Host "  all-b          Run 'lambda' then 'react-b'"
    Write-Host "  upload-react   aws s3 sync react-app\build\ to S3 bucket"
    Write-Host ""
    Write-Host "Typical workflow (Option A):" -ForegroundColor Yellow
    Write-Host "  1.  .\scripts\build.ps1 lambda"
    Write-Host "  2.  .\scripts\build.ps1 verify"
    Write-Host "  3.  cd option-a-oidc-cognito"
    Write-Host "  4.  cp terraform.tfvars.example terraform.tfvars   # fill in Azure values"
    Write-Host "  5.  terraform init; terraform apply"
    Write-Host "  6.  cd .."
    Write-Host "  7.  .\scripts\build.ps1 react-a"
    Write-Host "  8.  .\scripts\build.ps1 upload-react myinternalprivatewebsite.local"
    Write-Host ""
}

# ═══════════════════════════════════════════════════════════════════════════
# Dispatcher
# ═══════════════════════════════════════════════════════════════════════════
switch ($Command) {
    "lambda"       { Build-Lambda }
    "verify"       { Test-Zips }
    "react-a"      { Build-React -Option "a" }
    "react-b"      { Build-React -Option "b" }
    "all-a"        { Build-Lambda; Build-React -Option "a" }
    "all-b"        { Build-Lambda; Build-React -Option "b" }
    "upload-react" { Upload-React -Bucket $BucketName }
    default        { Show-Help }
}

# Internal HTTPS Static Website: ALB + S3 + PrivateLink

This document provides a comprehensive, step-by-step guide to the architecture we established for hosting an internal static website on AWS using an **Application Load Balancer (ALB)**, **Amazon S3**, and **AWS PrivateLink**.

---

## 1. Architecture Overview
- **Isolation:** Content is hosted in a private S3 bucket with "Block all public access" enabled.
- **Traffic Path:** Traffic remains entirely within the AWS network using an **S3 Interface Endpoint** (PrivateLink).
- **Security:** HTTPS is terminated at an internal ALB using a self-signed certificate.
- **DNS:** A Route 53 Private Hosted Zone maps the internal domain to the ALB's private IP addresses.

---

## 2. Infrastructure Setup

### Step A: Amazon S3 Bucket
1.  **Create Bucket:** Name it exactly as your domain (e.g., `myinternalwebsite.local`).
2.  **Permissions:** Keep "Block all public access" **Enabled**.
3.  **Content:** Upload your `index.html` file. 
    - *Note: Ensure the file is not empty (size > 0 bytes).*
4.  **Static Hosting:** Do **NOT** enable "Static website hosting" in S3 properties.

### Step B: S3 Interface Endpoint (PrivateLink)
1.  **Create Endpoint:** Go to **VPC > Endpoints > Create Endpoint**.
2.  **Service Name:** Select `com.amazonaws.[region].s3`.
3.  **Type:** Choose **Interface**.
4.  **Private DNS:** Set to **Yes** (Enable Private DNS name).
5.  **IP Addresses:** Note the **Private IP addresses** assigned to the endpoint in each subnet (e.g., `172.31.x.x`).

### Step C: SSL Certificate (ACM)
1.  **Generate Cert:** Use OpenSSL to create a self-signed certificate:
    ```bash
    openssl req -x509 -newkey rsa:4096 -keyout key.pem -out cert.pem -sha256 -days 365 -nodes -subj "//CN=myinternalwebsite.local"
    ```
2.  **Import to ACM:**
    - Go to **AWS Certificate Manager** > **Import a certificate**.
    - Paste `cert.pem` into **Certificate body**.
    - Paste `key.pem` into **Certificate private key**.

### Step D: Target Group (TG1)
1.  **Target Type:** Choose **IP addresses**.
2.  **Protocol:** **HTTPS** (Port 443).
3.  **Registered Targets:** Add the **Private IPs** noted from the S3 Interface Endpoint.
4.  **Health Checks:**
    - **Protocol:** HTTPS.
    - **Success codes:** **200-499** (Required because S3 returns 403/400 to generic root pings from the ALB).

### Step E: Internal ALB
1.  **Scheme:** Select **Internal**.
2.  **Listener:** Add **HTTPS:443** using the imported ACM certificate.
3.  **Rules:**
    - **Priority 10:** If Path is `/` -> **Redirect** to `https://#{host}:443/index.html` (Status: 301).
    - **Default Action:** **Forward** to `TG1`.

### Step F: Route 53 Private DNS
1.  **Create Hosted Zone:** Private Hosted Zone for `myinternalwebsite.local`.
2.  **Associate VPC:** Link it to the VPC containing the ALB.
3.  **Record:** Create an **A-Alias** record pointing to the Internal ALB.

---

## 3. Security Group & Policy Matrix

### Security Group Rules
| Resource | Inbound | Outbound |
| :--- | :--- | :--- |
| **ALB SG** | HTTPS (443) from VPC CIDR | HTTPS (443) to S3 VPCE SG |
| **S3 VPCE SG** | HTTPS (443) from ALB SG | Allow All (to reach S3) |

### S3 Bucket Policy
Update the bucket policy to allow access only via your specific VPC Endpoint ID:
```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "Access-to-specific-VPCE-only",
            "Effect": "Allow",
            "Principal": "*",
            "Action": "s3:GetObject",
            "Resource": "arn:aws:s3:::myinternalwebsite.local/*",
            "Condition": {
                "StringEquals": {
                    "aws:SourceVpce": "vpce-07196347bb7bc8bdd"
                }
            }
        }
    ]
}

Testing:

curl -v -k -L [https://myinternalwebsite.local](https://myinternalwebsite.local)
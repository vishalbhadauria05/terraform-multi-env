# Terraform Multi-Environment Web Infrastructure

A college DevOps practical project demonstrating how a single Terraform codebase can manage multiple isolated environments (Dev, Staging, Prod) on AWS using workspaces, variables, and data sources — without duplicating any infrastructure code.

---

## Table of Contents

- [What This Project Does](#what-this-project-does)
- [Architecture](#architecture)
- [Project File Structure](#project-file-structure)
- [AWS Resources Created](#aws-resources-created)
- [Environment Configurations](#environment-configurations)
- [Key Terraform Concepts Used](#key-terraform-concepts-used)
- [How to Deploy](#how-to-deploy)
- [Verification Commands](#verification-commands)
- [Cleanup](#cleanup)
- [Security Notes](#security-notes)

---

## What This Project Does

Most teams manage Dev, Staging, and Prod environments with three separate copies of infrastructure code. This leads to drift — a bug fix in Dev gets forgotten in Prod, or Staging ends up with different subnet ranges than expected.

This project solves that by writing the infrastructure **once** and letting two things control environment differences:

- **Terraform Workspaces** — each workspace keeps its own separate state file, so Dev and Prod never interfere with each other even though they run from the same code.
- **Variable files (`.tfvars`)** — each environment gets its own values file (instance count, CIDR ranges, disk size, monitoring flags).

The result is three fully independent AWS environments deployed from one codebase.

---

## Architecture

```
                        ┌─────────────────────────────────────────────────────────┐
                        │                   AWS Account (ap-south-1)              │
                        └──────────────────┬──────────────┬───────────────────────┘
                                           │              │
               ┌───────────────────────────┼──────────────┼──────────────────────────┐
               │                           │              │                          │
    ┌──────────▼──────────┐   ┌────────────▼────────┐   ┌▼─────────────────────────┐│
    │    DEV Workspace    │   │  STAGING Workspace  │   │    PROD Workspace         ││
    │  10.10.0.0/16 VPC   │   │  10.20.0.0/16 VPC   │   │  10.30.0.0/16 VPC        ││
    │                     │   │                     │   │                           ││
    │  ┌───────────────┐  │   │  ┌───────────────┐  │   │  ┌─────────────────────┐ ││
    │  │ Internet GW   │  │   │  │ Internet GW   │  │   │  │   Internet GW       │ ││
    │  └──────┬────────┘  │   │  └──────┬────────┘  │   │  └──────────┬──────────┘ ││
    │         │           │   │         │           │   │             │             ││
    │  ┌──────▼────────┐  │   │  ┌──────▼────────┐  │   │  ┌─────────▼──────────┐  ││
    │  │ Route Table   │  │   │  │ Route Table   │  │   │  │   Route Table      │  ││
    │  └──────┬────────┘  │   │  └──────┬────────┘  │   │  └─────────┬──────────┘  ││
    │         │           │   │         │           │   │             │             ││
    │  ┌──────┴────────┐  │   │  ┌──────┴────────┐  │   │  ┌─────────┴──────────┐  ││
    │  │               │  │   │  │               │  │   │  │                    │  ││
    │  ▼    AZ-1       ▼  │   │  ▼    AZ-1       ▼  │   │  ▼   AZ-1            ▼  ││
    │ Sub-1          Sub-2│   │ Sub-1          Sub-2│   │ Sub-1              Sub-2 ││
    │10.10.1.0/24        │   │10.20.1.0/24        │   │10.30.1.0/24              ││
    │         10.10.2.0  │   │         10.20.2.0  │   │          10.30.2.0       ││
    │                     │   │                     │   │                          ││
    │  ┌───────────────┐  │   │  ┌─────────────┐   │   │  ┌─────────────────────┐ ││
    │  │  Security Grp │  │   │  │ Security Grp│   │   │  │   Security Group    │ ││
    │  │  HTTP:80 ✓    │  │   │  │  HTTP:80 ✓  │   │   │  │   HTTP:80 ✓        │ ││
    │  │  SSH:22 ✓     │  │   │  │  SSH:22 ✓   │   │   │  │   SSH:22 ✓         │ ││
    │  └───────┬───────┘  │   │  └──────┬──────┘   │   │  └──────────┬──────────┘ ││
    │          │           │   │         │            │   │            │             ││
    │   ┌──────▼──────┐   │   │  ┌──────▼──────┐    │   │  ┌─────────▼───────────┐ ││
    │   │  EC2 x 1    │   │   │  │  EC2 x 2    │    │   │  │     EC2 x 3         │ ││
    │   │  t3.micro   │   │   │  │  t3.small   │    │   │  │     t3.small        │ ││
    │   │  8 GB disk  │   │   │  │  12 GB disk │    │   │  │     20 GB disk      │ ││
    │   │  Monitoring │   │   │  │  Monitoring │    │   │  │  Monitoring: ON     │ ││
    │   │  OFF        │   │   │  │  OFF        │    │   │  │  (Detailed)         │ ││
    │   └─────────────┘   │   │  └─────────────┘    │   │  └─────────────────────┘ ││
    └─────────────────────┘   └─────────────────────┘   └──────────────────────────┘│
                                                                                     │
                           Internet → IGW → Route Table → Subnet → EC2
```

**Traffic flow for a user visiting the web server:**

```
  Browser (Internet)
        │
        ▼
  Internet Gateway         ← entry point into the VPC
        │
        ▼
  Public Route Table       ← routes 0.0.0.0/0 to the IGW
        │
        ▼
  Public Subnet            ← where the EC2 lives (has public IP)
        │
        ▼
  Security Group           ← firewall: allows port 80 (HTTP), port 22 (SSH)
        │
        ▼
  EC2 Instance             ← Apache web server running on Amazon Linux 2023
```

---

## Project File Structure

```
terraform-multi-env/
│
├── terraform.tf              # Terraform version + AWS provider config
├── variables.tf              # All 12 input variable definitions with validation
├── main.tf                   # All infrastructure resources + data sources
├── outputs.tf                # Outputs shown after apply (IPs, IDs, URLs)
│
├── terraform.tfvars.dev      # Dev environment values
├── terraform.tfvars.staging  # Staging environment values
├── terraform.tfvars.prod     # Prod environment values
│
└── README.md
```

There are no modules, no nested directories, no remote backends. Every resource lives in `main.tf` and can be read top-to-bottom in one file.

---

## AWS Resources Created

Per environment, Terraform creates:

| Resource | Name Pattern | Purpose |
|---|---|---|
| VPC | `{project}-{env}-vpc` | Isolated virtual network |
| Internet Gateway | `{project}-{env}-igw` | Connects VPC to internet |
| Public Subnet (x2) | `{project}-{env}-public-subnet-1/2` | Where EC2 instances live |
| Route Table | `{project}-{env}-public-rt` | Routes internet traffic via IGW |
| Route Table Association (x2) | — | Links subnets to the route table |
| Security Group | `{project}-{env}-web-sg` | Firewall: allows HTTP + SSH |
| EC2 Instance(s) | `{project}-{env}-web-1/2/3` | Web servers running Apache |

**Total across all 3 environments: 6 EC2 instances, 3 VPCs, 3 IGWs, 6 subnets, 3 route tables, 3 security groups.**

---

## Environment Configurations

### Dev — for development and testing

| Setting | Value |
|---|---|
| Workspace | `dev` |
| VPC CIDR | `10.10.0.0/16` |
| Subnets | `10.10.1.0/24`, `10.10.2.0/24` |
| Instance type | `t3.micro` |
| Instance count | `1` |
| Root disk | `8 GB` |
| Detailed monitoring | `false` |
| Team tag | `Dev-Team` |
| Cost center | `CC-DEV` |

**Why Dev is cheaper:** Smallest instance type (`t3.micro`), only 1 instance, minimal disk, no paid monitoring. Suitable for a single developer running quick tests.

---

### Staging — pre-production validation

| Setting | Value |
|---|---|
| Workspace | `staging` |
| VPC CIDR | `10.20.0.0/16` |
| Subnets | `10.20.1.0/24`, `10.20.2.0/24` |
| Instance type | `t3.small` |
| Instance count | `2` |
| Root disk | `12 GB` |
| Detailed monitoring | `false` |
| Team tag | `QA-Team` |
| Cost center | `CC-STG` |

**Purpose:** Mirrors Prod closely enough to catch integration issues before they reach live users, without the full Prod cost.

---

### Prod — production

| Setting | Value |
|---|---|
| Workspace | `prod` |
| VPC CIDR | `10.30.0.0/16` |
| Subnets | `10.30.1.0/24`, `10.30.2.0/24` |
| Instance type | `t3.small` |
| Instance count | `3` |
| Root disk | `20 GB` |
| Detailed monitoring | `true` |
| Team tag | `Ops-Team` |
| Cost center | `CC-PROD` |

**Why Prod is more powerful:** Three instances spread across two AZs means the application continues running if one AZ has an outage. Larger disk handles logs and data growth. Detailed monitoring gives per-minute CloudWatch metrics for faster incident detection.

---

## Key Terraform Concepts Used

### Workspaces

A Terraform workspace is a separate state context. The same code can be run in different workspaces and Terraform will treat each as a completely independent environment with its own state file stored at:

```
terraform.tfstate.d/
├── dev/terraform.tfstate
├── staging/terraform.tfstate
└── prod/terraform.tfstate
```

Switching workspace does **not** automatically pick a different `.tfvars` file. You always have to pass `-var-file` explicitly.

### Variables and tfvars files

Variables in `variables.tf` define what inputs the configuration accepts (type, description, validation). The `.tfvars` files supply the actual values for each environment.

```
variables.tf         → defines the "slots"
terraform.tfvars.dev → fills those slots with Dev values
```

### Data Sources

Data sources read information from AWS instead of hardcoding it:

```hcl
data "aws_ami" "amazon_linux" { ... }        # latest Amazon Linux 2023 AMI
data "aws_availability_zones" "available" {} # AZs available in the region
data "aws_caller_identity" "current" {}      # AWS Account ID
data "aws_region" "current" {}               # current region name
data "aws_partition" "current" {}            # aws / aws-cn / aws-us-gov
```

This means the code works in any AWS region without changing a single line.

### Workspace Safeguard

A `terraform_data` precondition block checks that `terraform.workspace == var.environment` before any resource is created. If you select the `dev` workspace but pass `terraform.tfvars.prod` by mistake, Terraform will error out immediately with a clear message rather than silently deploying Prod config into Dev state.

### Instance Distribution Across AZs

For environments with multiple EC2 instances, each instance is placed in a subnet using:

```hcl
subnet_id = aws_subnet.public[count.index % length(aws_subnet.public)].id
```

This distributes instances across subnets (and therefore AZs) in a round-robin fashion.

---

## How to Deploy

### Prerequisites

- Terraform >= 1.6 installed
- AWS CLI configured (`aws configure`)
- An AWS account with EC2/VPC permissions

### Step 1 — Initialize

```bash
cd terraform-multi-env
terraform init
```

### Step 2 — Create Workspaces

```bash
terraform workspace new dev
terraform workspace new staging
terraform workspace new prod

# Verify
terraform workspace list
```

### Step 3 — Deploy Dev

```bash
terraform workspace select dev
terraform plan -var-file="terraform.tfvars.dev"
terraform apply -var-file="terraform.tfvars.dev"
```

### Step 4 — Deploy Staging

```bash
terraform workspace select staging
terraform plan -var-file="terraform.tfvars.staging"
terraform apply -var-file="terraform.tfvars.staging"
```

### Step 5 — Deploy Prod

```bash
terraform workspace select prod
terraform plan -var-file="terraform.tfvars.prod"
terraform apply -var-file="terraform.tfvars.prod"
```

After each apply, Terraform prints outputs including the EC2 public IPs and web URLs. You can open those URLs directly in a browser to see the Apache page showing the environment name, instance ID, and availability zone.

---

## Verification Commands

```bash
# Check active workspace
terraform workspace list

# Validate configuration syntax
terraform validate

# Check formatting
terraform fmt -check

# Count data blocks in main.tf (should return 5)
grep -c "^data " main.tf

# View current state outputs (while in the right workspace)
terraform workspace select dev
terraform output -var-file="terraform.tfvars.dev"
```

---

## Cleanup

Always make sure you are in the correct workspace before destroying. Destroying the wrong workspace would remove the wrong environment.

```bash
# Destroy Dev
terraform workspace select dev
terraform destroy -var-file="terraform.tfvars.dev"

# Destroy Staging
terraform workspace select staging
terraform destroy -var-file="terraform.tfvars.staging"

# Destroy Prod
terraform workspace select prod
terraform destroy -var-file="terraform.tfvars.prod"
```

---

## Security Notes

- **SSH access** is currently open to `0.0.0.0/0` in the tfvars files. This is intentional for a classroom demo. In a real deployment, replace this with a specific trusted IP or use AWS Systems Manager Session Manager instead of SSH entirely.
- **No credentials are stored in the code.** Terraform reads AWS credentials from the local environment (`~/.aws/credentials` or environment variables). Never paste access keys into `.tf` files.
- **State files are local.** In a team setup you would use an S3 backend with DynamoDB locking to share state safely. For a single-user project, local state is fine.
- **This is a single AWS account project.** Production-grade multi-environment setups typically use separate AWS accounts per environment (via AWS Organizations) for a hard blast-radius boundary. Workspaces give logical isolation, not account-level isolation.

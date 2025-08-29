# terraform-ansible-auto

Fully automated setup using **Terraform** (VPC, SGs, 2 EC2s, keypair) + **Ansible** (run from a controller EC2) to deploy a React app via **Nginx** on an app (worker) node.

---

##  What It Does

- Creates a VPC with:
  - 2 public subnets
  - Internet gateway & routing
- Security groups for controller and app EC2s
- Generates an SSH keypair (`keys/<project>.pem`)
- Launches **2 Ubuntu 22.04 instances**:
  - **Controller**: Installs Ansible, adds swap (2GB), and runs playbooks
  - **App Node**: Configured via Ansible to:
    - Install Docker, Node.js, and Nginx
    - Clone your React app repo
    - Build & serve app via Nginx
- Uses **S3 backend** (provide a `backend.hcl` file)

---

##  Prerequisites

### 1.  Create an IAM User for Terraform

> This user will be used to authenticate Terraform via AWS CLI.

**Steps:**

1. Go to AWS Console > **IAM > Users**
2. Click **Create User**
3. Set username: `tf-user`
4. Click **Next**
5. **Attach policies directly**:
   -  `AmazonVPCFullAccess`
   -  `AmazonS3FullAccess`
   -  `AmazonEC2FullAccess`
   -  `AmazonDynamoDBFullAccess`
   -  `CloudWatchFullAccess`
6. Click **Next > Create User**
7. Go to: **IAM > Users > tf-user > Security Credentials**
8. Click **Create access key**
   - Use case: **Command Line Interface (CLI)**
   - Confirm:  _I understand the above recommendation..._
   - Add tag: `Description: tf-user`
   - Click **Create access key**
9. Copy the **Access key ID** and **Secret access key**, or download the `.csv` file.

*  **IAM-user**
![iam-user-permissions](/snap/iam-user-permissions.png)
---

### 2.  Install Terraform

```bash
sudo apt-get update && sudo apt-get install -y gnupg software-properties-common

wget -O- https://apt.releases.hashicorp.com/gpg | \
gpg --dearmor | \
sudo tee /usr/share/keyrings/hashicorp-archive-keyring.gpg > /dev/null

echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/hashicorp-archive-keyring.gpg] \
https://apt.releases.hashicorp.com \
$(grep -oP '(?<=UBUNTU_CODENAME=).*' /etc/os-release || lsb_release -cs) main" | \
sudo tee /etc/apt/sources.list.d/hashicorp.list

sudo apt update
sudo apt-get -y install terraform

terraform --version
````

---

### 3.  Install AWS CLI

```bash
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
sudo ./aws/install

aws --version
```

---

### 4.  Configure AWS CLI with the IAM User

```bash
aws configure --profile tf-user
```

Provide:

* Access key ID
* Secret access key
* Default region (e.g., `ap-south-1`)
* Output format (e.g., `json`)

Check your setup:

```bash
aws configure list-profiles
aws configure list --profile tf-user
```

>  Also ensure the `terraform.tfvars` or `provider` block uses this profile if required.

*  **AWS-CLI Terraform Installation & Configuration**
![aws-tf-install-configure](/snap/aws-tf-install-config.png)
---

### 5. Create S3 Bucket & DynamoDB Table for Terraform Backend

```bash
# Create S3 bucket
aws s3api create-bucket \
  --bucket YOUR_S3_BUCKET \
  --region ap-south-1 \
  --create-bucket-configuration LocationConstraint=ap-south-1

# Enable versioning
aws s3api put-bucket-versioning \
  --bucket YOUR_S3_BUCKET \
  --versioning-configuration Status=Enabled

# Create DynamoDB table
aws dynamodb create-table \
  --table-name YOUR_LOCK_TABLE \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --provisioned-throughput ReadCapacityUnits=1,WriteCapacityUnits=1 \
  --region ap-south-1
```
*  **s3 bucket backend**
![s3-backend](/snap/s3-backend.png)
---

### NOTE: ⚠️ Make sure update variables.tf, terraform.tfvars, and  provider.tf before running.

##  Quick Start

```bash
cd terraform-ansible-auto

# 1) Create backend.hcl
cat > backend.hcl <<'HCL'
bucket         = "YOUR_S3_BUCKET"
key            = "terraform-ansible-auto/terraform.tfstate"
region         = "ap-south-1"
dynamodb_table = "YOUR_LOCK_TABLE"
HCL

# 2) Initialize Terraform
terraform init -backend-config=backend.hcl

# 3) Format, validate, and review the plan
terraform fmt
terraform validate
terraform plan

# 4) Apply configuration (provisions infra + runs Ansible)
terraform apply -auto-approve

# 5) Get public IP of the app node
terraform output app_public_ip
```
*  **Terrafrom output**
![tf-output](/snap/tf-output.png)

Visit your deployed app at:

```
http://<app_public_ip>
```
*  **application snap**
![app](/snap/app.png)
---

## Outputs snap

*  **VPC**
![](/snap/vpc.png)
*  **EC2**
![](/snap/ec2.png)
*  **Tools install config**
![](/snap/tool-install-config.png)
*  **application directroy & nginx configuaration**
![](/snap/appDir-nginx.png)


##  Notes

* Restrict `allowed_ssh_cidr` in variables to your local IP or network.
* The controller instance stores the SSH key at `/home/ubuntu/deploy_key.pem` to SSH into the app node.
* To re-run only the Ansible setup without destroying infrastructure:

```bash
terraform taint null_resource.bootstrap_controller
terraform apply
```

---

Happy Automating! 🚀


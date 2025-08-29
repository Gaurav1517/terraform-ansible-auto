module "vpc" {
  source              = "./modules/vpc"
  project_name        = var.project_name
  vpc_cidr            = var.vpc_cidr
  azs                 = var.azs
  public_subnet_cidrs = var.public_subnet_cidrs
}

module "sg" {
  source           = "./modules/sg"
  project_name     = var.project_name
  vpc_id           = module.vpc.vpc_id
  allowed_ssh_cidr = var.allowed_ssh_cidr
}

module "keypair" {
  source       = "./modules/keypair"
  project_name = var.project_name
}

module "ec2" {
  source                   = "./modules/ec2"
  project_name             = var.project_name
  public_subnet_ids        = module.vpc.public_subnet_ids
  controller_sg_id         = module.sg.controller_sg_id
  app_sg_id                = module.sg.app_sg_id
  key_name                 = module.keypair.key_name
  controller_instance_type = var.controller_instance_type
  app_instance_type        = var.app_instance_type
  root_volume_size_gb      = var.root_volume_size_gb
}

# -----------------------------
# Bootstrap controller with Ansible + swap, then run playbooks on APP node
# -----------------------------

# Render playbooks / templates with Terraform and upload them
locals {
  ansible_inventory = <<-EOT
    [app]
    ${module.ec2.app_private_ip} ansible_user=ubuntu ansible_ssh_private_key_file=/home/ubuntu/deploy_key.pem

  EOT

  install_docker_play = <<-EOT
  ---
  - name: Install Docker CE
    hosts: app
    become: yes
    tasks:
      - name: Update apt cache
        apt:
          update_cache: yes

      - name: Install prerequisites
        apt:
          name:
            - ca-certificates
            - curl
            - gnupg
            - lsb-release
          state: present

      - name: Add Docker GPG key
        apt_key:
          url: https://download.docker.com/linux/ubuntu/gpg
          state: present

      - name: Add Docker repository
        apt_repository:
          repo: "deb [arch=amd64] https://download.docker.com/linux/ubuntu {{ ansible_distribution_release }} stable"
          state: present
          filename: docker

      - name: Install Docker engine
        apt:
          name:
            - docker-ce
            - docker-ce-cli
            - containerd.io
          state: present
          update_cache: yes

      - name: Ensure docker service is enabled and started
        service:
          name: docker
          state: started
          enabled: yes

      - name: Add ubuntu user to docker group
        user:
          name: ubuntu
          groups: docker
          append: yes
  EOT


  deploy_react_play = <<-EOT
---
- name: Install Node, Nginx, clone repo, build and serve React
  hosts: app
  become: yes
  vars:
    swap_file: /swapfile
    swap_size: 2G
    repo_url: "${var.repo_url}"
    repo_branch: "${var.repo_branch}"
    server_name: "${var.domain_name != "" ? var.domain_name : "_"}"

  tasks:
    - name: Update apt cache
      apt:
        update_cache: yes

    ###### SWAP SETUP ######
    - name: Ensure swap file exists
      command: fallocate -l {{ swap_size }} {{ swap_file }}
      args:
        creates: "{{ swap_file }}"

    - name: Set correct permissions for swap file
      file:
        path: "{{ swap_file }}"
        owner: root
        group: root
        mode: '0600'

    - name: Check if swap file is already active
      shell: swapon --show=NAME --noheadings | grep -w {{ swap_file }}
      register: swap_active
      changed_when: false
      failed_when: false

    - name: Set up swap space if not active
      command: mkswap {{ swap_file }}
      when: swap_active.rc != 0

    - name: Enable swap file if not active
      command: swapon {{ swap_file }}
      when: swap_active.rc != 0

    - name: Ensure swap is persistent in /etc/fstab
      lineinfile:
        path: /etc/fstab
        line: "{{ swap_file }} none swap sw 0 0"
        state: present

    - name: Install prerequisites
      apt:
        name:
          - curl
          - git
          - gnupg
          - build-essential     # Needed for node-gyp
          - python3             # Sometimes needed for node build
        state: present

    - name: Add NodeSource 20.x repo
      shell: |
        set -e
        curl -fsSL https://deb.nodesource.com/setup_20.x | bash -

    - name: Install Node.js and Nginx
      apt:
        name:
          - nodejs
          - nginx
        state: present
        update_cache: yes

    - name: Ensure app directory is clean
      file:
        path: /opt/app
        state: absent

    - name: Recreate app directory
      file:
        path: /opt/app
        state: directory
        owner: ubuntu
        group: ubuntu
        mode: '0755'

    - name: Clone repository
      git:
        repo: "{{ repo_url }}"
        dest: /opt/app
        version: "{{ repo_branch }}"
        force: yes

    - name: Install npm dependencies
      npm:
        path: /opt/app

    - name: Build React app
      command: npm run build
      args:
        chdir: /opt/app

    - name: Reset Nginx site directory
      file:
        path: /var/www/portfolio
        state: absent

    - name: Recreate Nginx site directory
      file:
        path: /var/www/portfolio
        state: directory
        owner: www-data
        group: www-data
        mode: '0755'

    - name: Copy build to web root
      copy:
        src: /opt/app/build/
        dest: /var/www/portfolio/
        owner: www-data
        group: www-data
        mode: '0755'
        remote_src: yes

    - name: Deploy Nginx site config
      template:
        src: /home/ubuntu/ansible/templates/nginx_portfolio.j2
        dest: /etc/nginx/sites-available/portfolio

    - name: Enable site
      file:
        src: /etc/nginx/sites-available/portfolio
        dest: /etc/nginx/sites-enabled/portfolio
        state: link
        force: yes

    - name: Disable default site
      file:
        path: /etc/nginx/sites-enabled/default
        state: absent

    - name: Test Nginx config
      command: nginx -t

    - name: Reload Nginx
      service:
        name: nginx
        state: restarted
EOT



  nginx_template = <<-EOT
    server {
      listen 80 default_server;
      listen [::]:80 default_server;
      server_name {{ server_name }};

      root /var/www/portfolio;
      index index.html;

      location / {
        try_files $uri /index.html;
      }

      access_log /var/log/nginx/portfolio.access.log;
      error_log  /var/log/nginx/portfolio.error.log;
    }
  EOT
}

resource "null_resource" "bootstrap_controller" {
  depends_on = [module.ec2]

  # Re-run if controller/app IPs change or playbook content changes
  triggers = {
    controller_ip  = module.ec2.controller_public_ip
    app_private_ip = module.ec2.app_private_ip
    play1_hash     = sha1(local.install_docker_play)
    play2_hash     = sha1(local.deploy_react_play)
    inv_hash       = sha1(local.ansible_inventory)
    tmpl_hash      = sha1(local.nginx_template)
  }

  connection {
    type        = "ssh"
    user        = "ubuntu"
    host        = module.ec2.controller_public_ip
    private_key = file(module.keypair.private_key_path)
  }

  # Give the instance a little time to come up fully
  provisioner "remote-exec" {
    inline = ["sleep 25"]
  }

  # Upload deploy key to /tmp first
  provisioner "file" {
    content     = file(module.keypair.private_key_path)
    destination = "/tmp/deploy_key.pem"
  }

  # Move it into ubuntu's home and fix permissions
  provisioner "remote-exec" {
    inline = [
      "sudo mv /tmp/deploy_key.pem /home/ubuntu/deploy_key.pem",
      "sudo chown ubuntu:ubuntu /home/ubuntu/deploy_key.pem",
      "chmod 400 /home/ubuntu/deploy_key.pem",
      "mkdir -p /home/ubuntu/ansible/playbooks /home/ubuntu/ansible/templates",
      "sudo chown -R ubuntu:ubuntu /home/ubuntu/ansible"
    ]
  }

  # Upload inventory
  provisioner "file" {
    content     = local.ansible_inventory
    destination = "/home/ubuntu/inventory.ini"
  }

  # Upload playbooks and templates
  provisioner "file" {
    content     = local.install_docker_play
    destination = "/home/ubuntu/ansible/playbooks/install-docker.yml"
  }

  provisioner "file" {
    content     = local.deploy_react_play
    destination = "/home/ubuntu/ansible/playbooks/deploy-react.yml"
  }

  provisioner "file" {
    content     = local.nginx_template
    destination = "/home/ubuntu/ansible/templates/nginx_portfolio.j2"
  }

  # Install Ansible + tools on controller; create 2GB swap on controller
  provisioner "remote-exec" {
    inline = [
      "sudo apt-get update -y",
      "sudo apt-get install -y software-properties-common",
      "sudo add-apt-repository --yes --update ppa:ansible/ansible",
      "sudo apt-get install -y ansible git curl wget vim tree net-tools",
      # swap
      "sudo fallocate -l 2G /swapfile || sudo dd if=/dev/zero of=/swapfile bs=1M count=2048",
      "sudo chmod 600 /swapfile",
      "sudo mkswap /swapfile || true",
      "sudo swapon /swapfile || true",
      "grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab"
    ]
  }

  # Run playbooks against APP node
  provisioner "remote-exec" {
    inline = [
      "cd /home/ubuntu && ansible --version",
      "cd /home/ubuntu && ansible-inventory -i inventory.ini --list",
      "cd /home/ubuntu && ANSIBLE_HOST_KEY_CHECKING=False ansible-playbook -i inventory.ini ansible/playbooks/install-docker.yml",
      "cd /home/ubuntu && ANSIBLE_HOST_KEY_CHECKING=False ansible-playbook -i inventory.ini ansible/playbooks/deploy-react.yml"
    ]
  }
}

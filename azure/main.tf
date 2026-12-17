resource "random_id" "suffix" {
  byte_length = 3
}

resource "tls_private_key" "az" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "local_sensitive_file" "az_ssh_key" {
  content         = tls_private_key.az.private_key_pem
  filename        = "${path.module}/../.lab-secrets/karon-lab-azure.pem"
  file_permission = "0600"
}

resource "azurerm_resource_group" "lab" {
  name     = "karon-cloud-lab-rg"
  location = var.location

  tags = {
    Project   = "karon-cloud-lab"
    Ephemeral = "true"
  }
}

resource "azurerm_virtual_network" "lab" {
  name                = "karon-lab-vnet"
  address_space       = ["10.78.0.0/16"]
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
}

resource "azurerm_subnet" "public" {
  name                 = "karon-lab-subnet"
  resource_group_name  = azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.lab.name
  address_prefixes     = ["10.78.1.0/24"]
}

resource "azurerm_public_ip" "vm" {
  name                = "karon-lab-az-pip"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_network_security_group" "vm" {
  name                = "karon-lab-az-nsg"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name

  security_rule {
    name                       = "SSH"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = var.allowed_cidr
    destination_address_prefix = "*"
  }
}

resource "azurerm_network_interface" "vm" {
  name                = "karon-lab-az-nic"
  location            = azurerm_resource_group.lab.location
  resource_group_name = azurerm_resource_group.lab.name

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.public.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.vm.id
  }
}

resource "azurerm_network_interface_security_group_association" "vm" {
  network_interface_id      = azurerm_network_interface.vm.id
  network_security_group_id = azurerm_network_security_group.vm.id
}

# Optional Azure App Service Linux Web App (requires App Service quota > 0)
resource "azurerm_service_plan" "fn" {
  count               = var.enable_azure_app_service ? 1 : 0
  name                = "karon-lab-app-plan"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  os_type             = "Linux"
  sku_name            = "F1"
}

resource "azurerm_linux_web_app" "billing_app" {
  count               = var.enable_azure_app_service ? 1 : 0
  name                = "karon-lab-az-billing-${random_id.suffix.hex}"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  service_plan_id     = azurerm_service_plan.fn[0].id

  site_config {
    always_on = false
    application_stack {
      node_version = "20-lts"
    }
  }
}

# Real Azure Ubuntu 24.04 VM (Standard_D2as_v7 — unrestricted in ukwest!) with Managed Identity for agentless Azure discovery
resource "azurerm_linux_virtual_machine" "target_az" {
  name                = "karon-lab-azure-store-vm"
  resource_group_name = azurerm_resource_group.lab.name
  location            = azurerm_resource_group.lab.location
  size                = "Standard_D2as_v7"
  admin_username      = "azureuser"

  network_interface_ids = [azurerm_network_interface.vm.id]

  admin_ssh_key {
    username   = "azureuser"
    public_key = tls_private_key.az.public_key_openssh
  }

  identity {
    type = "SystemAssigned"
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  custom_data = base64encode(<<-EOF
    #!/bin/bash
    set -euxo pipefail
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y curl nodejs python3

    mkdir -p /opt/azure-store-api
    cat >/opt/azure-store-api/package-lock.json <<'PKG'
    {
      "name": "azure-store-api",
      "lockfileVersion": 3,
      "packages": {
        "": { "name": "azure-store-api", "version": "1.0.0" },
        "node_modules/lodash": { "version": "4.17.15", "license": "MIT" },
        "node_modules/minimist": { "version": "1.2.5", "license": "MIT" }
      }
    }
    PKG
    cat >/opt/azure-store-api/server.js <<'JS'
    require('http').createServer((req, res) => res.end('azure-store-api ok')).listen(8086);
    JS

    cat >/etc/systemd/system/azure-store-api.service <<'SVC'
    [Unit]
    Description=Karon Lab Azure Store API
    After=network-online.target
    [Service]
    WorkingDirectory=/opt/azure-store-api
    ExecStart=/usr/bin/node /opt/azure-store-api/server.js
    Restart=always
    [Install]
    WantedBy=multi-user.target
    SVC

    systemctl daemon-reload
    systemctl enable --now azure-store-api

    # v2.0.0 AI / LLM Shadow AI & CycloneDX 1.5 ML-BOM Verification Workloads (zero extra VM cost!)
    # 1. Real Ollama binary listening on 0.0.0.0:11434 (proves ollama runtime + shadow-ai-exposed check)
    curl -fsSL https://ollama.com/install.sh | sh || true
    if [ -x /usr/local/bin/ollama ]; then
      mkdir -p /etc/systemd/system/ollama.service.d
      printf '[Service]\nEnvironment="OLLAMA_HOST=0.0.0.0:11434"\n' >/etc/systemd/system/ollama.service.d/override.conf
      systemctl daemon-reload
      systemctl enable --now ollama || true
    fi

    # 2. Lightweight Python vLLM OpenAI-compatible inference stub + unsafe pickle model weights
    #    Proves: vllm runtime, HuggingFace CycloneDX 1.5 ML-BOM (pkg:huggingface/meta-llama/Llama-3.1-8B-Instruct),
    #            shadow-ai-exposed (:8000), and unsafe-ml-pickle (fraud_weights.pkl)!
    mkdir -p /opt/ai-inference/vllm/entrypoints/openai
    touch /opt/ai-inference/vllm/__init__.py /opt/ai-inference/vllm/entrypoints/__init__.py /opt/ai-inference/vllm/entrypoints/openai/__init__.py
    printf 'mock-pickle-weights-v1\n' >/opt/ai-inference/fraud_weights.pkl
    cat >/opt/ai-inference/vllm/entrypoints/openai/api_server.py <<'PY'
    import http.server, sys
    http.server.HTTPServer(("0.0.0.0", 8000), http.server.SimpleHTTPRequestHandler).serve_forever()
    PY

    cat >/etc/systemd/system/shadow-vllm-inference.service <<'AISVC'
    [Unit]
    Description=Karon Lab Shadow AI vLLM Inference Workload
    After=network-online.target
    [Service]
    WorkingDirectory=/opt/ai-inference
    Environment=PYTHONPATH=/opt/ai-inference
    ExecStart=/usr/bin/python3 -m vllm.entrypoints.openai.api_server --model meta-llama/Llama-3.1-8B-Instruct --port 8000
    Restart=always
    [Install]
    WantedBy=multi-user.target
    AISVC
    systemctl daemon-reload
    systemctl enable --now shadow-vllm-inference

    # Install real karon-agent via https://karon.sh/install.sh reporting to central AWS karon-server
    curl -fsSL https://karon.sh/install.sh | \
      KARON_VERSION="${var.karon_version}" \
      KARON_SERVER_URL="${var.karon_server_url}" \
      KARON_API_KEY="${var.karon_api_key}" \
      KARON_APP_NAME="azure-store-api" \
      KARON_ENV="prod" \
      KARON_TEAM="azure-retail" \
      KARON_INTERVAL="30s" \
      sh

    cat >/etc/karon/agent.yaml <<YAML
    server_url: "${var.karon_server_url}"
    api_key: "${var.karon_api_key}"
    interval: 30s
    app:
      name: "azure-store-api"
      environment: "prod"
      team: "azure-retail"
      criticality: "tier-1"
    scan:
      scan_os_packages: true
      scan_served_dirs: true
      scan_tls_certs: true
      use_syft: true
      max_sbom_dirs: 25
    app_mappings:
      - path_prefix: "/opt/azure-store-api"
        app_name: "azure-store-api"
      - path_prefix: "/opt/ai-inference"
        app_name: "shadow-vllm-inference"
      - cmd_contains: "ollama"
        app_name: "shadow-ollama-llm"
    YAML
    chown root:karon /etc/karon/agent.yaml
    chmod 0640 /etc/karon/agent.yaml
    systemctl restart karon-agent

    # Also run Karon's agentless Azure Functions + Managed PaaS collector every 2m using Azure IMDS Managed Identity!
    cat >/etc/systemd/system/karon-azure-fn.service <<'ASVC'
    [Unit]
    Description=Karon Agentless Azure Functions & PaaS Collector
    After=network-online.target

    [Service]
    Type=oneshot
    Environment=KARON_API_KEY=${var.karon_api_key}
    ExecStart=/usr/local/bin/karon-agent --once --server ${var.karon_server_url} --azure-subscription ${var.azure_subscription_id} --azure-paas ${var.azure_subscription_id} --azure-only --app azure-serverless-fleet --env prod --team azure-platform
    ASVC

    cat >/etc/systemd/system/karon-azure-fn.timer <<'ATMR'
    [Unit]
    Description=Run Karon Azure Functions discovery every 2 minutes
    [Timer]
    OnBootSec=20s
    OnUnitActiveSec=2m
    [Install]
    WantedBy=timers.target
    ATMR

    systemctl daemon-reload
    systemctl enable --now karon-azure-fn.timer
  EOF
  )
}

# Least-privilege Reader role for VM's Managed Identity so Karon discovers Azure Functions agentlessly
resource "azurerm_role_assignment" "karon_reader" {
  scope                = azurerm_resource_group.lab.id
  role_definition_name = "Reader"
  principal_id         = azurerm_linux_virtual_machine.target_az.identity[0].principal_id
}

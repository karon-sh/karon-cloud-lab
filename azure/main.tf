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

    # Also run Karon's agentless Azure Functions collector every 2m using Azure IMDS Managed Identity!
    cat >/etc/systemd/system/karon-azure-fn.service <<'ASVC'
    [Unit]
    Description=Karon Agentless Azure Functions Collector
    After=network-online.target
    [Service]
    Type=oneshot
    Environment=KARON_API_KEY=${var.karon_api_key}
    ExecStart=/usr/local/bin/karon-agent --once --server ${var.karon_server_url} --azure-subscription ${var.azure_subscription_id} --azure-only --app azure-serverless-fleet --env prod --team azure-platform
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

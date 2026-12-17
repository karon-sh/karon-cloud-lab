# Enable required GCP APIs automatically
resource "google_project_service" "apis" {
  for_each = toset([
    "compute.googleapis.com",
    "run.googleapis.com",
    "cloudfunctions.googleapis.com",
    "iam.googleapis.com",
    "container.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}

# Read-only service account for Karon's agentless GCP Cloud Run / Cloud Functions discovery
resource "google_service_account" "karon_ro" {
  account_id   = "karon-serverless-ro"
  display_name = "Karon Read-Only Serverless Collector"
  depends_on   = [google_project_service.apis]
}

resource "google_project_iam_member" "run_viewer" {
  project = var.gcp_project
  role    = "roles/run.viewer"
  member  = "serviceAccount:${google_service_account.karon_ro.email}"
}

resource "google_project_iam_member" "fn_viewer" {
  project = var.gcp_project
  role    = "roles/cloudfunctions.viewer"
  member  = "serviceAccount:${google_service_account.karon_ro.email}"
}

resource "google_project_iam_member" "sql_viewer" {
  project = var.gcp_project
  role    = "roles/cloudsql.viewer"
  member  = "serviceAccount:${google_service_account.karon_ro.email}"
}

resource "google_project_iam_member" "redis_viewer" {
  project = var.gcp_project
  role    = "roles/redis.viewer"
  member  = "serviceAccount:${google_service_account.karon_ro.email}"
}

resource "google_project_iam_member" "gke_viewer" {
  project = var.gcp_project
  role    = "roles/container.viewer"
  member  = "serviceAccount:${google_service_account.karon_ro.email}"
}

# Real Google Cloud Run service (discovered agentlessly via GCE metadata OAuth2 token!)
resource "google_cloud_run_v2_service" "catalog_api" {
  name                = "karon-lab-catalog-api"
  location            = var.gcp_region
  ingress             = "INGRESS_TRAFFIC_INTERNAL_ONLY"
  deletion_protection = false

  template {
    containers {
      image = "us-docker.pkg.dev/cloudrun/container/hello"
    }
  }

  depends_on = [google_project_service.apis]
}

# Real GCE Debian 12 VM running a Python/Go workload + karon.sh/install.sh + agentless GCP collector
resource "google_compute_instance" "target_gce" {
  name         = "karon-lab-gcp-catalog-vm"
  machine_type = "e2-small"
  zone         = "${var.gcp_region}-a"
  tags         = ["karon-lab"]

  boot_disk {
    initialize_params {
      image = "debian-cloud/debian-12"
      size  = 20
    }
  }

  network_interface {
    network = "default"
    access_config {} # Ephemeral public IP for outbound reporting to central karon-server
  }

  service_account {
    email  = google_service_account.karon_ro.email
    scopes = ["cloud-platform"]
  }

  metadata_startup_script = <<-EOF
    #!/bin/bash
    set -euxo pipefail
    apt-get update -y
    apt-get install -y curl python3

    mkdir -p /opt/gcp-catalog-svc
    printf 'Flask==2.0.1\nurllib3==1.26.4\n' >/opt/gcp-catalog-svc/requirements.txt
    cat >/opt/gcp-catalog-svc/app.py <<'PY'
    import http.server
    http.server.HTTPServer(("0.0.0.0", 8085), http.server.SimpleHTTPRequestHandler).serve_forever()
    PY

    cat >/etc/systemd/system/gcp-catalog-svc.service <<'SVC'
    [Unit]
    Description=Karon Lab GCP Catalog Service
    After=network-online.target
    [Service]
    WorkingDirectory=/opt/gcp-catalog-svc
    ExecStart=/usr/bin/python3 /opt/gcp-catalog-svc/app.py
    Restart=always
    [Install]
    WantedBy=multi-user.target
    SVC

    systemctl daemon-reload
    systemctl enable --now gcp-catalog-svc

    # Install real karon-agent via https://karon.sh/install.sh reporting to central karon-server
    curl -fsSL https://karon.sh/install.sh | \
      KARON_VERSION="${var.karon_version}" \
      KARON_SERVER_URL="${var.karon_server_url}" \
      KARON_API_KEY="${var.karon_api_key}" \
      KARON_APP_NAME="gcp-catalog-vm" \
      KARON_ENV="prod" \
      KARON_TEAM="gcp-digital" \
      KARON_INTERVAL="30s" \
      sh

    # Also run Karon's agentless GCP Cloud Run / Cloud Functions collector every 2m using GCE Metadata OAuth2 token!
    cat >/etc/systemd/system/karon-gcp-serverless.service <<'GSVC'
    [Unit]
    Description=Karon Agentless GCP Cloud Run & Functions Collector
    After=network-online.target

    [Service]
    Type=oneshot
    Environment=KARON_API_KEY=${var.karon_api_key}
    ExecStart=/usr/local/bin/karon-agent --once --server ${var.karon_server_url} --gcp-project ${var.gcp_project} --gcp-region ${var.gcp_region} --gcp-paas ${var.gcp_project} --gcp-only --app gcp-serverless-fleet --env prod --team gcp-platform
    GSVC

    cat >/etc/systemd/system/karon-gcp-serverless.timer <<'GTMR'
    [Unit]
    Description=Run Karon GCP serverless discovery every 2 minutes

    [Timer]
    OnBootSec=20s
    OnUnitActiveSec=2m

    [Install]
    WantedBy=timers.target
    GTMR

    systemctl daemon-reload
    systemctl enable --now karon-gcp-serverless.timer
  EOF

  depends_on = [google_project_service.apis, google_cloud_run_v2_service.catalog_api]
}

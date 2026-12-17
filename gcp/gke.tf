# Optional Real Managed GKE Zonal Cluster (1 FREE zonal control plane per GCP billing account!)
# Enable with: make up-gcp GCP_PROJECT=karon-cloud-lab ENABLE_GKE=true
resource "google_container_cluster" "lab" {
  count    = var.enable_gke ? 1 : 0
  name     = "karon-lab-gke"
  location = "${var.gcp_region}-a" # Zonal = FREE control plane!

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false

  depends_on = [google_project_service.apis]
}

resource "google_container_node_pool" "primary" {
  count      = var.enable_gke ? 1 : 0
  name       = "karon-lab-pool"
  location   = "${var.gcp_region}-a"
  cluster    = google_container_cluster.lab[0].name
  node_count = 1

  node_config {
    machine_type = "e2-medium"
    disk_size_gb = 30
    disk_type    = "pd-standard"
    oauth_scopes = ["https://www.googleapis.com/auth/cloud-platform"]
    tags         = ["karon-lab"]
  }
}

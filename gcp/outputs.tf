output "gcp_vm_public_ip" {
  description = "Add <ip>/32 to aws extra_agent_cidrs so this GCP VM can push snapshots into the AWS karon-server"
  value       = google_compute_instance.target_gce.network_interface[0].access_config[0].nat_ip
}

output "gcp_cloud_run_service" {
  value = google_cloud_run_v2_service.catalog_api.name
}

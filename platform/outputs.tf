output "ocean_topic" {
  description = "Publish ocean events here (the generator's --pubsub-topic)"
  value       = google_pubsub_topic.ocean_events.id
}

output "raw_table" {
  value = "${var.project_id}.${var.dataset_id}.${google_bigquery_table.ocean_events_raw.table_id}"
}

output "clean_view" {
  value = "${var.project_id}.${var.dataset_id}.${google_bigquery_table.ocean_events_clean.table_id}"
}

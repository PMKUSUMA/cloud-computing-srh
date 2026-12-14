# My platform for Nordic Home (SHP02), as in ADR 001 and docs/architecture/platform.md.
# Needs the raw bucket (session 1) and the freight dataset and rates table (session 2).
#
#   Speed path: ocean events -> Pub/Sub topic -> BigQuery subscription -> ocean_events_raw
#               -> every 15 min: MERGE into ocean_events_clean (dedup + partner-feed fix) -> ops view
#   Batch path: rate files in the raw bucket -> daily BigQuery load (no cluster) -> freight.rates
#   Watching:   two freshness alerts at 30 minutes (half the 1-hour target) and a $90 budget
#
# No Kafka, no GKE, no Dataflow, no Dataproc: nothing here bills by the hour.

data "google_project" "this" {}

locals {
  pubsub_agent = "serviceAccount:service-${data.google_project.this.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
  seven_days   = "604800s"
  labels = {
    course   = "cloud-computing-srh"
    shipper  = "shp02"
    platform = "nordic-home"
  }
}

resource "google_project_service" "services" {
  for_each = toset([
    "pubsub.googleapis.com",
    "bigquery.googleapis.com",
    "bigquerydatatransfer.googleapis.com",
    "monitoring.googleapis.com",
    "billingbudgets.googleapis.com",
  ])
  service            = each.value
  disable_on_destroy = false
}

# ------------------------------------------------------------ speed path

# Ocean events arrive here. Keeping 7 days lets a subscription seek back and
# replay after a mistake (instead of Kafka's long retention).
resource "google_pubsub_topic" "ocean_events" {
  name                       = "ocean-events"
  message_retention_duration = local.seven_days
  labels                     = local.labels
  depends_on                 = [google_project_service.services]
}

# Messages BigQuery can't take (for example a schema problem) go here after 5 tries,
# instead of retrying for ever.
resource "google_pubsub_topic" "ocean_dead_letter" {
  name       = "ocean-events-dead-letter"
  labels     = local.labels
  depends_on = [google_project_service.services]
}

# A topic with no subscription drops its messages, so keep the dead letters for 7 days.
resource "google_pubsub_subscription" "ocean_dead_letter_debug" {
  name                       = "ocean-events-dead-letter-debug"
  topic                      = google_pubsub_topic.ocean_dead_letter.id
  message_retention_duration = local.seven_days

  expiration_policy {
    ttl = ""
  }

  labels = local.labels
}

# Raw landing table: Pub/Sub writes each message and its metadata; the event is in `data`.
# Nothing is cleaned here, so it can always be rebuilt from.
resource "google_bigquery_table" "ocean_events_raw" {
  dataset_id          = var.dataset_id
  table_id            = "ocean_events_raw"
  deletion_protection = false
  description         = "Ocean shipment events, written by the ocean-events-to-bigquery subscription"

  time_partitioning {
    type  = "DAY"
    field = "publish_time"
  }

  schema = jsonencode([
    { name = "subscription_name", type = "STRING" },
    { name = "message_id", type = "STRING" },
    { name = "publish_time", type = "TIMESTAMP" },
    { name = "attributes", type = "JSON" },
    { name = "data", type = "JSON" },
  ])

  labels     = local.labels
  depends_on = [google_project_service.services]
}

# Pub/Sub writes every ocean event straight into BigQuery: no job to run, billed per GB.
resource "google_pubsub_subscription" "ocean_to_bigquery" {
  name  = "ocean-events-to-bigquery"
  topic = google_pubsub_topic.ocean_events.id

  bigquery_config {
    table          = "${google_bigquery_table.ocean_events_raw.project}.${google_bigquery_table.ocean_events_raw.dataset_id}.${google_bigquery_table.ocean_events_raw.table_id}"
    write_metadata = true
  }

  dead_letter_policy {
    dead_letter_topic     = google_pubsub_topic.ocean_dead_letter.id
    max_delivery_attempts = 5
  }

  expiration_policy {
    ttl = ""
  }

  labels = local.labels
  depends_on = [
    google_bigquery_table_iam_member.pubsub_writes_ocean_table,
    google_pubsub_topic_iam_member.pubsub_publishes_ocean_dead_letters,
  ]
}

# The clean table the ops view reads. A table, not a view: partitioned by day, so a
# dashboard query for today scans only today (see sql/ocean_events_clean.sql for why).
resource "google_bigquery_table" "ocean_events_clean" {
  dataset_id          = var.dataset_id
  table_id            = "ocean_events_clean"
  deletion_protection = false
  description         = "Ocean events, deduplicated on event_id, partner feed fixed. Filled every 15 minutes by a scheduled MERGE."

  time_partitioning {
    type  = "DAY"
    field = "publish_time"
  }

  clustering = ["shipper_id", "event_type"]

  schema = jsonencode([
    { name = "event_id", type = "STRING", mode = "REQUIRED" },
    { name = "shipment_id", type = "STRING" },
    { name = "shipper_id", type = "STRING" },
    { name = "event_type", type = "STRING" },
    { name = "carrier", type = "STRING" },
    { name = "event_time", type = "TIMESTAMP" },
    { name = "origin", type = "STRING" },
    { name = "destination", type = "STRING" },
    { name = "trade_lane", type = "STRING" },
    { name = "location", type = "STRING" },
    { name = "publish_time", type = "TIMESTAMP" },
  ])

  labels     = local.labels
  depends_on = [google_project_service.services]
}

# Every 15 minutes: MERGE the last day of raw events into the clean table, once each.
# Each run scans about a day of raw data: at least 10 MB billed, so about 96 x 10 MB
# = 1 GB a day, roughly $0.20 a month at $6.25 per TiB. A failed run emails the owner.
resource "google_bigquery_data_transfer_config" "clean_every_15_min" {
  display_name   = "Ocean events: dedup into ocean_events_clean"
  location       = var.region
  data_source_id = "scheduled_query"
  schedule       = "every 15 minutes"

  params = {
    query = templatefile("${path.module}/sql/ocean_events_clean.sql", { project_id = var.project_id, dataset_id = var.dataset_id })
  }

  email_preferences {
    enable_failure_email = true
  }

  depends_on = [
    google_bigquery_table.ocean_events_clean,
    google_bigquery_table.ocean_events_raw,
  ]
}

# ------------------------------------------------------------------- IAM

# Pub/Sub's own service agent writes to the raw table ...
resource "google_bigquery_table_iam_member" "pubsub_writes_ocean_table" {
  project    = google_bigquery_table.ocean_events_raw.project
  dataset_id = google_bigquery_table.ocean_events_raw.dataset_id
  table_id   = google_bigquery_table.ocean_events_raw.table_id
  role       = "roles/bigquery.dataEditor"
  member     = local.pubsub_agent
}

# ... moves undeliverable messages to the dead-letter topic ...
resource "google_pubsub_topic_iam_member" "pubsub_publishes_ocean_dead_letters" {
  topic  = google_pubsub_topic.ocean_dead_letter.name
  role   = "roles/pubsub.publisher"
  member = local.pubsub_agent
}

# ... and may acknowledge them on the subscription they came from.
resource "google_pubsub_subscription_iam_member" "pubsub_forwards_ocean_dead_letters" {
  subscription = google_pubsub_subscription.ocean_to_bigquery.name
  role         = "roles/pubsub.subscriber"
  member       = local.pubsub_agent
}

# ------------------------------------------------------------ batch path

# Carrier rate files land in the raw bucket once a day. A daily BigQuery load
# (a Cloud Storage transfer) appends the new files to freight.rates. Load jobs have
# no charge, so this replaces the daily Dataproc cluster (about $7 a month).
# Its first run loads every file already in the bucket: if load.sh has already loaded
# October, empty freight.rates first, or those days are counted twice.
resource "google_bigquery_data_transfer_config" "daily_rates" {
  count = var.load_rates ? 1 : 0 # off for a short test, so freight.rates is left alone

  display_name           = "Daily rate files into freight.rates"
  location               = var.region
  data_source_id         = "google_cloud_storage"
  schedule               = "every day 06:00"
  destination_dataset_id = var.dataset_id

  params = {
    data_path_template              = "gs://${var.project_id}-raw/rates/*.csv"
    destination_table_name_template = "rates"
    file_format                     = "CSV"
    skip_leading_rows               = "1"
    write_disposition               = "APPEND"
  }

  depends_on = [google_project_service.services]
}

# ------------------------------------------------------------- who to tell

resource "google_monitoring_notification_channel" "email" {
  display_name = "Nordic Home platform: email"
  type         = "email"
  labels = {
    email_address = var.alert_email
  }
  user_labels = local.labels
  depends_on  = [google_project_service.services]
}

# ---------------------------------------------------------------- alerts

# Alert 1: events are arriving but BigQuery isn't taking them (backlog).
resource "google_monitoring_alert_policy" "ocean_backlog" {
  display_name = "Nordic Home: ocean events waiting more than ${var.alert_after_minutes} min"
  combiner     = "OR"

  conditions {
    display_name = "Oldest unread ocean event is older than ${var.alert_after_minutes} min"

    condition_threshold {
      filter          = "resource.type = \"pubsub_subscription\" AND resource.labels.subscription_id = \"${google_pubsub_subscription.ocean_to_bigquery.name}\" AND metric.type = \"pubsub.googleapis.com/subscription/oldest_unacked_message_age\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.alert_after_minutes * 60 # the metric is in seconds
      duration        = "60s"

      aggregations {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MAX"
      }

      trigger {
        count = 1
      }
    }
  }

  documentation {
    mime_type = "text/markdown"
    content   = <<-EOT
      Ocean events are arriving but are not reaching BigQuery, so Nordic Home's ops view is going stale (target: 1 hour).
      1. Pub/Sub, subscription `ocean-events-to-bigquery`: is it in an error state? Usually a schema or permission problem.
      2. Look at a message in `ocean-events-dead-letter-debug`.
      3. Nothing is lost while you fix it: the topic keeps messages for 7 days. See docs/runbook.md.
    EOT
  }

  alert_strategy {
    auto_close = "1800s"
  }

  notification_channels = [google_monitoring_notification_channel.email.id]
  user_labels           = local.labels
}

# Alert 2: nothing is arriving at all. A backlog alert can't see this: with no
# messages there is no backlog, so it stays green while the view goes stale.
resource "google_monitoring_alert_policy" "ocean_no_new_events" {
  display_name = "Nordic Home: no new ocean events for ${var.alert_after_minutes} min"
  combiner     = "OR"

  conditions {
    display_name = "No ocean events published for ${var.alert_after_minutes} min"

    condition_absent {
      filter   = "resource.type = \"pubsub_topic\" AND resource.labels.topic_id = \"${google_pubsub_topic.ocean_events.name}\" AND metric.type = \"pubsub.googleapis.com/topic/send_request_count\""
      duration = "${var.alert_after_minutes * 60}s"

      aggregations {
        alignment_period   = "300s"
        per_series_aligner = "ALIGN_SUM"
      }

      trigger {
        count = 1
      }
    }
  }

  documentation {
    mime_type = "text/markdown"
    content   = <<-EOT
      No ocean events have been published for ${var.alert_after_minutes} minutes, so Nordic Home's ops view is going stale (target: 1 hour).
      1. Are the producers running? (In the workshop: the generator with `--sink pubsub`.)
      2. Did a carrier change its feed or its credentials? Check the publisher's logs.
      3. Run platform/sql/freshness.sql to see when the last event arrived. See docs/runbook.md.
    EOT
  }

  alert_strategy {
    auto_close = "1800s"
  }

  notification_channels = [google_monitoring_notification_channel.email.id]
  user_labels           = local.labels
}

# ------------------------------------------------------------------ budget

# A budget doesn't stop anything: it emails as spending passes each line.
# The amount is in the billing account's currency (EUR here; the course treats EUR and USD as equal).
resource "google_billing_budget" "platform" {
  billing_account = var.billing_account
  display_name    = "Nordic Home platform"

  budget_filter {
    projects = ["projects/${data.google_project.this.number}"]

    # No free tier and no credits: count the real cost.
    credit_types_treatment = "EXCLUDE_ALL_CREDITS"
  }

  amount {
    specified_amount {
      units = tostring(var.monthly_budget)
    }
  }

  threshold_rules {
    threshold_percent = 0.5
  }
  threshold_rules {
    threshold_percent = 0.9
  }
  threshold_rules {
    threshold_percent = 1.0
    spend_basis       = "FORECASTED_SPEND"
  }

  all_updates_rule {
    monitoring_notification_channels = [google_monitoring_notification_channel.email.id]
  }

  depends_on = [google_project_service.services]
}

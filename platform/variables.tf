variable "project_id" {
  description = "Your GCP project ID"
  type        = string
}

variable "region" {
  description = "Region for the transfer; must match the freight dataset and the raw bucket"
  type        = string
  default     = "europe-west3"
}

variable "dataset_id" {
  description = "The BigQuery dataset from session 2"
  type        = string
  default     = "freight"
}

variable "alert_email" {
  description = "Where alerts and budget warnings go"
  type        = string
}

variable "billing_account" {
  description = "Your billing account ID, like 01A2B3-C4D5E6-F7G8H9"
  type        = string
}

variable "monthly_budget" {
  description = "Nordic Home's budget per month. Counted in the billing account's currency."
  type        = number
  default     = 90
}

variable "alert_after_minutes" {
  description = "Freshness alerts fire after this many minutes: half of Nordic Home's 1-hour target"
  type        = number
  default     = 30
}

variable "load_rates" {
  description = "Create the daily rate-file load. Set false for a short freshness test."
  type        = bool
  default     = true
}

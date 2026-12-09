variable "region" {
  description = "AWS region for all bootstrap resources."
  type        = string
  default     = "eu-central-1"
}

variable "service_names" {
  description = "Services that need an ECR repository."
  type        = list(string)
  default     = ["gateway", "order", "product"]
}

variable "budget_limit_usd" {
  description = "Monthly spend that triggers a budget alert."
  type        = number
  default     = 5
}

variable "budget_alert_email" {
  description = "Email address that receives budget alerts."
  type        = string
}

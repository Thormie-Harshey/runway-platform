variable "region" {
  description = "AWS region for the platform."
  type        = string
  default     = "eu-central-1"
}

variable "name" {
  description = "Name used for the VPC, cluster and related resources."
  type        = string
  default     = "runway"
}

variable "vpc_cidr" {
  description = "IP address range for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version. Must be in standard support."
  type        = string
  default     = "1.37"
}

variable "node_instance_type" {
  description = "EC2 instance type for worker nodes."
  type        = string
  default     = "t3.medium"
}

variable "node_desired_size" {
  description = "Number of worker nodes to run."
  type        = number
  default     = 2
}

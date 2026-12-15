# Runway cost estimate

Last updated: December 15, 2026

All figures are estimates in US dollars for eu-central-1 (Frankfurt), on-demand prices, excluding tax. Confirm them in the [AWS Pricing Calculator](https://calculator.aws/) before relying on them.

## Summary

| While the cluster runs | Amount |
| --- | --- |
| Per hour | about $0.35 |
| Per day | about $8.40 |
| Per month, if left on (730 hours) | about $255 |
| When the cluster is destroyed | under $1 a month (bootstrap stack only) |

Most of the cost is fixed: it is charged every hour the cluster exists, whether or not anyone uses it. That is why the cluster is built for each session and destroyed afterwards.

## While the cluster runs

| Item | Quantity | Price | Per hour | Per month |
| --- | --- | --- | --- | --- |
| EKS control plane | 1 cluster | $0.10 per hour | $0.100 | $73.00 |
| Worker nodes (t3.large) | 2 | $0.096 per hour each | $0.192 | $140.16 |
| NAT gateway | 1 | about $0.052 per hour | $0.052 | $37.96 |
| Node disks (gp3) | 2 × 20 GB (assumed default size) | about $0.095 per GB-month | $0.005 | $3.80 |
| App disks (gp3): Loki 2 GB, Postgres 2 × 1 GB | 4 GB | about $0.095 per GB-month | under $0.001 | $0.38 |
| **Total** | | | **about $0.35** | **about $255** |

Usage-based extras are small at demo traffic: NAT gateway data processing (about $0.052 per GB) and data transfer out to the internet.

## Always on (bootstrap stack)

These stay after `terraform destroy`, on purpose, so the next session starts quickly.

| Item | Cost |
| --- | --- |
| S3 bucket for Terraform state | a few cents a month |
| ECR repositories (images, keeping the 10 newest per service) | about $0.10 per GB-month, under $1 a month |
| AWS Budgets alert ($5 a month) | free |
| IAM OIDC role for CI | free |

## What the demo cost

The EKS session on December 15, 2026 ran from about 02:20 to 10:40, about 8.5 hours. At about $0.35 an hour, that is **about $3**.

Actual spend to date: check **AWS Billing > Bills** or **Cost Explorer**, filtered to eu-central-1.

## How the cost is kept low

- **One cluster** for dev and production, not two. A second cluster would add about $73 a month for its control plane alone, plus its own nodes and NAT gateway.
- **Destroy after every session.** The cluster only costs money while it exists. Leftover EBS disks made by Kubernetes are found and deleted afterwards, because Terraform does not know about them.
- **One NAT gateway**, shared by both availability zones, instead of one per zone. This saves about $38 a month, at the cost of resilience: if that zone fails, the private subnets lose internet access.
- **No load balancers.** Services are reached with `kubectl port-forward` for the demo.
- **A $5 monthly budget alert.** At about $0.35 an hour, $5 is about 14 hours of running cluster. The alert only sends a notification; it does not stop anything.

## If Runway ran production for real

| Change | Rough extra cost |
| --- | --- |
| Separate production cluster | about $255 a month (a second copy of the table above) |
| One NAT gateway per availability zone | about $38 a month per extra gateway |
| Load balancer for gateway | about $0.03 per hour plus traffic, roughly $20 to $30 a month |
| Savings: Spot or a Savings Plan for nodes | Spot t3.large is currently about 60% cheaper than on-demand, but can be reclaimed |

Sources: [Amazon EKS pricing](https://aws.amazon.com/eks/pricing/), [t3 prices in eu-central-1 (DoiT)](https://www.doit.com/compute/spot/eu-central-1/t3.large). NAT gateway and gp3 prices for eu-central-1 were not re-checked on December 15, 2026; confirm them in the Pricing Calculator.

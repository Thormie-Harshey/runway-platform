# Runway design decisions

Last updated: December 15, 2026

Each decision records what was chosen, why, what it costs, and when it should change. Prices are estimates for eu-central-1; confirm them in the AWS Pricing Calculator.

## 1. One cluster, with dev and production as namespaces

**Decision.** Dev and production run as separate namespaces in a single EKS cluster.

**Why.** It keeps the cost of building and demoing low, whilst still proving the environments are kept apart. Isolation comes from namespaces, network policies (dev cannot reach production) and RBAC per namespace.

**Trade-off.** The blast radius is shared. A bad change to something cluster-wide (ArgoCD, an add-on, the nodes) affects both environments. Dev and production pods share nodes, so a busy dev pod can slow production (noisy neighbour). A cluster upgrade cannot be tested in dev first, because dev is the same cluster.

**When to change.** Once production serves real users, move it to its own node group first, then to its own cluster.

## 2. Two repositories: code and configuration

**Decision.** Application code lives in `runway-services`. Everything that describes the running platform (Terraform, GitOps files, monitoring, runbooks) lives in `runway-platform`.

**Why.** Developers change code; the platform decides what runs where. CI builds the code, then a bot commits the new image tag into `runway-platform`. Each bot commit links back to the code commit, so every running version can be traced to its source.

**Trade-off.** There are two places to look, and the bot needs its own credentials (a GitHub App) to write to the second repository.

**When to change.** Keep it. This split is standard GitOps practice.

## 3. Build once, promote by copying the image tag

**Decision.** CI builds each image once, tagged with its commit (for example `sha-9c294b4`). Dev gets the new tag automatically. Promotion copies the same tag into the production overlay, through the Promote workflow. Rollback is `git revert` of that commit.

**Why.** Production runs exactly the image that was tested in dev. Nothing is rebuilt between environments, and every change is a Git commit that can be reviewed and undone. ECR tags are immutable, so a tag cannot be overwritten.

**Trade-off.** Rollback depends on the old image still being in ECR. The lifecycle rule keeps the 10 newest images per repository, so a very old version may be gone. Promotion is a manual click with no automatic checks.

**When to change.** Add a GitHub environment with required reviewers, and smoke tests that must pass before Promote is allowed.

## 4. GitHub OIDC for CI, no stored AWS keys

**Decision.** CI signs in to AWS with GitHub OIDC and assumes the role `runway-ci-ecr-push`.

**Why.** No long-lived access keys are stored in GitHub. Each run gets short-lived credentials, and the role only trusts this repository's `main` branch. The role can only push to and manage repositories under `runway/*` in ECR.

**Trade-off.** The trust policy is harder to set up and debug than an access key.

**When to change.** Keep it. Tighten further by splitting roles per job if CI grows.

## 5. Sealed Secrets, not External Secrets Operator

**Decision.** Secrets are encrypted with Sealed Secrets and stored in Git. Only the controller in the cluster can decrypt them.

**Why.** No extra AWS service, cost or permissions. Everything stays in Git, which fits GitOps.

**Trade-off.** The controller's private key must be backed up and loaded into every new cluster before ArgoCD syncs (the bootstrap script does this). Changing a secret means sealing it again. There is no central audit of who read a secret.

**When to change.** With more teams or secrets, move to External Secrets Operator backed by AWS Secrets Manager.

## 6. Network policies for incoming traffic only

**Decision.** Each namespace denies all incoming traffic by default. Each service then has its own rule saying who may call it (for example, only gateway and order may call product). Monitoring may reach every service.

**Why.** Secure by default: a new pod with no rule receives nothing. Dev and production cannot reach each other. Tested with pods in each namespace.

**Trade-off.** Outgoing traffic (egress) is still open, so a compromised pod could call out to anywhere.

**When to change.** Add egress rules: allow DNS and the specific services each pod needs, deny the rest.

## 7. No distributed tracing (Jaeger dropped)

**Decision.** Jaeger was left out.

**Why.** Time and memory on small nodes. Metrics and logs were enough to diagnose the demo incident. Trace IDs are already written in the logs, ready for a tracing back end.

**Trade-off.** No request waterfall view across services.

**When to change.** Add Grafana Tempo or Jaeger with OpenTelemetry when services multiply.

## 8. Alerts fire, but notify no one yet

**Decision.** Alertmanager sends alerts to a `null` receiver.

**Why.** All six alerts still fire and show in Grafana, each with a runbook link. Sending them somewhere needs only one sealed secret and one receiver.

**Trade-off.** Nobody is paged unless they are watching Grafana.

**When to change.** Add a Slack receiver before anyone relies on Runway out of hours.

## 9. No load balancers

**Decision.** Services are reached with `kubectl port-forward`, not a public load balancer.

**Why.** Cost (a load balancer is roughly $0.03 per hour plus traffic, estimate) and nothing is exposed to the internet.

**Trade-off.** Real users cannot reach the services.

**When to change.** Install the AWS Load Balancer Controller and expose only gateway, through an Ingress with TLS.

## 10. CI creates ECR repositories for new services

**Decision.** When the golden path makes a new service, CI creates its ECR repository with the same settings as the others (immutable tags, scan on push, and a lifecycle rule that keeps the 10 newest images).

**Why.** A developer gets a registry without asking the platform team. This is what lets one command take a service to running.

**Trade-off.** These repositories are not in Terraform state, so Terraform does not know they exist (drift).

**When to change.** Adopt them into Terraform with `terraform import` as part of regular housekeeping.

## 11. t3.large worker nodes

**Decision.** The node group uses 2 × t3.large, changed from t3.medium on December 15, 2026.

**Why.** On EKS, the VPC CNI gives every pod a real VPC IP address, so each instance type allows a fixed number of pods. A t3.medium allows 17 pods, so two gave 34 slots, but the platform needs about 50. Pods stayed Pending, Sealed Secrets could not start, and apps could not read their secrets. A t3.large allows 35 pods, so two give 70. The kind cluster used for building had no such limit, which hid the problem until EKS.

**Trade-off.** Roughly double the cost per node: about $0.10 per hour per t3.large against $0.05 for a t3.medium (estimate).

**When to change.** Turn on VPC CNI prefix delegation, which raises the limit to about 110 pods per node. Smaller nodes would then fit again.

# Runway operator guide

Last updated: December 15, 2026

This guide is for whoever runs Runway: starting it, checking it, responding to alerts and shutting it down. Commands are for bash (WSL Ubuntu). Region: `eu-central-1`. Repository: `~/platform-engineering/runway-platform`.

## What you need

- AWS CLI signed in to the Runway account (`aws sts get-caller-identity` shows it).
- `terraform`, `kubectl` and `git` installed.
- The Sealed Secrets key pair in `~/.runway-keys/` (`sealed-secrets.crt` and `sealed-secrets.key`). Set `RUNWAY_KEY_DIR` to use another folder.

> **Keep a copy of the Sealed Secrets key away from your laptop** (for example in a password manager). Without it, no new cluster can read the secrets stored in Git.

## 1. Start up (about 45 minutes)

The bootstrap stack in `bootstrap/` (state bucket, ECR, budget, CI role) is applied once and left running. Each session only builds `infra/`.

1. Check you are signed in to the right account:
   ```bash
   aws sts get-caller-identity
   ```
2. Build the network and cluster (about 15 to 20 minutes; about 59 resources):
   ```bash
   cd ~/platform-engineering/runway-platform/infra && terraform init && terraform apply
   ```
3. Connect kubectl and check the 2 nodes are `Ready`:
   ```bash
   aws eks update-kubeconfig --region eu-central-1 --name runway && kubectl get nodes
   ```
4. Bootstrap the platform. The script loads the Sealed Secrets key, installs ArgoCD, sets 60-second sync checks and applies the root app. It names the cluster it will use: check it is the EKS one before typing `y`.
   ```bash
   cd .. && ./scripts/bootstrap-cluster.sh eks
   ```
5. Wait until every application is `Synced` and `Healthy` (10 to 15 minutes; kube-prometheus-stack is the slowest):
   ```bash
   watch -n 15 kubectl -n argocd get applications
   ```

For a local cluster on kind, run `./scripts/bootstrap-cluster.sh kind` instead, and `./scripts/kind-ecr-login.sh` so kind can pull from ECR.

## 2. Daily checks

| Check | Command or place | Healthy looks like |
| --- | --- | --- |
| Applications | `kubectl -n argocd get applications` | All `Synced` and `Healthy` |
| Unhappy pods | `kubectl get pods -A \| grep -v -E "Running\|Completed"` | Only the header line |
| Disks | `kubectl get pvc -A` | All `Bound` |
| Service health | Grafana **Service Overview (RED)**, dev and production | Errors near 0%, p99 latency under 1 second |
| Alerts | Grafana **Alerting > Alert rules** | Nothing `Firing` |

### Opening Grafana

Start a tunnel in its own terminal and leave it open:

```bash
kubectl -n monitoring port-forward --address 0.0.0.0 svc/kps-grafana 3001:80
```

From WSL, open `http://<WSL address>:3001` in the Windows browser, where the address is the first one printed by `hostname -I`. From Git Bash on Windows, `http://localhost:3001` works. Sign in as `admin` with this password:

```bash
kubectl -n monitoring get secret grafana-admin -o jsonpath="{.data.admin-password}" | base64 -d; echo
```

## 3. When an alert fires

Each alert waits 5 minutes before firing (except where noted), names the service and environment in its labels, and links to a runbook in `docs/runbooks/`. Alertmanager currently sends alerts nowhere (a `null` receiver), so they show only in Grafana.

| Alert | Fires when | Start with |
| --- | --- | --- |
| ServiceDown | A monitored service stops answering | `kubectl -n <namespace> get pods` |
| HighErrorRate | Over 5% of requests return 5xx for 5 minutes | Recent commits in `runway-platform`, then Loki logs |
| HighLatencyP99 | The slowest 1% of requests take over 1 second for 5 minutes | Loki logs for slow calls between services |
| PodCrashLooping | A pod restarts more than 3 times in an hour | `kubectl -n <namespace> logs <pod> --previous` |
| NodeNotReady | A node stops reporting `Ready` | `kubectl describe node <node>` |
| DiskSpaceLow | A node's disk is nearly full | Grafana **Infrastructure (Node)** dashboard |

The general order: **what changed recently** (`git log --oneline -5`), then **where it fails** (Grafana Explore, Loki, `{namespace="dev"} | json | res_statusCode >= 500`), then **fix through Git**, usually with `git revert`.

## 4. Deploy, promote and roll back

- **Dev** updates by itself: when CI finishes in `runway-services`, a bot commits the new image tag to the dev overlay, and ArgoCD deploys it within about a minute.
- **Promote to production:** GitHub `runway-platform` > **Actions** > **Promote to production** > **Run workflow**, enter the service name (or `all`). It copies dev's image tag into the production overlay and commits it. Allow about 5 minutes before checking.
- **Roll back:** revert the commit that changed the overlay, then ask ArgoCD to check straight away:
  ```bash
  git revert --no-edit <commit> && git push
  kubectl -n argocd annotate application <service>-production argocd.argoproj.io/refresh=hard --overwrite
  ```
- **Check what a service answers:**
  ```bash
  kubectl -n <namespace> port-forward svc/<service> 3005:3000 >/dev/null 2>&1 & sleep 6; curl -s localhost:3005/; echo; kill $!
  ```

## 5. Shut down (do not skip, it costs about $0.35 an hour)

1. Destroy the cluster and network (about 15 minutes):
   ```bash
   cd ~/platform-engineering/runway-platform/infra && terraform destroy
   ```
2. Find disks that Kubernetes made and Terraform does not know about (unattached, tagged by Kubernetes):
   ```bash
   aws ec2 describe-volumes --region eu-central-1 --filters Name=status,Values=available Name=tag-key,Values=kubernetes.io/created-for/pvc/name --query "Volumes[].[VolumeId,Size,Tags[?Key=='kubernetes.io/created-for/pvc/name']|[0].Value]" --output table
   ```
   Delete each one with `aws ec2 delete-volume --region eu-central-1 --volume-id <id>`.
3. Check nothing expensive is left. Both commands should print nothing:
   ```bash
   aws ec2 describe-nat-gateways --region eu-central-1 --filter Name=state,Values=available,pending --query "NatGateways[].NatGatewayId" --output text
   aws elbv2 describe-load-balancers --region eu-central-1 --query "LoadBalancers[].LoadBalancerName" --output text
   ```

Do not destroy the `bootstrap/` stack.

## 6. Troubleshooting

ArgoCD tells you **that** something is wrong. The pod's **events** tell you **why**. Start with:

```bash
kubectl get pods -A | grep -v -E "Running|Completed"
kubectl -n <namespace> describe pod <pod> | tail -n 15
```

| Symptom | Cause | Fix |
| --- | --- | --- |
| Many pods `Pending`; events say `Too many pods` | Each node allows a fixed number of pods (17 on t3.medium, 35 on t3.large) | Use larger nodes (`node_instance_type` in `infra/variables.tf`) or enable VPC CNI prefix delegation |
| Apps show `CreateContainerConfigError` | A secret is missing, usually because the Sealed Secrets controller is not running | Fix the controller first (often the Pending problem above) |
| Disks `Pending` | Normal until a pod using the disk is scheduled (`WaitForFirstConsumer`) | Fix the pod; the disk follows |
| `ImagePullBackOff` with `not found` | The image tag in Git does not exist in ECR | Compare the tag with `aws ecr describe-images --repository-name runway/<service> --region eu-central-1`, then promote a tag that exists |
| Grafana `refused to connect` from WSL | The tunnel listens inside WSL only | Add `--address 0.0.0.0` and use the WSL address from `hostname -I` |
| `terraform output` shows nothing | `infra/` defines no outputs | Use `aws eks list-clusters --region eu-central-1`; the cluster is `runway` |

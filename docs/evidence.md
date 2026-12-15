# Runway evidence

Last updated: December 15, 2026

Screenshots taken while building and running Runway, in the order they happened. Screenshots 01 to 37 come from building on kind (a local cluster) between December 9 and 14, 2026, with the real AWS account and GitHub. Screenshots 38 to 40 come from the EKS run on December 15, 2026. The AWS account ID is blurred throughout.

## 1. Infrastructure

| # | Screenshot | What it shows |
| --- | --- | --- |
| 01 | [tfvars ignored](evidence/01-tfvars-ignored.png) | `.gitignore` keeps `*.tfvars` out of Git, so private values are never committed. |
| 02 | [Bootstrap apply](evidence/02-bootstrap-apply.png) | The bootstrap stack applied: 11 resources, including the ECR repositories, their lifecycle rules, the Terraform state bucket and the budget alert. |
| 03 | [Bootstrap verified](evidence/03-bootstrap-verify.png) | The state bucket has versioning enabled, and the three ECR repositories exist. |
| 04 | [State migrated](evidence/04-state-migrated.png) | Terraform state now lives in S3, and a fresh plan shows no changes. |
| 38 | [EKS: all apps healthy](evidence/38-eks-all-apps-healthy.png) | On EKS, every ArgoCD application is `Synced` and `Healthy` after the bootstrap. |

## 2. Delivery

| # | Screenshot | What it shows |
| --- | --- | --- |
| 11 | [CI green](evidence/11-ci-green.png) | The full pipeline passes: lint, tests, code scan, then build, image scan and push for each service. |
| 12 | [Image in ECR](evidence/12-ecr-images.png) | CI pushed the gateway image to ECR, tagged with its commit. |
| 13 | [Kustomize render](evidence/13-kustomize-render.png) | The production overlay renders with namespace `production`, 2 replicas and the image tag from Git. |
| 14 | [ArgoCD apps](evidence/14-argocd-all-apps.png) | Every application `Synced` and `Healthy`, created by the dev and production ApplicationSets. |
| 18 | [CI writes config](evidence/18-ci-update-config.png) | The `update-config` job runs after the builds, using a GitHub App token. |
| 19 | [Bot commit](evidence/19-bot-commit.png) | `runway-config-writer[bot]` commits the new dev tag to `runway-platform`, naming the source commit. |
| 20 | [Dev and production differ](evidence/20-dev-vs-prod-tags.png) | Dev runs the new image while production still runs the old one: nothing reaches production by itself. |
| 21 | [Promote run](evidence/21-promote-run.png) | The Promote to production workflow succeeds in 16 seconds. |
| 22 | [Production promoted](evidence/22-prod-promoted.png) | Production gateway now runs the same image tag as dev. |
| 23 | [Rollback with git revert](evidence/23-git-revert-rollback.png) | Reverting the promotion commit takes production back to the previous image. |
| 40 | [EKS: rollback](evidence/40-eks-rollback-production-v2.png) | On EKS, one `git revert` takes production payments from v3 back to v2. |

## 3. Developer experience

| # | Screenshot | What it shows |
| --- | --- | --- |
| 24 | [CI discovers services](evidence/24-ci-discover.png) | The `discover` job finds every service folder, so new services need no pipeline changes. |
| 25 | [Golden path](evidence/25-golden-path-run.png) | `./runway new-service payments` creates the service in both repositories and explains the next steps. |
| 26 | [CI creates the ECR repository](evidence/26-ci-creates-ecr-repo.png) | For a new service, CI creates its ECR repository with immutable tags, scan on push and a lifecycle rule. |
| 27 | [Payments running in dev](evidence/27-payments-dev-running.png) | The new service goes from `ImagePullBackOff` (before its first build) to `Running`, and answers. |
| 39 | [EKS: golden path](evidence/39-eks-golden-path-inventory.png) | On EKS, `inventory` goes from one command (06:57:24) to running and answering in dev (07:04:14), about 7 minutes. |

## 4. Observability

| # | Screenshot | What it shows |
| --- | --- | --- |
| 28 | [RED dashboard](evidence/28-grafana-red-payments.png) | The new payments service appears on the dashboard automatically, with no setup. |
| 29 | [Logs dashboard](evidence/29-grafana-logs.png) | Log volume per service, and no errors in the last 5 minutes. |
| 34 | [Incident on the dashboard](evidence/34-incident-dashboard.png) | After a bad release, gateway's error rate jumps to about 50% and p99 latency to 5 seconds. |
| 35 | [Alert firing](evidence/35-alerts-firing.png) | `HighErrorRate` fires, with its labels and a link to the runbook. |
| 36 | [Root cause in the logs](evidence/36-logs-root-cause.png) | Loki shows the failing requests all come from gateway calling `/orders`. |
| 37 | [Recovered](evidence/37-incident-recovered.png) | After the revert, errors return to 0% and latency drops back under 1 second. |

## 5. Security

| # | Screenshot | What it shows |
| --- | --- | --- |
| 05 | [OIDC provider conflict](evidence/05-oidc-conflict.png) | The first apply failed because the GitHub OIDC provider already existed in the account. The duplicate was resolved before applying again. |
| 06 | [OIDC role created](evidence/06-oidc-apply.png) | The CI role and its policy are created. |
| 07 | [OIDC trust policy](evidence/07-oidc-trust-policy.png) | The role only trusts the `runway-services` repository's `main` branch. |
| 08 | [Security gate blocks a build](evidence/08-security-gate-blocked.png) | Trivy finds a CRITICAL vulnerability (CVE-2026-137199 in `cross-spawn`) and stops the pipeline before any image is built. |
| 09 | [OIDC sign-in denied](evidence/09-oidc-denied.png) | CI could not sign in to AWS while the trust policy did not match. |
| 10 | [CloudTrail shows why](evidence/10-cloudtrail-sub-mismatch.png) | CloudTrail shows GitHub sent its subject with immutable IDs; the trust policy was updated to match. |
| 15 | [Sealed secret](evidence/15-sealed-secret.png) | The Postgres password is stored in Git only in encrypted form. |
| 16 | [Own sealing key](evidence/16-sealed-secrets-own-key.png) | The controller loads Runway's own key and unseals the secrets in dev and production. |
| 17 | [Secrets in use](evidence/17-dev-pods-health.png) | Pods run with the unsealed Postgres secret, and gateway reports healthy. |
| 30 | [Network policy tests](evidence/30-network-policy-tests.png) | A pod labelled gateway reaches product; an unknown pod times out; production cannot reach dev. |
| 31 | [RBAC checks](evidence/31-rbac-can-i.png) | Developers can read in both environments and port-forward in dev only; they cannot change anything or read production secrets. |
| 32 | [No API token in pods](evidence/32-no-api-token.png) | Service pods have no Kubernetes API token mounted, so a compromised pod cannot talk to the cluster. |
| 33 | [Bootstrap script](evidence/33-bootstrap-script.png) | One script prepares a new cluster in 5 steps: sealing key, ArgoCD, 60-second checks, registry access, root app. |

# Runway

Runway is an internal developer platform (IDP) on AWS that brings a new service to life, from zero to production. One command creates a service; a `git push` takes it to dev; one click takes it to production. No tickets, and no waiting on a platform team.

**Demo video:** [Runway demo on EKS (11 minutes 52 seconds)](https://drive.google.com/file/d/1axo4LQUNfP7qzbXYuWnJiIuFoTo5l3fT/view?usp=sharing)

## Architecture

```mermaid
flowchart TB
    dev(["Developer"])

    subgraph L3["3. Developer experience"]
        cli["./runway new-service name"]
        tpl["Service template<br/>code, tests, metrics, network rule"]
    end

    subgraph L2["2. Delivery"]
        svc[("runway-services repo<br/>application code")]
        ci["GitHub Actions CI<br/>lint, test, scan, build, scan, push"]
        ecr[("Amazon ECR<br/>immutable image tags")]
        plat[("runway-platform repo<br/>desired state")]
        promote["Promote workflow"]
        argo["ArgoCD<br/>app of apps, ApplicationSets"]
    end

    subgraph L1["1. Infrastructure, built with Terraform"]
        subgraph eks["EKS cluster: 2 x t3.large across 2 availability zones"]
            devns["dev namespace"]
            prodns["production namespace"]
        end
    end

    subgraph L4["4. Observability, in the monitoring namespace"]
        prom["Prometheus and Alertmanager<br/>6 alerts"]
        loki["Loki and Alloy<br/>logs"]
        graf["Grafana<br/>dashboards, alerts, runbook links"]
    end

    subgraph L5["5. Security"]
        oidc["GitHub OIDC role<br/>no stored AWS keys"]
        sealed["Sealed Secrets"]
        netpol["Network policies and RBAC"]
    end

    dev --> cli --> tpl
    tpl --> svc
    tpl --> plat
    dev -->|git push| svc
    svc --> ci
    ci -->|image| ecr
    ci -->|bot writes the dev tag| plat
    promote -->|copies the tag to production| plat
    plat --> argo
    argo --> devns
    argo --> prodns
    ecr -.->|nodes pull images| devns
    ecr -.->|nodes pull images| prodns
    devns -.->|metrics| prom
    prodns -.->|metrics| prom
    devns -.->|logs| loki
    prodns -.->|logs| loki
    prom --> graf
    loki --> graf
    oidc -.->|short-lived credentials| ci
    sealed -.->|decrypts secrets in the cluster| eks
    netpol -.->|dev and production kept apart| eks
```

A change always flows the same way: code is pushed to `runway-services`, CI tests, scans and builds it once, a bot records the new image tag for dev in `runway-platform`, and ArgoCD makes the cluster match Git. Production changes only when someone promotes, which copies the same tag. Both environments send metrics and logs to the monitoring stack.

## The five layers

| Layer | What it does | Tools |
| --- | --- | --- |
| 1. Infrastructure | Network and cluster, built and destroyed on demand | Terraform, VPC (2 availability zones, one NAT gateway), EKS 1.37 |
| 2. Delivery | Every change goes through Git; build once, promote by tag | GitHub Actions, Trivy, ECR, ArgoCD 3.6.6, Kustomize |
| 3. Developer experience | A new service in one command, running in dev in about 7 minutes | `runway` CLI, service template |
| 4. Observability | Dashboards, logs and alerts, each alert linked to a runbook | Prometheus, Grafana, Alertmanager, Loki, Alloy |
| 5. Security | Scanned images, no stored keys, sealed secrets, locked network, read-only access | Trivy, GitHub OIDC, Sealed Secrets, network policies, RBAC |

## What the demo shows

| Flow | Result on EKS, December 15, 2026 |
| --- | --- |
| Golden path: create `inventory` | Command to running in dev in about 7 minutes |
| Code to production | Change pushed, reached dev automatically, promoted to production with one click |
| Incident | Bad config released on purpose; errors on the dashboard after about 3 minutes, alerts after about 9, fixed with `git revert`, recovered in about 3 |
| Rollback | Production release undone with one `git revert`; nothing rebuilt |

## Documentation

| Document | For |
| --- | --- |
| [Developer guide](docs/developer-guide.md) | Creating, shipping, promoting and rolling back a service |
| [Operator guide](docs/operator-guide.md) | Starting, checking, responding to alerts, shutting down, troubleshooting |
| [Design decisions](docs/design-decisions.md) | What was chosen, why, the trade-offs, and when to change |
| [Cost estimate](docs/cost-estimate.md) | About $0.35 an hour while running; under $1 a month when destroyed (estimates) |
| [Runbooks](docs/runbooks/) | What to do when each alert fires |
| [Evidence](docs/evidence.md) | 40 screenshots, by layer, showing each part working |

## Repository layout

| Path | Contents |
| --- | --- |
| `bootstrap/` | Terraform applied once: state bucket, ECR, budget alert, CI OIDC role |
| `infra/` | Terraform for the VPC and EKS cluster, applied each session |
| `gitops/argocd/` | The root ArgoCD app and ApplicationSets |
| `gitops/apps/` | One folder per service, with `base` and `overlays/dev` and `overlays/production` |
| `gitops/platform/` | Monitoring, network policies, RBAC, Sealed Secrets |
| `templates/service/` | The template every new service is copied from |
| `scripts/` | `bootstrap-cluster.sh` (prepares a new cluster) and `kind-ecr-login.sh` |
| `runway` | The developer CLI |
| `.github/workflows/` | The Promote to production workflow |
| `docs/` | Guides, decisions, cost estimate, runbooks |

Application code lives in the companion repository, [runway-services](https://github.com/Thormie-Harshey/runway-services).

## Quick start

To run Runway yourself, follow the [operator guide](docs/operator-guide.md): apply `infra/`, run `./scripts/bootstrap-cluster.sh eks`, and wait for ArgoCD to show everything `Synced` and `Healthy`. Destroy it afterwards; it costs about $0.35 an hour.

To build a service on it, follow the [developer guide](docs/developer-guide.md), starting with `./runway new-service <name>`.

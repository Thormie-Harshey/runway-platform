# Runway developer guide

Last updated: December 15, 2026

This guide is for developers building services on Runway. You need Git and a terminal. You do not need AWS or Kubernetes knowledge to ship code.

## The short version

| You want to | You do |
| --- | --- |
| Create a new service | `./runway new-service <name>` |
| Ship a change to dev | `git push` to `runway-services` |
| Ship a change to production | Click **Promote to production** in GitHub Actions |
| Undo a production release | `git revert` the promotion commit |

Everything else (testing, scanning, building, deploying, monitoring) happens for you.

## 1. Create a service

From the `runway-platform` repository:

```bash
cd ~/platform-engineering/runway-platform && ./runway new-service <name>
```

Use lowercase letters, numbers and hyphens (for example `inventory`). The command copies the service template: your code goes into `runway-services/services/<name>/`, and its deployment files into `runway-platform/gitops/apps/<name>/`. Both are pushed for you.

About 7 minutes later, your service is running in dev. Until CI's first build finishes, its pod shows `ImagePullBackOff`; that is expected.

**What you get from the template, for free:**

- A working Node.js service with `/health` and `/metrics` endpoints and a test file (`app.test.js`).
- Logs written as JSON, so they can be searched in Grafana.
- A hardened container image, scanned twice in CI.
- Its own ECR repository, created by CI with immutable tags.
- Monitoring: it appears on the Grafana dashboard and is covered by the alerts automatically.
- A network rule that lets only monitoring reach it (see section 6).

## 2. Ship a change to dev

Change your code in `runway-services/services/<name>/`, then commit and push to `main`:

```bash
git add . && git commit -m "<service>: what changed" && git push
```

CI then runs, in order: lint, tests, code scan (Trivy), image build, image scan (Trivy), push to ECR. If any step fails, nothing is deployed. When it passes, a bot commits the new image tag to your service's dev settings in `runway-platform`, and ArgoCD deploys it within about a minute.

Follow progress in GitHub **`runway-services` > Actions**.

## 3. Ship to production

Nothing reaches production by itself. When you are happy with dev:

1. Open GitHub **`runway-platform` > Actions > Promote to production**.
2. Click **Run workflow** and enter your service name.
3. Wait about 5 minutes.

Production then runs **the same image** you tested in dev. Nothing is rebuilt. The promotion is a Git commit named `production: promote <service> from dev`.

## 4. Roll back

To undo a production release, revert its promotion commit in `runway-platform`:

```bash
cd ~/platform-engineering/runway-platform && git pull && git log --oneline --grep="production: promote <service>" -3
git revert --no-edit <commit> && git push
```

ArgoCD puts the previous version back within a few minutes. The revert is a new commit, so the history shows what happened and why.

## 5. See your service

| What | Where |
| --- | --- |
| Is it running? | `kubectl -n dev get pods -l app=<name>` |
| What does it answer? (dev only) | `kubectl -n dev port-forward svc/<name> 3003:3000 >/dev/null 2>&1 & sleep 6; curl -s localhost:3003/; echo; kill $!` |
| Requests, errors, speed | Grafana **Service Overview (RED)**, choose dev or production |
| Logs | Grafana **Explore**, data source **Loki**, **Code** mode: `{namespace="dev"} \|= "<name>"` |
| Alerts | Grafana **Alerting > Alert rules** |

Calls to `/health` and `/metrics` are left out of the dashboard and logs, so they show only real traffic.

**Your access in the cluster:**

| | dev | production |
| --- | --- | --- |
| Read pods, logs, services | Yes | Yes |
| Port-forward to a service | Yes | No |
| Change anything directly | No | No |

Every change goes through Git, so it is reviewed, recorded and can be reverted. Secrets are not readable with this access.

## 6. Let other services call yours

By default, only monitoring can reach a new service: the network is locked, and each service has its own rule. To let another service call yours, edit `gitops/apps/<name>/base/networkpolicy.yaml` in `runway-platform` and add the caller under `from`. For example, to allow `gateway` (the last three lines are new):

```yaml
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: monitoring
        - podSelector:
            matchLabels:
              app: gateway
```

Each item under `from` is another allowed caller. Keep the monitoring entry, or your service will disappear from the dashboards and the `ServiceDown` alert will fire. Commit and push; ArgoCD applies it to dev. Rules only allow callers from the same environment, so dev can never reach production.

## 7. Add a secret

Never commit a plain secret. Seal it first; only the cluster can open a sealed secret.

1. Write the secret to a file outside the repository (for example `/tmp/secret.yaml`) as a normal Kubernetes Secret in the `dev` namespace.
2. Seal it:
   ```bash
   kubeseal --format yaml < /tmp/secret.yaml > gitops/apps/<name>/overlays/dev/sealed-secret.yaml
   ```
3. Add the new file to that folder's `kustomization.yaml`, delete `/tmp/secret.yaml`, then commit and push.

A secret sealed for `dev` only works in `dev`. Seal it again, with `namespace: production`, for production.

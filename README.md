# Campus job board: production platform

CSS4003 DevOps 2 final project by Artur Sapashev, variant `dv-artur-sapashev-2135`.

A small FastAPI service where students find campus jobs, and everything needed to run it in production on AWS: network, a two-node k3s cluster, self-hosted MySQL, secrets, backups, monitoring, logging, CI/CD and Terraform.

The app started from the [course template](https://github.com/weeebdev-edu/css4003-final-project). The platform around it is this project.

- Report: [docs/REPORT.md](docs/REPORT.md)
- Decisions: [docs/adr](docs/adr)
- Demo video, 5 minutes: [watch on Google Drive](https://drive.google.com/file/d/11PN1qrRjeQzEO9OIw86YvucRRISVtrIz/view?usp=sharing)

## Architecture

```mermaid
flowchart TB
  user([Students]) -->|80 / 443| traefik
  dev([Developer]) -->|pull request, tag| gh[GitHub Actions]
  gh -->|OIDC, push image| ecr[(ECR)]
  gh -->|OIDC, SSM deploy document| server

  subgraph vpc["VPC 10.46.0.0/16"]
    subgraph public["Public subnet 10.46.1.0/24"]
      subgraph server["k3s server 10.46.1.10"]
        traefik[Traefik ingress] --> app1[app pods]
        eso[External Secrets]
        mon[Prometheus + Grafana]
      end
    end
    subgraph private["Private subnet 10.46.11.0/24, no public IPs"]
      agent["k3s agent 10.46.11.20<br/>app pods"]
      db[("MySQL 10.46.11.10")]
    end
  end

  traefik --> agent
  app1 -->|app_rw, 3306| db
  agent -->|app_rw, 3306| db
  mon -->|app_ro, exporter| db
  db -->|daily 02:36 UTC, kept 30 days| s3[(S3 backups)]
  ssm[(SSM Parameter Store)] --> eso
  server & agent -->|Fluent Bit| cw[(CloudWatch Logs, 14 days)]
```

Only the k3s server has a public IP, and only ports 80 and 443 are open. There is no SSH: shell access goes through AWS Session Manager. The private subnet reaches the internet through the k3s server, which does NAT.

## Repository

| Path | What is inside |
|---|---|
| `app/`, `tests/` | The service |
| `db/` | Table, users, password policy, password rotation |
| `infra/` | Terraform, and `infra/bootstrap/` with the first-boot scripts of the VMs |
| `k8s/` | Manifests (Kustomize): `platform`, `observability`, `app` with `staging` and `prod` overlays |
| `ops/` | Backup, restore, health check, deploy, secret rotation, tunnels |
| `.github/workflows/` | `ci` (pull requests), `cd` (staging), `release` (prod), `deploy` (shared, also rollback) |

## Run it locally

```bash
cp .env.example .env
docker compose up --build --wait
bash ops/healthcheck.sh http://localhost:8000
```

## Deploy from zero

You need Terraform 1.11+, AWS CLI v2, the Session Manager plugin and Git Bash or Linux.

```bash
export AWS_PROFILE=dv2135
bash ops/tf-backend.sh                                  # once: bucket for Terraform state
cp infra/terraform.tfvars.example infra/terraform.tfvars # then fill it in
terraform -chdir=infra init -backend-config=backend.hcl
terraform -chdir=infra apply
bash ops/github-setup.sh                                 # GitHub variables, environments, protection of main
```

The VMs configure themselves in about 10 minutes. Then run the `cd` workflow (`gh workflow run cd.yml`) to fill staging, and push a `v*` tag for production. `terraform -chdir=infra destroy` removes everything, backups included.

## Release and roll back

| What | How |
|---|---|
| Staging | Merge a pull request. `cd` builds the image, tags it with the commit SHA and deploys it to `/staging` |
| Production | `git tag v1.2.3 && git push origin v1.2.3`, then approve the run. The staging image gets the version tag; nothing is rebuilt |
| Roll back | Actions → **deploy** → Run workflow → `prod` and an older tag, or `gh workflow run deploy.yml -f environment=prod -f tag=v1.0.0` |
| Emergency | `bash ops/ssm-run.sh k3s-server 'k3s kubectl -n dv-artur-sapashev-2135-prod rollout undo deploy/dv-artur-sapashev-2135-app'` |

A deploy that does not become ready goes back to the previous version by itself.

## The app is down: where to look

Work from the outside in. `P=dv-artur-sapashev-2135`.

| Step | Command |
|---|---|
| 1. What do users see? | `bash ops/healthcheck.sh http://IP` |
| 2. Are nodes and pods fine? | `bash ops/ssm-run.sh k3s-server "k3s kubectl get nodes; k3s kubectl get pods -A -o wide"` |
| 3. Why does a pod not start? | `bash ops/ssm-run.sh k3s-server "k3s kubectl -n $P-prod describe pod -l app=$P-app \| tail -20"` |
| 4. What does the app say? | `bash ops/ssm-run.sh k3s-server "k3s kubectl -n $P-prod logs -l app=$P-app --tail=50"` |
| 5. Is MySQL up and listening? | `bash ops/ssm-run.sh db "systemctl status mysql --no-pager; ss -ltnp \| grep 3306; journalctl -u mysql -n 30 --no-pager"` |
| 6. Does k3s itself work? | `bash ops/ssm-run.sh k3s-server "journalctl -u k3s -n 50 --no-pager"` |
| 7. Did a VM fail at first boot? | `bash ops/ssm-run.sh db "tail -50 /var/log/cloud-init-output.log"` |

How to read the probes: `/healthz` fails when the process is dead, `/readyz` fails when MySQL or S3 is unreachable. If `/healthz` is fine and `/readyz` is not, go straight to step 5.

## Monitoring and logs

```bash
bash ops/tunnel.sh grafana      # http://localhost:13000, user admin
bash ops/tunnel.sh prometheus   # http://localhost:9090/alerts
```

The Grafana password is in SSM Parameter Store, `/dv-artur-sapashev-2135/grafana/admin`.

Every response has an `x-request-id` header. To follow one request from the ingress to the app, run this in CloudWatch Logs Insights on the group `/dv-artur-sapashev-2135/pods`:

```
fields @timestamp, kubernetes.pod_name, msg, path, RequestPath, status, DownstreamStatus, duration_ms
| filter @message like "PUT-THE-ID-HERE"
| sort @timestamp asc
```

## Database operations

```bash
bash ops/ssm-run.sh db "bash /opt/campus-platform/ops/backup.sh"                # extra backup
bash ops/ssm-run.sh db "bash /opt/campus-platform/ops/restore.sh --yes latest"  # replaces current tables
bash ops/rotate-secret.sh prod                                                  # new app_rw password, no downtime
```

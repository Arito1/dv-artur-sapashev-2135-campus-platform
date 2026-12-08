# CSS4003 · Final Project Report

| | |
|---|---|
| Student | Artur Sapashev, group 2 |
| Repository | https://github.com/Arito1/dv-artur-sapashev-2135-campus-platform |
| Final commit / tag | [`final`](https://github.com/Arito1/dv-artur-sapashev-2135-campus-platform/tree/final) |
| Track | AWS, own account, eu-north-1 |
| Demo video | [Google Drive, 5 minutes](https://drive.google.com/file/d/11PN1qrRjeQzEO9OIw86YvucRRISVtrIz/view?usp=sharing) |
| Live URL | http://13.63.205.111 |

## 0. My variant

| Field | My value | Where it is applied |
|---|---|---|
| theme | Campus job board | `k8s/app/base/kustomization.yaml` (APP_NAME), `app/db.py` (company, job_type, salary_kzt) |
| resource_prefix | dv-artur-sapashev-2135 | `infra/variables.tf`, every manifest in `k8s/` |
| vpc_cidr | 10.46.0.0/16 | `infra/variables.tf`, `infra/network.tf` |
| db_engine | mysql | `infra/bootstrap/db.sh` |
| clickhouse_required | no | not deployed |
| cluster | k3s-2-nodes | `infra/compute.tf`, `infra/bootstrap/k3s-*.sh` |
| logging_stack | cloud-logging-fluentbit | `k8s/observability/fluent-bit.yaml` |
| password_min_length | 13 | `db/init.sh`, `ops/password-policy-check.sh`, `k8s/app/base/kustomization.yaml` |
| password_require_symbol | yes | `db/init.sh`, `ops/password-policy-check.sh` |
| hpa_cpu_target | 70 | `k8s/app/base/scaling.yaml` |
| alert_error_rate_pct | 4 | `k8s/observability/config/alerts.yml` |
| alert_p95_ms | 600 | `k8s/observability/config/alerts.yml` |
| backup_cron_utc | 36 2 * * * | `infra/bootstrap/db.sh` |
| backup_retention_days | 30 | `infra/variables.tf`, `infra/storage.tf` |

## 1. Architecture

The diagram is in the [README](../README.md#architecture).

Users reach Traefik on the k3s server, the only VM with a public IP. App pods run on both nodes. MySQL runs on its own VM in the private subnet, so draining a node never touches the data. GitHub Actions does not talk to Kubernetes: it pushes an image to ECR and starts one SSM document that deploys it. Prometheus and Grafana run in the cluster and are opened only through an SSM tunnel.

## 2. Linux operations

- Scripts with `set -euo pipefail`, usage text and non-zero exit codes: [backup.sh](../ops/backup.sh), [restore.sh](../ops/restore.sh), [healthcheck.sh](../ops/healthcheck.sh)
- Schedule: cron on the DB VM, written by [db.sh](../infra/bootstrap/db.sh)
- VM bootstrap: [user data](../infra/bootstrap/user-data.sh.tftpl) clones this repository and runs the script for the VM's role. Nothing is typed by hand
- Troubleshooting: [README](../README.md#the-app-is-down-where-to-look)

```
$ cat /etc/cron.d/campus-backup
36 2 * * * root bash /opt/campus-platform/ops/backup.sh 2>&1 | logger -t campus-backup
```

The rebuilt VM got the same line from the bootstrap script. Section 7 shows a run of this script and a restore from its dump.

## 3. Git workflow

- `main` is protected by [github-setup.sh](../ops/github-setup.sh): pull request required, six required checks, no force-push, admins included
- [Merged pull requests](https://github.com/Arito1/dv-artur-sapashev-2135-campus-platform/pulls?q=is%3Apr+is%3Amerged), each from its own branch, with conventional commits. The first eight issues are closed by them
- [Releases](https://github.com/Arito1/dv-artur-sapashev-2135-campus-platform/releases) and [CHANGELOG](../CHANGELOG.md)
- gitleaks on the full history: `no leaks found`. The `secrets` job repeats this on every pull request

## 4. Cloud and network

| Subnet | CIDR | What is in it |
|---|---|---|
| public | 10.46.1.0/24 | k3s server 10.46.1.10 |
| private, no public IPs | 10.46.11.0/24 | MySQL 10.46.11.10, k3s agent 10.46.11.20 |

| Rule (inbound) | Source | Port | Why |
|---|---|---|---|
| web | 0.0.0.0/0 | 80, 443 | Users. The same rule lets the private subnet's web traffic in for NAT |
| nodes | the nodes' own security group | all | k3s API, VXLAN, kubelet |
| mysql | nodes' security group | 3306 | Only cluster nodes can open the database |
| node-exporter | nodes' security group | 9100 | Prometheus |

There is no SSH rule at all. Shell access goes through SSM. From my laptop ([full output](evidence/aws/network.txt)):

```
10.46.11.10:3306    FAILED (timeout or refused)
13.51.202.145:3306  FAILED (timeout or refused)
13.51.202.145:22    FAILED (timeout or refused)
13.51.202.145:6443  FAILED (timeout or refused)
13.51.202.145:80    open
```

No keys on the VMs, only instance roles:

```
[k3s-server] arn:aws:sts::533206544180:assumed-role/dv-artur-sapashev-2135-node/i-0a7e7491400b0f940
[db]         arn:aws:sts::533206544180:assumed-role/dv-artur-sapashev-2135-db/i-02f2abec53db48333
ls: cannot access '/root/.aws/credentials': No such file or directory
```

## 5. Docker and registry

[Dockerfile](../Dockerfile): multi-stage, 90.2 MB compressed. Inside a production pod:

```
uid=10001(app) gid=10001(app) groups=10001(app)
touch: cannot touch '/x': Read-only file system
```

ECR tags are immutable, and `latest` is never used ([full output](evidence/aws/registry-secrets.txt)). The release tag points to the same image that was tested on staging:

```
v0.1.0  b3147f5b0aa4831600292ee0e2fe0f1d09b71626  sha256:067fdb36...
v0.2.0  fbb0931e8430d2a8e3644892a079bd686e94d818  sha256:5ff045ff...
```

`docker compose up --build --wait` still runs the app with MySQL locally.

![Production](evidence/aws/app-prod.png)

## 6. Orchestration

```
NAME                            STATUS   ROLES           VERSION        INTERNAL-IP   OS-IMAGE
dv-artur-sapashev-2135-agent    Ready    <none>          v1.37.3+k3s1   10.46.11.20   Ubuntu 26.04.1 LTS
dv-artur-sapashev-2135-server   Ready    control-plane   v1.37.3+k3s1   10.46.1.10    Ubuntu 26.04.1 LTS
```

- Manifests: [k8s/](../k8s). All resources: [resources.txt](evidence/aws/resources.txt)
- [Deployment](../k8s/app/base/deployment.yaml): 2 replicas, requests 100m / 160Mi, limits 500m / 320Mi, liveness on `/healthz`, readiness on `/readyz`

**HPA at 70 % CPU** ([full output](evidence/aws/hpa.txt)). 24 threads for 150 s, sent from inside the VPC:

```
12:22:08  cpu: 11%/70%   replicas 3
12:23:45  cpu: 405%/70%  replicas 6
http://10.46.1.10/api/items for 150s: {200: 77213}
```

It started at 3 because of an earlier test from my laptop, which took it from 2 to 3. In that test 537 of 5177 requests timed out on the way from my home network. The same test from inside the VPC had no errors, so I moved the load generator there.

**Node failure drill** ([full output](evidence/aws/node-drain.txt)). `kubectl drain` of the agent under load: its three production pods moved to the server.

```
node/dv-artur-sapashev-2135-agent drained
http://10.46.1.10/api/items for 120s: {200: 22931}
```

**Rolling update and rollback.**

Six threads called `/info` and `/api/items` from my laptop all the time, so every answer showed which version served it ([full output](evidence/aws/rollout.txt)):

| Change in production | Old version answered | New version answered | Errors |
|---|---|---|---|
| Rollback v0.2.0 to v0.1.0, `deploy` workflow | 2940 | 322 | 0 |
| Release v0.1.0 to v1.0.0 | 4486 | 432 | 0 |

The rollback job took 25 seconds after the approval. It deploys an image that is already in ECR, so nothing is rebuilt.

## 7. Database: roles, policy, backups

MySQL 8.4.13 on its own VM in the private subnet. Users and grants come from [init.sh](../db/init.sh) ([full output](evidence/aws/db-roles.txt)):

```
GRANT SELECT, INSERT, UPDATE, DELETE ON `campus`.* TO `app_rw`@`10.46.%`
GRANT SELECT ON `campus`.* TO `app_ro`@`10.46.%`
GRANT ALL PRIVILEGES ON `campus`.* TO `admin`@`localhost`

[app_ro] INSERT INTO items ...   ERROR 1142: INSERT command denied to user 'app_ro'
[app_rw] DROP TABLE items        ERROR 1142: DROP command denied to user 'app_rw'
```

Password policy in MySQL (`validate_password.length = 13`, `special_char_count = 1`) and in the app:

```
CREATE USER weak1 IDENTIFIED BY "Campus-Jobs1"      ERROR 1819: does not satisfy the current policy   (12 characters)
CREATE USER weak2 IDENTIFIED BY "CampusJobs2026x"   ERROR 1819: does not satisfy the current policy   (no symbol)
POST /api/admin/check-password  Campus-Jobs1  -> ok: false
POST /api/admin/check-password  Campus-Jobs12 -> ok: true
```

Backup, data loss and restore ([full output](evidence/aws/backup-restore.txt)):

```
backup OK: s3://dv-artur-sapashev-2135-backups-533206544180/mysql/campus/campus-20261208T121252Z.sql.gz (979 bytes)
DELETE FROM items   -> API: []
restore OK: mysql/campus/campus-20261208T121252Z.sql.gz -> campus (3 jobs)
lifecycle: dv-artur-sapashev-2135-expire-backups  Enabled  30 days
```

ClickHouse is not part of my variant.

## 8. Secret management

All nine secrets are SecureString parameters under `/dv-artur-sapashev-2135/` ([list without values](evidence/aws/registry-secrets.txt)). External Secrets Operator copies them into Kubernetes Secrets, and pods read them as files (`DB_PASSWORD_FILE=/run/secrets/app/DB_PASSWORD`). Terraform generates the first values as ephemeral, so they are not in the state.

Rotation of the production `app_rw` password under load ([full output](evidence/aws/rotation.txt)):

```
/dv-artur-sapashev-2135/db/app_rw  SecureString  version 1 -> 2
deployment "dv-artur-sapashev-2135-app" successfully rolled out
old password of app_rw discarded
total 2232 requests, errors 0
```

Nothing is in git (gitleaks) or in the image: Trivy scans it for secrets too, and all configuration arrives at run time.

## 9. Security checks

| Gate | Tool | Job in [ci.yml](../.github/workflows/ci.yml) | Blocking |
|---|---|---|---|
| Secrets | gitleaks | `secrets` | yes |
| Image | Trivy, HIGH and CRITICAL | `image` | yes |
| Dependencies | pip-audit | `dependencies` | yes |
| IaC | Trivy config | `iac` | yes |
| Password policy | [password-policy-check.sh](../ops/password-policy-check.sh) | `password-policy` | yes |

[Pull request 17](https://github.com/Arito1/dv-artur-sapashev-2135-campus-platform/pull/17) pinned a vulnerable python-multipart on purpose. Two gates failed and the merge was blocked. The second commit fixed it.

![Blocked pull request](evidence/aws/pr-blocked.png)

Four accepted Trivy exceptions, each with a reason: [.trivyignore.yaml](../.trivyignore.yaml).

## 10. Monitoring

All 13 targets are up: app pods, nodes, the DB VM, MySQL and kube-state-metrics ([list](evidence/aws/prometheus-targets.txt)).

Dashboard: [campus-dashboard.json](../k8s/observability/config/campus-dashboard.json). The load test, the HPA and the alert below are all visible in it:

![Grafana](evidence/aws/grafana.png)

[Five alert rules](../k8s/observability/config/alerts.yml): 5xx share above 4 %, p95 above 600 ms, MySQL down, pod restarting, disk almost full.

To fire one, I renamed the `items` table of the staging database while sending requests. All of them failed with 500, and `HighErrorRate` fired. Then I renamed the table back.

![Alert](evidence/aws/alert-firing.png)

## 11. Logging

Fluent Bit ships the logs of all pods to the CloudWatch group `/dv-artur-sapashev-2135/pods`. Retention is 14 days: enough to review an incident, and it stays inside the free 5 GB.

One request followed by its id, from the app to the ingress ([full output](evidence/aws/logs.txt)):

```
filter @message like "trace-1796732242" | sort @timestamp asc

12:17:25.904  app      msg="job created"  job_id=4
12:17:25.905  app      msg="request"      POST /api/items  201  9.5 ms
12:17:25.906  traefik  RequestPath=/api/items  DownstreamStatus=201
```

## 12. CI/CD

- [ci.yml](../.github/workflows/ci.yml) on every pull request: [example run](https://github.com/Arito1/dv-artur-sapashev-2135-campus-platform/actions/runs/48052667255)
- [cd.yml](../.github/workflows/cd.yml) on merge to `main`, build, push with the SHA tag, deploy to staging: [example run](https://github.com/Arito1/dv-artur-sapashev-2135-campus-platform/actions/runs/48052873842)
- [release.yml](../.github/workflows/release.yml) on a `v*` tag, waits for approval, then deploys to production: [example run](https://github.com/Arito1/dv-artur-sapashev-2135-campus-platform/actions/runs/48050349742)
- Rollback: one run of [deploy.yml](../.github/workflows/deploy.yml) with an older tag. Proof is in section 6
- Cloud login: GitHub OIDC. The role trusts only the `staging` and `prod` environments of this repository. There are no AWS keys in GitHub

![Release waits for approval](evidence/aws/release-approval.png)

## 13. Infrastructure as code

- [infra/](../infra): network, firewall, compute, storage, secrets, IAM, GitHub role, budget. 54 resources
- State: a versioned private S3 bucket with locking, created by [tf-backend.sh](../ops/tf-backend.sh)
- `terraform plan` after apply: `No changes. Your infrastructure matches the configuration.`

**Rebuilt from zero** on 2026-12-08 ([full output](evidence/aws/rebuild.txt)):

| Step | Time, UTC | Result |
|---|---|---|
| `terraform destroy` | 20:00:47 to 20:04:40 | 53 resources destroyed. No VMs, volumes, IPs or parameters left, only the state bucket |
| `terraform apply` | 20:05:30 to 20:06:44 | VMs, network, buckets and secrets created |
| First boot | by 20:08:04 | Both nodes `Ready`, MySQL VM set up, nobody logged in |
| `gh workflow run cd.yml` | by 20:09:53 | Staging answers on the new address |

Two details. The GitHub OIDC provider can exist only once per AWS account, and my other course project uses it too, so I took it out of the state before the destroy and imported it back. My first import failed because the buckets did not exist yet, so the GitHub role was created by a second, two-resource apply. The public IP and instance ids changed, so the outputs in sections 4 to 11 show the first build.

## 14. Decisions

| # | Decision | Alternatives | Why |
|---|---|---|---|
| [0001](adr/0001-k3s-on-two-vms.md) | k3s on two VMs | EKS, three-node HA | Fits the credits, survives losing the agent |
| [0002](adr/0002-mysql-on-its-own-vm.md) | MySQL on its own VM | StatefulSet | Draining a node does not stop the database |
| [0003](adr/0003-secrets-ssm-and-external-secrets.md) | SSM and External Secrets | Secrets Manager, Sealed Secrets | Free, rotatable, nothing in git |
| [0004](adr/0004-backups-mysqldump-to-s3.md) | Nightly mysqldump to S3 | EBS snapshots, binary logs | Simple restore, one command |
| [0005](adr/0005-logging-fluent-bit-cloudwatch.md) | Fluent Bit to CloudWatch | Loki | Logs survive the cluster |
| [0006](adr/0006-deploy-through-ssm.md) | Deploy through an SSM document | kubectl from GitHub, Argo CD | The Kubernetes API stays closed |

## 15. Cost and teardown

On-demand prices for eu-north-1 from the AWS Price List API, 730 hours a month:

| Item | USD a month |
|---|---|
| m7i-flex.large, $0.10175 an hour | 74.28 |
| 2 x t3.small, $0.0216 an hour each | 31.54 |
| 70 GB of gp3, $0.0836 per GB | 5.85 |
| One public IPv4 address, $0.005 an hour | 3.65 |
| S3, ECR, CloudWatch Logs at this size | under 1 |
| **Total** | **about 116, or 3.80 a day** |

It is paid from Free Plan credits. A 20 USD budget sends e-mails at 50, 80 and 100 %.

After grading I run `terraform destroy` again, then delete the state bucket by hand. The rebuild in section 13 shows that destroy leaves nothing else that costs money.

## 16. Reflection

- **Hardest:** AWS. My account allows only 5 vCPUs in Frankfurt and the platform needs 6, so I moved everything to Stockholm. The region is a variable in Terraform, so this was a small change
- **Learned:** test recovery, do not only write it. Restoring a backup, draining a node and rebuilding the platform showed me what really works
- **Next:** a domain with HTTPS, then a MySQL replica, because the database is still a single VM

# Changelog

Versions follow [semver](https://semver.org). Every version is a git tag, a GitHub Release and an image tag in ECR.

## Unreleased

## 1.0.0 - 2026-12-08

- The staging deploy can be started by hand, which a rebuilt platform with an empty registry needs
- The Grafana tunnel uses local port 13000, so it does not clash with other projects on 3000

## 0.2.0 - 2026-12-08

- Filter job postings by type: `GET /api/items?job_type=internship`
- `/staging/metrics` is closed from the internet, like `/metrics` already was
- README, architecture decisions, and a script for the GitHub settings

## 0.1.0 - 2026-12-08

- Campus job board: company, job type and salary for every posting, and a home page with open positions
- MySQL with `admin`, `app_rw` and `app_ro`, and a 13-character password policy
- Terraform for the whole AWS platform
- k3s manifests for staging and production
- CI security gates, CD to staging, releases with approval
- Backups, restore and password rotation without downtime
- Prometheus, Grafana, alerts, and pod logs in CloudWatch

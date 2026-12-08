# 0006. CI/CD deploys through an SSM document

**Status:** accepted

**Context.** GitHub Actions must deploy to the cluster without long-lived keys and without opening the Kubernetes API to the internet.

**Decision.** Actions gets short-lived AWS credentials through OIDC, only for jobs in the `staging` and `prod` environments. That role can push images and run one SSM document, which deploys a commit that is already on `main`.

**Alternatives.** kubectl from GitHub: needs port 6443 open and a kubeconfig in GitHub secrets. Argo CD: good, but another system to run on a small node. A self-hosted runner: risky with a public repository.

**Consequences.** A leaked workflow token cannot run arbitrary commands on the server. One role serves both environments, so the approval for `prod` is enforced by GitHub, not by AWS.

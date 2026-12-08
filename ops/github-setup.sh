#!/usr/bin/env bash
# GitHub settings that Terraform does not manage: deploy variables, the two environments
# and the protection of main. Safe to re-run, for example after the platform was rebuilt.
set -euo pipefail
export MSYS_NO_PATHCONV=1
cd "$(dirname "$0")/.."

repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
me=$(gh api user --jq .id)
api() { gh api --silent --method "$1" "repos/$repo/$2" --input -; }

# Not secrets: the role can only be assumed by this repository through OIDC.
terraform -chdir=infra output -no-color github_variables |
  sed -nE 's/^ *"([A-Z_]+)" = "(.*)"\r?$/\1=\2/p' | gh variable set --repo "$repo" --env-file -

# staging: only main can deploy. prod: main (rollback) or a v* tag (release), after an approval.
policy='"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}'
echo "{$policy}" | api PUT environments/staging
echo "{\"reviewers\":[{\"type\":\"User\",\"id\":$me}],$policy}" | api PUT environments/prod
allow() { # environment, branch|tag, pattern
  gh api "repos/$repo/environments/$1/deployment-branch-policies" --jq '.branch_policies[].name' | grep -xF "$3" > /dev/null ||
    echo "{\"name\":\"$3\",\"type\":\"$2\"}" | api POST "environments/$1/deployment-branch-policies"
}
allow staging branch main
allow prod branch main
allow prod tag 'v*'

# main: pull request only, all CI jobs green, no force-push, admins included.
# No second person works on this repo, so zero approving reviews are required.
api PUT branches/main/protection <<'JSON'
{
  "required_status_checks": {
    "strict": false,
    "contexts": ["test", "secrets", "dependencies", "image", "iac", "password-policy"]
  },
  "enforce_admins": true,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
JSON
echo "GitHub settings applied to $repo"

# Task Manager on AWS

This project takes a three-tier task manager from local Docker development to an AWS staging deployment. GitHub Actions tests the app, publishes images to GitHub Container Registry (GHCR) and deploys through AWS Systems Manager (SSM). Terraform manages the AWS resources from a local workstation.

## Delivery status

| Area | Last confirmed result |
| --- | --- |
| Local application | Both images built. Four tests passed against the local test setup. |
| CI | Workflow lint and shell syntax checks passed. Trivy reported high and critical findings. |
| AWS staging | EC2 appeared online in SSM. The project owner confirmed a successful staging deployment after the OIDC fix. |
| Production | Deployment job implemented. Local Terraform state contains staging only. Production provisioning, approval and deployment remain unverified. |
| Notifications | Slack failure handling implemented. Message delivery has not been verified. |
| Terraform state | Local state. S3 migration was discussed and has not been performed. |

For an existing staging deployment, start with [access and verification](#access-and-verification). For a new deployment, follow the infrastructure and GitHub setup sections in order.

## Architecture

```text
Developer → GitHub pull request → tests and scans
                   │
              push to main
                   │
             GitHub Actions ── publishes frontend and backend ──→ GHCR
                   │                                               │
           OIDC → AWS STS                                          │
                   │                                               │
        temporary deployment role                                  │
                   │                                               │
             SSM Run Command                                       │
                   ↓                                               ↓
       EC2 running Docker Compose ←────────────────────────── image pull
       ┌────────────────────────────────────────────────────────────┐
       │ 127.0.0.1:3000 → Nginx + React → FastAPI → PostgreSQL     │
       │                   port 80        port 8000  port 5432      │
       └────────────────────────────────────────────────────────────┘
                   ↑
       Browser → localhost:3000 → SSM port forwarding
```

The deployment uses one server per enabled environment. Each server runs all three containers. The public IPv4 address supports outbound connectivity. The security group has no inbound rules. No public website, SSH listener accessible from the internet, load balancer or managed database is configured.

### Application behavior

React 18 and Vite build the frontend. Nginx serves it and forwards requests under `/api/` and `/health` to FastAPI on Python 3.13. SQLAlchemy creates missing tables at startup and connects using `DATABASE_URL`. PostgreSQL 16 stores tasks with an integer ID, a required title up to 255 characters and a completed flag that defaults to false.

| Request | Expected behavior |
| --- | --- |
| GET /health | Returns `{"status":"healthy"}`. This checks the API process only. |
| GET /api/tasks | Lists tasks and exercises the database connection. |
| POST /api/tasks | Accepts `{"title":"Example"}` and returns the new task with HTTP 201. |
| DELETE /api/tasks/{id} | Deletes a task or returns HTTP 404 if it is missing. |

The UI supports creating, listing and deleting tasks. Editing, marking a task complete and user authentication are absent. The backend currently permits all CORS origins. Keep access private.

## Project map

| File or directory | Purpose |
| --- | --- |
| [backend/app](backend/app) | FastAPI routes, SQLAlchemy model and database sessions |
| [backend/tests](backend/tests) | Unit, SQLite API and live PostgreSQL integration tests |
| [frontend/src](frontend/src) and [nginx.conf](frontend/nginx.conf) | React interface and reverse proxy |
| [Backend Dockerfile](backend/Dockerfile) and [frontend Dockerfile](frontend/Dockerfile) | Multi-stage builds. Backend runs as a non-root user. Frontend uses npm ci and a lockfile. |
| [docker-compose.yml](docker-compose.yml) | Local development and CI, including a backend tests mount |
| [compose.deploy.yml](compose.deploy.yml) | Published images, restart policies, local-only frontend and persistent database volume |
| [pipeline.yml](.github/workflows/pipeline.yml) | Test, scan, publish, deploy and notify jobs |
| [deploy.yml](.github/workflows/deploy.yml) and [deploy.sh](.github/deploy.sh) | Reusable deployment workflow and SSM commands |
| [main.tf](terraform/main.tf) and [identity.tf](terraform/identity.tf) | EC2, networking, IAM, OIDC and GitHub variable outputs |
| [bootstrap.sh](terraform/bootstrap.sh) and [deploy.ps1](terraform/deploy.ps1) | Server initialization and local Terraform commands |
| [CI/CD guide](CI-CD.md) and [Terraform guide](terraform/README.md) | Focused setup references |

## Local development and testing

Run PowerShell from the repository root with Docker Desktop running in Linux container mode.

```powershell
docker compose up --build -d --wait
curl.exe -fsS --retry 15 --retry-all-errors --retry-delay 2 http://localhost:3000/health
docker compose ps
```

Open [the local UI](http://localhost:3000) or [FastAPI Swagger](http://localhost:8000/docs). Local Compose uses development database credentials. Keep them out of deployed environments. Stop the local stack with `docker compose down` before running the isolated tests or opening a staging tunnel on the same port.

### Reproduce the CI tests

```powershell
docker compose -p taskci up --build -d --wait --wait-timeout 120
curl.exe -fsS --retry 15 --retry-all-errors --retry-delay 2 http://localhost:3000/health
docker compose -p taskci exec -T backend python -m pytest -q tests/test_main.py
docker compose -p taskci exec -T backend python -m pytest -q tests/integration.py
docker compose -p taskci down -v
```

The final command removes the temporary **taskci** database. Never use it on the deployed stack.

| Test | Coverage |
| --- | --- |
| Missing task | Mocked session verifies HTTP 404 and no delete operation. |
| Health | FastAPI TestClient checks the status and response body. |
| Create and list | TestClient uses SQLite so the API test is independent of PostgreSQL. |
| Task lifecycle | HTTP requests through Nginx check frontend availability, creation, listing, deletion and repeated deletion against PostgreSQL. |

The integration test checks HTTP behavior. It does not drive a browser. CI retries the first health request because Nginx can return 502 while FastAPI starts.

## Git and release workflow

The working repository is [lokzii3/8byte.ai](https://github.com/lokzii3/8byte.ai). In the original checkout, `orgin` points to this repository and `origin` points to `pradeev-ssp/app-task-manager`. A fresh clone may use different names. Verify before pushing.

```powershell
git remote -v
git branch -vv
git status -sb
```

Work on `dev`, review and commit the intended files, then run `git push orgin dev` in the original checkout. Open a [dev to main pull request](https://github.com/lokzii3/8byte.ai/compare/main...dev). Review checks and merge. Monitor [GitHub Actions](https://github.com/lokzii3/8byte.ai/actions) for the new main commit.

| Event | What happens |
| --- | --- |
| Pull request, push to dev, manual workflow run | Build, test and scan. No image publication or deployment. |
| Push to main, including a merged PR | Repeat checks, publish both images, then deploy to staging. Direct pushes also trigger this path. |
| Successful staging with production enabled | Production waits for approval if the GitHub environment has required reviewers. |
| Job failure | The notification job posts a link to Slack when the webhook is available. Fork PRs may lack access. |

Trivy scans the repository dependencies, backend, frontend and PostgreSQL images for high and critical vulnerabilities. Scanner execution errors fail CI. Findings currently appear in the log without blocking publication. Review the latest report before a production release.

The workflow tags both application images with the full main commit SHA. Staging and production reference the same tags. PostgreSQL uses the separate `postgres:16-alpine` tag.

```text
ghcr.io/lokzii3/8byte.ai/backend:<commit-sha>
ghcr.io/lokzii3/8byte.ai/frontend:<commit-sha>
```

## AWS infrastructure

The workstation needs Docker Desktop, PowerShell, AWS CLI and a configured default AWS profile. The wrapper runs Terraform 1.12.2 inside Docker and mounts the local AWS configuration read-only. GitHub Actions does not run Terraform.

| Setting | Configuration |
| --- | --- |
| Region and network | us-east-1, default VPC, outbound internet connectivity |
| Compute | Ubuntu 24.04, t3.small, encrypted 20 GB gp3 root disk, IMDSv2 required |
| Server access | SSM Agent with an EC2 instance profile and AmazonSSMManagedInstanceCore |
| Deployment access | GitHub OIDC provider and separate IAM deployment roles per enabled environment |
| Startup | Cloud-init installs Docker, Compose and enables the SSM Agent. |
| Storage | PostgreSQL uses a named volume on the EC2 disk. Replacing the instance can lose the data. |

### Provision or review infrastructure

**For the existing deployment, check that the original state is present before applying.** A fresh clone without state can plan duplicate resources. Do not apply that plan.

```powershell
aws sts get-caller-identity
aws configure get region
Test-Path .\terraform\terraform.tfstate
.\terraform\deploy.ps1 plan
```

The original staging plan created eight resources. An unchanged existing stack should normally show no changes. Investigate unexpected creation, replacement or deletion. For an approved change, run the following and type `apply` only after reviewing the displayed plan.

```powershell
.\terraform\deploy.ps1 apply
.\terraform\deploy.ps1 output
aws ssm describe-instance-information --region us-east-1 --query 'InstanceInformationList[].[InstanceId,PingStatus]' --output table
```

Use the output for each environment. Check that its instance is Online. EC2, disk and public IPv4 usage can incur charges.

### Identity and permissions

GitHub requests an OIDC token for `sts.amazonaws.com`. AWS STS checks the audience and exact subject before issuing temporary credentials. The deployed staging configuration expects this subject.

```text
repo:lokzii3@83756853/8byte.ai@1499284214:environment:staging
```

The production role uses the same repository prefix with `:environment:production`. The numeric IDs are part of the observed GitHub identity. If the repository changes, check the actual subject in Actions and update Terraform. Avoid broad wildcard trust.

The deployment role can send the AWS-RunShellScript document to its assigned instance and query command status. Commands run with root privileges. Protect main, review workflow changes and restrict GitHub environment branches. The EC2 instance role connects the server to SSM. Neither role supplies GHCR access.

## GitHub configuration

Open [repository environments](https://github.com/lokzii3/8byte.ai/settings/environments). For each environment choose **Selected branches and tags**, add a Branch rule named **main** and verify one branch and zero tags are allowed. Staging deploys automatically. Production needs the reviewer setup below.

| Name | Location | Value or source |
| --- | --- | --- |
| AWS_ROLE_ARN | Environment variable | Matching Terraform deployment role ARN |
| INSTANCE_ID | Environment variable | Matching EC2 instance ID |
| ENABLE_PRODUCTION | Repository Actions variable | Leave unset until production is ready. Set to lowercase true to enable. |
| SLACK_WEBHOOK_URL | Repository Actions secret | Slack incoming webhook for failure alerts |
| GITHUB_TOKEN | Supplied by GitHub | Publishes packages with packages write permission |

Do not create custom GITHUB_TOKEN, AWS access key or SSH key secrets for this workflow. Refresh environment variables after replacing an instance or role.

### Private registry access

For private packages, open **EC2 → Connect → Session Manager** on each host. Check Docker and log in as the same root user SSM uses.

```bash
sudo docker compose version
sudo -H docker login ghcr.io -u lokzii3
```

Enter a classic GitHub token with read:packages and access to both images at the password prompt. Keep it out of Git, workflow logs and SSM Run Command arguments. Docker retains the credential on the host. Repeat on token rotation or host replacement. Public images can skip this step.

## Deployment and operations

The reusable workflow exchanges the GitHub token for AWS credentials and sends the deployment Compose file through SSM. The script waits for cloud-init, creates `/opt/task-manager`, generates the database password once in a restricted `.env`, pulls images and starts the containers. It requests `/api/tasks` and waits for the SSM command result. A failed deployment does not automatically restore the previous release.

### Access and verification

From an interactive Session Manager shell on EC2, run these read-only checks.

```bash
sudo docker ps
curl -fsS http://127.0.0.1:3000/health
curl -fsS -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3000/api/tasks
```

Expect three running containers, a healthy response and HTTP 200. Compare the two app image tags with the GitHub run SHA. For a failed command, use the command ID from Actions in Systems Manager → Run Command. Inspect the affected container with `sudo docker logs --tail 100 <container-name>`.

For browser access, install the AWS Session Manager plugin on your workstation. Use an AWS profile authorized to start sessions. Replace the instance placeholder with the matching Terraform output.

```powershell
aws ssm start-session --region us-east-1 --target i-REPLACE --document-name AWS-StartPortForwardingSession --parameters "portNumber=3000,localPortNumber=3000"
```

Keep the session running and open http://localhost:3000. Stop the tunnel with Ctrl+C. If local development already uses port 3000, choose another local port such as 3001.

### Production rollout

1. Review current vulnerabilities, application access, database backups and recovery requirements. Production uses a single host and has no automatic failover.
2. Create the **production** GitHub environment. Restrict deployments to main. Enable **Required reviewers**, select a reviewer, disable administrator bypass and save. Use a separate approver where possible. If reviewer rules are unavailable, keep the production switch off.
3. In the existing Terraform working directory, add `enable_production = true` to `terraform/terraform.tfvars`. Keep any existing settings. This ignored file must remain available for future plans.
4. Run the plan and review the expected additional instance, IAM role and policy. Confirm staging remains intact. Apply and retrieve outputs. This adds a second billable host.
5. Set production's own AWS_ROLE_ARN and INSTANCE_ID. Verify SSM connectivity and registry access on that host.
6. Set the repository Actions variable ENABLE_PRODUCTION to `true`. Merge the next reviewed PR. After staging succeeds, verify the staged SHA, open **Review deployments**, select production and approve.
7. Repeat the verification checks on production. Record the release SHA, approval and outcome.

To pause future deployments, unset the GitHub variable. **Removing the Terraform flag after provisioning can destroy the production instance and its database.**

### Recovery and state management

For an application regression, identify the last working release, review database compatibility and revert the offending change through a PR. The merge builds a new SHA and repeats staging and approval. Reverting code does not undo database changes.

State currently lives in `terraform/terraform.tfstate`. Keep state, backup files, saved plans, credentials and .env files private. Back up state securely and control access to synced folders. Commit the provider lockfile. Run Terraform from one workstation at a time.

An S3 backend is a future improvement. Before migration, back up the current state, provision a protected versioned bucket separately, configure encryption, restricted access and native locking, then run Terraform init with state migration using the same working directory. Verify the resource list and a no-change plan before retiring local state. The current wrapper runs ordinary init.

Before teardown, back up PostgreSQL off the instance and verify recovery. Check for other consumers of the account-level GitHub OIDC provider. The command `.\terraform\deploy.ps1 destroy` targets the entire managed stack, including both environments when enabled. Review the plan before confirming. This is not a routine application stop.

## Troubleshooting history

| Symptom | Diagnosis and response |
| --- | --- |
| Git could not find remote ref dev | The original checkout had two remotes. Verify URLs with git remote -v and use orgin for lokzii3/8byte.ai. |
| GitHub rejects a secret starting with GITHUB_ | GitHub automatically supplies GITHUB_TOKEN. |
| GHCR denied a push after layer uploads | Check effective packages write permission and the package's Manage Actions access for this repository. The original denial was not independently attributed to a single cause. |
| Terraform command failed in PowerShell | The wrapper now shows the failing command, exit code and recent output. Check Docker Desktop, the AWS profile and the first underlying error. |
| Branch pattern main already exists | Confirm main is the sole allowed branch. No duplicate rule is needed. |
| SSH could not resolve an empty hostname | An older main commit used SSH. Merge the SSM workflow and use the new run. Rerunning the old commit keeps the old workflow. |
| STS denied AssumeRoleWithWebIdentity | GitHub sent numeric owner and repository IDs. Commit `f96126a` updated the Terraform trust prefix. Apply the IAM change, then retry the failed job. |
| SSM deployment fails after authentication | Check instance ID, region, agent status, cloud-init, GHCR login and Run Command output. |
| Production job skipped | Check staging success and the repository variable ENABLE_PRODUCTION. A waiting approval is a separate state. |

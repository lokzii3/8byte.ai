# Deploy Task Manager to AWS

Terraform runs locally. GitHub Actions publishes images to GHCR, exchanges a GitHub
OIDC token for temporary AWS credentials and sends a command to EC2 through SSM.
The server pulls the images for that commit and checks the API through Nginx.
No inbound ports are open.

## One-time setup

1. In GitHub Settings → Environments create **staging** and restrict deployment
   branches to **main**. Protect main and review changes to workflows. The deploy
   role can run shell commands as root on its assigned instance.
2. Follow [Terraform setup](terraform/README.md). Copy each Terraform output
   into the matching environment under **Environment variables**.

   | Variable | Value |
   | --- | --- |
   | AWS_ROLE_ARN | Full deployment role ARN |
   | INSTANCE_ID | EC2 instance ID starting with i- |

3. Add the repository Actions secret **SLACK_WEBHOOK_URL** for failure alerts.
   Fork PRs without access to secrets skip the webhook. GitHub supplies
   GITHUB_TOKEN. No SSH or static AWS credentials go in GitHub.
4. Verify the EC2 instance shows Online in Systems Manager. For private GHCR
   images, open an interactive Session Manager session on that host and run
   `sudo -H docker login ghcr.io -u YOUR_GITHUB_LOGIN`. At the password prompt
   enter a classic PAT with read:packages and access to both packages. Never
   paste it into Run Command or the workflow. Docker stores this login on
   the host. Repeat on replacement or token rotation. Public images skip this.
5. Merge to main. PRs, dev pushes and manual runs only build, test and scan.
   High and critical Trivy findings are reported but do not block publishing.
   If publishing fails, check the package's Manage Actions access for this repo.
   If AWS denies role assumption, compare the logged OIDC subject with the
   Terraform trust policy. See the Terraform notes for immutable subjects.

## Production

Create the **production** environment, restrict it to main and configure
**Required reviewers** before enabling deployment. Without this rule GitHub
will not pause. Provision production separately using the Terraform flag,
set its two environment variables and prepare GHCR login as above.
Then set repository Actions variable **ENABLE_PRODUCTION** to **true**.
Review the staged commit before approving the production job.
To pause production, unset the GitHub variable. Turning off the Terraform
flag after provisioning plans removal of production and its database.

## Access

Install the AWS Session Manager plugin locally. With an authorized AWS CLI
profile run the following in PowerShell, replacing the instance ID.

```powershell
aws ssm start-session --region us-east-1 --target i-REPLACE --document-name AWS-StartPortForwardingSession --parameters "portNumber=3000,localPortNumber=3000"
```

Keep the session open and visit http://localhost:3000. The app has no login.
For failures, use the command ID in Actions to inspect Systems Manager → Run Command.

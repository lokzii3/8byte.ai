# Task Manager CI/CD

Pull requests, pushes to dev and main, and manual runs build and test the app.
Trivy reports high and critical vulnerabilities in the Actions logs. Findings
are informational. A scanner error fails the run.

Only pushes to main publish images to GHCR. Staging deploys first. Production
uses the same commit tags after staging passes and a reviewer approves.

## One-time setup

1. In GitHub Settings → Environments, create `staging` and `production`.
   Restrict both to the main branch. **Before adding production credentials**,
   enable Required reviewers on production, select a reviewer and save.
   Without this rule GitHub will deploy automatically. If reviewers are
   unavailable, leave production credentials unset.
2. Use a separate Linux server for each environment with Docker Compose v2,
   curl and SSH. The deploy user needs Docker access. As that user run
   `docker login ghcr.io` with a token that can read the private packages.
   On each new server run these commands once. Keep the password for the
   lifetime of the database volume.

   ```sh
   mkdir -p ~/task-manager
   cd ~/task-manager
   umask 077
   echo "POSTGRES_PASSWORD=$(openssl rand -hex 32)" > .env
   ```

3. Add these secrets inside each GitHub environment.

   | Secret | Value |
   | --- | --- |
   | SSH_SERVER | Deploy user and host, e.g. deploy@staging.example.com |
   | SSH_PRIVATE_KEY | Private key for the deploy user |
   | SSH_KNOWN_HOSTS | Verified known_hosts line for that server |

4. Under Settings → Secrets and variables → Actions, add the repository
   secret `SLACK_WEBHOOK_URL` for an incoming Slack webhook. Fork PRs
   normally cannot access it, so their alerts are skipped.

Open a PR to test CI. Merge to main, check staging, then use **Review deployments**
in Actions to approve production. Each server serves the app on 127.0.0.1
port 3000. Use an SSH tunnel or an authenticated reverse proxy for access.
The app has no login. Check the staged version before approving an older run.

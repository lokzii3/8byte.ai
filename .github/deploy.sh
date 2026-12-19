#!/bin/bash
set -euo pipefail
[[ "$INSTANCE" =~ ^i-[0-9a-f]+$ ]]
[[ "$GITHUB_SHA" =~ ^[0-9a-f]{40}$ ]]
compose=$(base64 -w0 compose.deploy.yml)
script=$(cat <<EOF
set -eu
cloud-init status --wait
install -d -m 700 /opt/task-manager
cd /opt/task-manager
umask 077
if [ ! -f .env ]; then
  echo "POSTGRES_PASSWORD=\$(openssl rand -hex 32)" > .env
fi
echo '$compose' | base64 -d > compose.yml
export IMAGE_BASE=ghcr.io/${GITHUB_REPOSITORY,,} TAG=$GITHUB_SHA
docker compose up -d --pull always --wait --wait-timeout 120
curl -fsS --retry 15 --retry-all-errors --retry-delay 2 http://127.0.0.1:3000/api/tasks >/dev/null
EOF
)
params=$(jq -cn --arg cmd "$script" '{commands:[$cmd],executionTimeout:["600"]}')
id=$(aws ssm send-command --instance-ids "$INSTANCE" --document-name AWS-RunShellScript \
  --parameters "$params" --timeout-seconds 600 --query Command.CommandId --output text)
echo "SSM command $id"
for attempt in {1..120}; do
  sleep 5
  status=$(aws ssm get-command-invocation --command-id "$id" --instance-id "$INSTANCE" \
    --query Status --output text) || continue
  case "$status" in
    Success) exit 0 ;;
    Pending|InProgress|Delayed) continue ;;
    *) echo "Deployment $status. Check Run Command in AWS Systems Manager."; exit 1 ;;
  esac
done
echo "Timed out waiting for SSM"
exit 1

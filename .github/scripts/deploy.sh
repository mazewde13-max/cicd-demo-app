#!/usr/bin/env bash
set -euo pipefail

mode=${1:?Expected deploy or tunnel}
target=${2:?Expected staging or production}
case "$target" in
  staging) port=5151 ;;
  production) port=5152 ;;
  *) echo "Unknown deployment target: $target" >&2; exit 1 ;;
esac

: "${DEPLOY_HOST:?Set the deployment host in GitHub Environments}"
: "${DEPLOY_USER:?Set the deployment user in GitHub Environments}"
: "${DEPLOY_KEY:?Set the SSH key in GitHub Environments}"
: "${DEPLOY_KNOWN_HOSTS:?Set the verified SSH host key in GitHub Environments}"

ssh_dir=$(mktemp -d)
trap 'rm -rf -- "$ssh_dir"' EXIT
chmod 700 "$ssh_dir"
printf '%s\n' "$DEPLOY_KEY" > "$ssh_dir/key"
printf '%s\n' "$DEPLOY_KNOWN_HOSTS" > "$ssh_dir/known_hosts"
chmod 600 "$ssh_dir/key"

ssh_options=(
  -i "$ssh_dir/key"
  -o BatchMode=yes
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=yes
  -o "UserKnownHostsFile=$ssh_dir/known_hosts"
  -o ConnectTimeout=15
  -l "$DEPLOY_USER"
)

case "$mode" in
  deploy)
    repository="ghcr.io/${GITHUB_REPOSITORY,,}"
    if [[ ${IMAGE_REF:-} != "$repository"@sha256:* ]] ||
       [[ ! ${IMAGE_REF##*@sha256:} =~ ^[a-f0-9]{64}$ ]]; then
      echo 'Expected an image digest from this repository in GHCR.' >&2
      exit 1
    fi

    ssh "${ssh_options[@]}" -- "$DEPLOY_HOST" \
      "docker compose -p cicd-demo-$target -f - up -d --pull always --wait --wait-timeout 60" <<EOF
services:
  app:
    image: "$IMAGE_REF"
    restart: unless-stopped
    ports:
      - "127.0.0.1:$port:5151"
    volumes:
      - tasks:/app/tasks
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5151/view_tasks', timeout=3).close()"]
      interval: 5s
      timeout: 5s
      retries: 6
volumes:
  tasks:
EOF
    ;;
  tunnel)
    ssh "${ssh_options[@]}" -fNT -o ExitOnForwardFailure=yes \
      -L "127.0.0.1:$port:127.0.0.1:$port" -- "$DEPLOY_HOST"
    ;;
  *) echo "Unknown deployment mode: $mode" >&2; exit 1 ;;
esac

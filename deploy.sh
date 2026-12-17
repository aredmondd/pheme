#!/usr/bin/env bash
# Deploy NBA Catchup to olympus, where it runs in Docker. Run from the Mac:
#   ./deploy.sh           copy the source and rebuild the image (the next run uses it)
#   ./deploy.sh --setup   also install or refresh the systemd service and timer
# Only deploys a commit that is already on origin/main (homelab D-012).
# Before the first deploy, create /srv/nba-catchup/.env (chmod 600) from .env.example.
set -euo pipefail

host="${HOST:-root@olympus}"
dir=/srv/nba-catchup
cd "$(dirname "$0")"

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Uncommitted or untracked changes. Commit and push (or stash) first." >&2
  exit 1
fi
git fetch -q origin main
commit="$(git rev-parse HEAD)"
if ! git merge-base --is-ancestor "$commit" origin/main; then
  echo "HEAD ($commit) is not on origin/main. Push first." >&2
  exit 1
fi

echo "==> Copying source to $host:$dir/src/ ($commit)"
ssh "$host" "install -d $dir/src"
# -rlptD is -a without owner and group: files on olympus belong to root, not the Mac's user.
# (macOS ships openrsync, which has no --chown.)
rsync -rlptD --delete \
  --exclude .git --exclude node_modules --exclude out --exclude data --exclude www \
  --exclude .env --exclude .DS_Store \
  ./ "$host:$dir/src/"
rsync -rlptD deploy/compose.yaml "$host:$dir/compose.yaml"

echo "==> Building the image on olympus"
ssh "$host" bash -s -- "$commit" "${1:-}" <<'REMOTE'
set -euo pipefail
cd /srv/nba-catchup
if [[ ! -f .env ]]; then
  echo "Missing /srv/nba-catchup/.env. Create it from .env.example (chmod 600) first." >&2
  exit 1
fi
install -d -o 1000 -g 1000 data www # the container runs as uid 1000 (node)
GIT_COMMIT="$1" docker compose build
printf '%s %s\n' "$1" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > DEPLOYED

if [[ "${2:-}" == "--setup" ]]; then # ssh drops an empty argument, so $2 may be unset
  install -m 0644 src/deploy/nba-catchup.service src/deploy/nba-catchup.timer /etc/systemd/system/
  systemctl daemon-reload
  systemctl enable --now nba-catchup.timer
  systemctl list-timers nba-catchup.timer --no-pager
fi
REMOTE
echo "Deployed $commit"

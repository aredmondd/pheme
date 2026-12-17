#!/bin/sh
# Publish a new version of the site, inside the container (homelab decisions D-010, D-013).
# /app/www is /srv/nba-catchup/www on the host; Caddy serves www/current.
#
#   1. Copy the live build into a new builds/<UTC time>/ folder, so every past day carries forward.
#   2. Run the build into it (default: npm run daily; pass another command to override).
#   3. Switch the www/current link to the new folder in one atomic rename.
#   4. Keep the newest 3 builds.
#
# If step 2 fails, the new folder is deleted and the site keeps serving the old build.
set -eu

www=/app/www
stamp=$(date -u +%Y%m%dT%H%M%SZ)
build="$www/builds/$stamp"

[ $# -gt 0 ] || set -- npm run daily

mkdir -p "$www/builds"
mkdir "$build"
ok=0
trap '[ "$ok" = 1 ] || { echo "Build failed; removing $build" >&2; rm -rf "$build"; }' EXIT

if [ -e "$www/current" ]; then
  cp -a "$www/current/." "$build/" # real copies, never hard links: the build rewrites files in place
fi

OUT_DIR="$build" "$@"

ln -sfn "builds/$stamp" "$www/current.tmp" # relative, so it resolves in Caddy's container too
mv -T "$www/current.tmp" "$www/current"
ok=1
echo "Published builds/$stamp"

ls -1d "$www"/builds/*/ | sort | head -n -3 | xargs -r rm -rf

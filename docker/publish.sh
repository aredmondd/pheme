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
# Every run, failed or not, writes data/run-usage.json (peak memory, CPU time, duration, exit code).
set -eu

www=/app/www
stamp=$(date -u +%Y%m%dT%H%M%SZ)
build="$www/builds/$stamp"

[ $# -gt 0 ] || set -- npm run daily

# Run usage for ThinkPad Health (homelab D-015): written at exit, success or failure, from this
# container's own cgroup (a private namespace, so /sys/fs/cgroup is our cgroup, not the host's).
data=/app/data
cgroup=/sys/fs/cgroup
started_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
started_ms=$(( $(date +%s%N) / 1000000 ))

write_run_usage() { # $1 = exit code; never fails, a missing source becomes null
  peak=$(cat "$cgroup/memory.peak" 2>/dev/null) || peak=
  cpu=$(sed -n 's/^usage_usec //p' "$cgroup/cpu.stat" 2>/dev/null) || cpu=
  limit=$(cat "$cgroup/memory.max" 2>/dev/null) || limit= # "max" means no limit
  case $peak in '' | *[!0-9]*) peak=null ;; esac
  case $cpu in '' | *[!0-9]*) cpu=null ;; esac
  case $limit in '' | *[!0-9]*) limit=null ;; esac
  finished_ms=$(( $(date +%s%N) / 1000000 ))
  tmp="$data/run-usage.json.$$.tmp"
  printf '{"startedAt":"%s","finishedAt":"%s","durationMs":%s,"peakMemoryBytes":%s,"cpuUsec":%s,"memoryLimitBytes":%s,"exitCode":%s}\n' \
    "$started_at" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$((finished_ms - started_ms))" "$peak" "$cpu" "$limit" "$1" \
    > "$tmp" && chmod 644 "$tmp" && mv -f "$tmp" "$data/run-usage.json" || rm -f "$tmp"
}

mkdir -p "$www/builds"
mkdir "$build"
ok=0
finish() {
  code=$? # the exit status to pass on
  [ "$ok" = 1 ] || { echo "Build failed; removing $build" >&2; rm -rf "$build"; }
  write_run_usage "$code" || true
  exit "$code"
}
trap finish EXIT

if [ -e "$www/current" ]; then
  cp -a "$www/current/." "$build/" # real copies, never hard links: the build rewrites files in place
fi

OUT_DIR="$build" "$@"

ln -sfn "builds/$stamp" "$www/current.tmp" # relative, so it resolves in Caddy's container too
mv -T "$www/current.tmp" "$www/current"
ok=1
echo "Published builds/$stamp"

ls -1d "$www"/builds/*/ | sort | head -n -3 | xargs -r rm -rf

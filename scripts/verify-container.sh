#!/usr/bin/env bash
set -euo pipefail
image="${1:?Usage: verify-container.sh IMAGE}"
expected=$'Sessions: 4\nTotal minutes: 175\nCI/CD: 40 min\nGit: 30 min\nJava: 105 min'
actual=$(docker run --rm --network none --read-only "$image")
printf '%s\n' "$actual"
test "$actual" = "$expected"

# Verify custom input through a read-only bind mount.
input_dir=$(mktemp -d)
trap 'rm -rf "$input_dir"' EXIT
chmod 755 "$input_dir"
printf '%s\n' '[{"subject":"Docker","minutes":25}]' > "$input_dir/sessions.json"
actual=$(docker run --rm --network none --read-only \
  --mount "type=bind,src=$input_dir,dst=/data,readonly" \
  "$image" /data/sessions.json)
test "$actual" = $'Sessions: 1\nTotal minutes: 25\nDocker: 25 min'

# Invalid input must produce the application's documented exit code.
printf '%s\n' '[{"subject":"Docker","minutes":0}]' > "$input_dir/sessions.json"
status=0
docker run --rm --network none --read-only \
  --mount "type=bind,src=$input_dir,dst=/data,readonly" \
  "$image" /data/sessions.json || status=$?
test "$status" -eq 1

# Check that the runtime is unprivileged and contains no build tools/sources.
docker run --rm --network none --read-only --entrypoint sh "$image" -c '
  test "$(id -u)" = 10001
  ! command -v mvn
  ! command -v javac
  test ! -e /build
  test ! -e /app/src
  test ! -e /app/pom.xml
'
echo 'Container checks passed.'

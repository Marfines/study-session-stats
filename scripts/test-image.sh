#!/usr/bin/env bash
set -euo pipefail
image=$1
test "$(docker inspect --format '{{.Config.User}}' "$image")" = 10001:10001
docker run --rm --entrypoint sh "$image" -ec '
  test ! -d /app/src
  test ! -e /app/pom.xml
  if command -v mvn || command -v javac; then exit 1; fi
'
cid=$(docker run --rm -d --read-only --tmpfs /tmp:rw,noexec,nosuid,size=32m \
      --cap-drop ALL --security-opt no-new-privileges -p 127.0.0.1:8080:8080 "$image")
trap 'docker rm -f "$cid" >/dev/null' EXIT
curl -fs --retry 15 --retry-all-errors --retry-delay 1 http://127.0.0.1:8080/health
echo
python3 tests/e2e.py

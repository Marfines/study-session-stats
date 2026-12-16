#!/usr/bin/env bash
# Retry resolution failures only. A test failure must stay a failure.
set -euo pipefail
log=$(mktemp)
trap 'rm -f "$log"' EXIT
if mvn -B -ntp "$@" 2>&1 | tee "$log"; then
  exit 0
fi
if ! grep -Ei '^\[ERROR\].*(could not (transfer|find) artifact|PluginResolutionException|DependencyResolutionException)' "$log" >/dev/null; then
  exit 1
fi
echo 'Maven Central request failed. Retrying via the Google mirror.'
mvn --settings scripts/mirror.xml -U -B -ntp "$@"

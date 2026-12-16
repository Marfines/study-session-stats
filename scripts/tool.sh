#!/usr/bin/env bash
# Install an exact Linux x86_64 release, verifying its SHA-256 before use.
set -euo pipefail
case "$1" in
  trivy)
    asset=aquasecurity/trivy/releases/download/v0.77.0/trivy_0.77.0_Linux-64bit.tar.gz
    sha=c9504e6ff8184b91e8e7266c84ad8538f76347f1e5488e07cb083855883cd9a6 ;;
  gitleaks)
    asset=gitleaks/gitleaks/releases/download/v8.30.1/gitleaks_8.30.1_linux_x64.tar.gz
    sha=551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb ;;
  hadolint)
    asset=hadolint/hadolint/releases/download/v2.16.1/hadolint-linux-x86_64
    sha=a61d39d96e6567f80066a978f37374116392ebae7024f1e09130eb1c96402244 ;;
  *) exit 2 ;;
esac
bin="$RUNNER_TEMP/tools"
mkdir -p "$bin"
curl -fsSL --retry 4 "https://github.com/$asset" -o "$bin/$1.download"
echo "$sha  $bin/$1.download" | sha256sum --check
if [[ $asset == *.tar.gz ]]; then
  tar -xzf "$bin/$1.download" -C "$bin" "$1"
else
  install -m 755 "$bin/$1.download" "$bin/$1"
fi
echo "$bin" >> "$GITHUB_PATH"

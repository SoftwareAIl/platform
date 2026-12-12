#!/usr/bin/env bash
# Runs once when the Codespace is created. Prints tool versions.
# No `set -e`/pipefail here: `cmd | head -n1` can trip SIGPIPE and fail the script.

echo "==> SoftwareAIl dev environment ready. Tool versions:"
for cmd in "terraform version" "tflint --version" "aws --version" \
           "kubectl version --client" "helm version --short" \
           "docker --version" "gh --version" "python --version"; do
  out=$($cmd 2>&1) || out="NOT FOUND"
  printf '  %-28s %s\n' "$cmd" "$(printf '%s\n' "$out" | head -n1)"
done

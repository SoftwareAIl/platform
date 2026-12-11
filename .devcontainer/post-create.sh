#!/usr/bin/env bash
# Runs once when the Codespace is created.
set -euo pipefail

echo "==> SoftwareAIl dev environment ready. Tool versions:"
terraform version | head -n1
tflint --version | head -n1
aws --version
kubectl version --client 2>/dev/null | head -n1
helm version --short
docker --version
gh --version | head -n1
python --version

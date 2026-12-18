#!/usr/bin/env bash
#   bash infrastructure/script/tf-init.sh <shared|dev|staging|production>

set -euo pipefail

env="${1:?usage: tf-init.sh <shared|dev|staging|production>}"
root="$(cd "$(dirname "$0")/.." && pwd)"

[ -d "$root/environment/$env" ] || { echo "No such environment: environment/$env" >&2; exit 1; }

bash "$root/script/state-bucket.sh"

if [ "$env" = shared ]; then
  bash "$root/script/shared-tfvars.sh"
fi

terraform -chdir="$root/environment/$env" init -reconfigure -input=false

echo "Initialised environment/$env (state: $env/terraform.tfstate)"
echo "Next: terraform -chdir=infrastructure/environment/$env plan"

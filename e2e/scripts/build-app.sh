#!/usr/bin/env bash
set -euo pipefail

app_dir="$(cd "${1:-${APP_DIR:-$(dirname "$0")/../..}}" && pwd)"

cd "$app_dir"
fvm flutter build web --release \
  --target=lib/main.dart \
  --base-href=/ \
  --dart-define=force=local \
  --dart-define=cloud_env=prod \
  --dart-define=enable_env_picker=false \
  --dart-define=ca=false \
  --dart-define=enable_remote_assistance=false \
  --dart-define=remote_read_only=false \
  --dart-define=enable_router_ai=false \
  --dart-define=refresh_time="${E2E_REFRESH_TIME:-10}"

echo "Built $app_dir/build/web"

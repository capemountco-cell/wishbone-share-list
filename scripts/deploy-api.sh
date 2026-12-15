#!/usr/bin/env bash
# Deploys supabase/functions/wishbone-api to the Supabase project (default: fillsign).
# Needs an authenticated route to api.supabase.com (SUPABASE_ACCESS_TOKEN, or a proxy that injects it).
set -euo pipefail
REF="${SUPABASE_PROJECT_REF:-qxicmbqqyedtggaowvrr}"
DIR="$(cd "$(dirname "$0")/.." && pwd)/supabase/functions/wishbone-api"
AUTH=()
[ -n "${SUPABASE_ACCESS_TOKEN:-}" ] && AUTH=(-H "Authorization: Bearer $SUPABASE_ACCESS_TOKEN")
curl -sS --fail-with-body "${AUTH[@]}" \
  -X POST "https://api.supabase.com/v1/projects/$REF/functions/deploy?slug=wishbone-api" \
  -F 'metadata={"name":"wishbone-api","entrypoint_path":"index.ts","verify_jwt":false}' \
  -F "file=@$DIR/index.ts;filename=index.ts" \
  -F "file=@$DIR/parse.ts;filename=parse.ts"
echo

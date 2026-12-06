#!/usr/bin/env bash
set -euo pipefail
image=${1:?usage: smoke-container.sh IMAGE}
python=${PYTHON:-python}
volume=$(docker volume create)
container=
base=http://127.0.0.1:8000
cleanup() {
  if [[ -n "$container" ]]; then
    docker rm -f "$container" >/dev/null
  fi
  docker volume rm "$volume" >/dev/null
}
trap cleanup EXIT

start() {
  container=$(docker run -d --read-only --cap-drop ALL --security-opt no-new-privileges \
    --tmpfs /tmp:rw,noexec,nosuid,nodev,size=32m -p 127.0.0.1:8000:8000 \
    --mount "type=volume,source=$volume,target=/data" "$image")
  curl -fsS --retry 15 --retry-all-errors --retry-delay 1 "$base/api/health" |
    "$python" -c 'import json,sys; assert json.load(sys.stdin) == {"status":"ok","mode":"browser"}'
}

start
docker exec "$container" python -c 'import os; from pathlib import Path; assert os.getuid() == 10001; status = Path("/proc/self/status").read_text(); assert "CapEff:\t0000000000000000" in status and "NoNewPrivs:\t1" in status'
test "$(curl -s -o /dev/null -w '%{http_code}' -H 'Host: external.invalid' "$base/api/projects")" = 400
test "$(curl -s -o /dev/null -w '%{http_code}' -H 'Origin: http://other.invalid' "$base/api/projects")" = 403
test "$(curl -s -o /dev/null -w '%{http_code}' -X POST "$base/api/projects")" = 403
test "$(curl -s -o /dev/null -w '%{http_code}' -H 'Accept: text/html' "$base/api/does-not-exist")" = 404
project=$("$python" .github/scripts/browser_smoke.py)
curl -fsS "$base/api/projects/$project/imports" |
  "$python" -c 'import json,sys; imports=json.load(sys.stdin); assert len(imports)==2 and all(i["status"]=="completed" and i["items_imported"] > 0 for i in imports), imports'
curl -fsS -H 'X-AttackGraph-Local: 1' -X POST "$base/api/projects/$project/graph/build" |
  "$python" -c 'import json,sys; assert json.load(sys.stdin)["nodes"] > 0'
test "$(curl -s -o /dev/null -w '%{http_code}' -H 'X-AttackGraph-Local: 1' -H 'Content-Type: application/json' -d '{}' "$base/api/projects/$project/crawl")" = 403
test "$(curl -s -o /dev/null -w '%{http_code}' -H 'X-AttackGraph-Local: 1' -X POST "$base/api/projects/$project/ai/summarize")" = 403
curl -fsS -H 'X-AttackGraph-Local: 1' -H 'Content-Type: application/json' -X PATCH \
  -d '{"model":"synthetic-smoke-model"}' "$base/api/ai/config" >/dev/null
docker stop "$container" >/dev/null
docker rm "$container" >/dev/null
container=
start
curl -fsS "$base/api/projects/$project/endpoints" |
  "$python" -c 'import json,sys; assert len(json.load(sys.stdin)) > 0'
curl -fsS "$base/api/projects/$project/graph" |
  "$python" -c 'import json,sys; assert json.load(sys.stdin)["nodes"]'
curl -fsS "$base/api/ai/config" |
  "$python" -c 'import json,sys; config=json.load(sys.stdin); assert config["model"]=="synthetic-smoke-model" and not config["enabled"]'
echo "Browser uploads, downloads, theme, state protection, and persistent data passed."

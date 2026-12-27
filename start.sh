#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PORT="${PORT:-3000}"
DEPLOYMENT_FILE="/home/runner/work/_temp/omgithub-web/deployment-output.json"

cd "$PROJECT_DIR"
/usr/bin/time -p test -f "$PROJECT_DIR/index.html"
# This is a dependency-free static HTML project; Three.js is loaded by the browser from its CDN.
/usr/bin/time -p mkdir -p "$(dirname "$DEPLOYMENT_FILE")"
/usr/bin/time -p env PROJECT_DIR="$PROJECT_DIR" DEPLOYMENT_FILE="$DEPLOYMENT_FILE" python3 -c 'import json,os; json.dump({"project":os.environ["PROJECT_DIR"],"directory":os.environ["PROJECT_DIR"]},open(os.environ["DEPLOYMENT_FILE"],"w"))'
echo "Serving $PROJECT_DIR on 0.0.0.0:$PORT"
exec /usr/bin/time -p python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$PROJECT_DIR"

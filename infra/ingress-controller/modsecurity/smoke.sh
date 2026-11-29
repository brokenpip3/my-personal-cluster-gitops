#!/usr/bin/env bash
set -euo pipefail

config=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/smoke.conf
container=$(docker run --pull=never --detach --network none \
  --volume "$config:/tmp/smoke.conf:ro" --entrypoint nginx \
  "$1" -c /tmp/smoke.conf -g 'daemon off;')
trap 'docker rm -f "$container" >/dev/null' EXIT

status() {
  docker exec "$container" bash -ec '
    exec 3<>/dev/tcp/127.0.0.1/18090
    printf "GET %s HTTP/1.1\r\nHost: smoke.invalid\r\nUser-Agent: modsecurity-smoke\r\nAccept: */*\r\nConnection: close\r\n\r\n" "$1" >&3
    read -r protocol code rest <&3
    printf "%s\n" "$code"
  ' -- "$1"
}

for attempt in {1..10}; do
  if [[ $(status / 2>/dev/null) == 200 ]]; then break; fi
  sleep 1
done
if [[ $(status /) != 200 || $(status '/?q=%3Cscript%3Ealert%281%29%3C%2Fscript%3E') != 403 ]]; then
  echo 'Expected HTTP 200 for a normal request and 403 for the CRS probe' >&2
  docker logs "$container"
  exit 1
fi
echo 'ModSecurity smoke test passed (200 normal, 403 probe)'

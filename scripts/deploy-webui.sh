#!/usr/bin/env bash
# Deploys the web UI (and the MCP server at /mcp, same container) to the nuc
# and checks it. Same recipe as the deploys by hand since 2026-11-08.
#
#   scripts/deploy-webui.sh                 deploy origin/main
#   scripts/deploy-webui.sh <revision>      deploy that commit (also: roll back)
#   scripts/deploy-webui.sh --status        what is deployed, does it answer
#
# Steps: git archive <rev>:webui → ~/blindensport-webui on the nuc (src/ removed
# first so deleted files go; .env and deploy.log stay), DEPLOYED_REVISION and a
# deploy.log line, `docker compose -f compose.traefik.yml up -d --build`.
# Checks: Quarkus "started in" from this start, no ERROR/exception in its log,
# https 200, /mcp-files/unknown 404, Java and library versions in the container.
# On a failed check it prints the command to roll back to the previous revision.
# Ask the user before running it: it changes production.
set -euo pipefail

HOST=${BSG_DEPLOY_HOST:-franz@nuc}
DIR=blindensport-webui
URL=https://bs.a11y.it
COMPOSE="docker compose -f compose.traefik.yml"
cd "$(git rev-parse --show-toplevel)"

say() { printf '[deploy-webui] %s\n' "$*"; }
remote() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$HOST" "cd ~/$DIR && $1"; }
http_code() { curl -s -o /dev/null -w '%{http_code}' --max-time 20 "$1" || echo 000; }

if [ "${1:-}" = --status ]; then
    rev=$(remote 'cat DEPLOYED_REVISION')
    say "deployed: $rev ($(git log -1 --format='%h %s' "$rev" 2>/dev/null || echo 'not in this clone'))"
    say "$URL → $(http_code "$URL/")"
    remote "$COMPOSE ps --format '{{.Service}} {{.Status}}'"
    exit 0
fi
case "${1:-}" in -h|--help) sed -n '2,16p' "$0"; exit 0 ;; esac

git fetch -q origin
target=$(git rev-parse --verify "${1:-origin/main}^{commit}")
git cat-file -e "$target:webui/Dockerfile" 2>/dev/null || { say "$target has no webui/Dockerfile"; exit 1; }
prev=$(remote 'cat DEPLOYED_REVISION 2>/dev/null || true')
say "deploying $(git log -1 --format='%h %s' "$target") (deployed now: ${prev:0:7})"
[ "$prev" = "$target" ] && say "already deployed; building and checking again anyway"

remote 'rm -rf src'
git archive "$target:webui" | ssh -o BatchMode=yes "$HOST" "tar -x -C ~/$DIR"

started=$(remote 'date -u +%Y-%m-%dT%H:%M:%SZ')
t0=$(date +%s)
say "building and starting the container on the nuc…"
if ! remote "$COMPOSE up -d --build >> deploy.log 2>&1"; then
    remote 'tail -25 deploy.log' || true
    say "BUILD FAILED. The old container (${prev:0:7}) should still run; check with --status."
    exit 1
fi
say "built and started in $(( $(date +%s) - t0 )) s"
# Only now: after a failed build the old container still runs the old
# revision, and DEPLOYED_REVISION must keep naming it (--status, rollback hint).
remote "echo $target > DEPLOYED_REVISION && echo \"\$(TZ=Europe/Vienna date '+%Y-%m-%d %H:%M %Z') $target $(git log -1 --format=%s "$target" | tr -d '\"$\`')\" >> deploy.log"

failed=0
check() { if [ "$2" = ok ]; then say "ok    $1"; else say "FAIL  $1 ($2)"; failed=1; fi; }

line=""
for _ in $(seq 45); do
    line=$(remote "$COMPOSE logs --no-color --since $started webui 2>/dev/null | grep -m1 'started in'" || true)
    [ -n "$line" ] && break
    sleep 2
done
check "started: $(sed -E 's/.*powered by (Quarkus [^)]*)\) started in ([0-9.]+s).*/\1, in \2/' <<< "$line")" "$([ -n "$line" ] && echo ok || echo 'no \"started in\" line within 90 s')"
errors=$(remote "$COMPOSE logs --no-color --since $started webui 2>/dev/null | grep -cE ' ERROR |Exception' || true")
check "no ERROR/exception in the log since the start" "$([ "${errors:-0}" = 0 ] && echo ok || echo "$errors lines")"
code=$(http_code "$URL/")
check "$URL answers 200" "$([ "$code" = 200 ] && echo ok || echo "got $code")"
code=$(http_code "$URL/mcp-files/unknown")
check "$URL/mcp-files/unknown answers 404" "$([ "$code" = 404 ] && echo ok || echo "got $code")"
java=$(remote "$COMPOSE exec -T webui java -version 2>&1 | head -1" || true)
check "Java in the container: $java" "$([ -n "$java" ] && echo ok || echo 'no answer')"
libs=$(remote "$COMPOSE exec -T webui ls /app/lib/main" | grep -E '^(io\.quarkus\.quarkus-core|io\.quarkiverse\.mcp\.quarkus-mcp-server-core|com\.vaadin\.flow-server|com\.vaadin\.vaadin-quarkus-extension)-[0-9]' || true)
check "libraries: $(echo "$libs" | sed -E 's/^(io\.quarkus\.|io\.quarkiverse\.mcp\.|com\.vaadin\.)//; s/\.jar$//' | tr '\n' ' ')" "$([ -n "$libs" ] && echo ok || echo 'not found')"

if [ "$failed" = 0 ]; then
    say "deployed $(git rev-parse --short "$target"); previous was ${prev:0:7}"
else
    say "SOME CHECKS FAILED. Logs: ssh $HOST 'cd ~/$DIR && $COMPOSE logs --tail 100 webui'. Roll back: scripts/deploy-webui.sh $prev"
    exit 1
fi

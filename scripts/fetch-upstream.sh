#!/usr/bin/env bash
# Fetch the pinned upstream STGraph source used as the port's reference.
#
# The upstream tree is deliberately NOT vendored into this repository. It is a
# read-only reference: the M0 oracle builds it to generate golden conformance
# traces, and those traces are only meaningful against this exact revision.
#
# Usage:  ./scripts/fetch-upstream.sh
#         STGRAPH_UPSTREAM=/some/path ./scripts/fetch-upstream.sh
set -euo pipefail

UPSTREAM_URL="https://github.com/lmari/stgraph"
# Load-bearing: see NOTICE.md. Do not bump without regenerating all goldens.
UPSTREAM_PIN="4e65fd1eca06501bdf48748e5d793c54085a2134"
DEST="${STGRAPH_UPSTREAM:-$HOME/Projects/stgraph-upstream}"

if [ -d "$DEST/.git" ]; then
  echo "==> Existing clone at $DEST"
  git -C "$DEST" fetch --quiet origin
else
  echo "==> Cloning $UPSTREAM_URL -> $DEST"
  mkdir -p "$(dirname "$DEST")"
  git clone --quiet "$UPSTREAM_URL" "$DEST"
fi

echo "==> Checking out pinned revision ${UPSTREAM_PIN:0:7}"
git -C "$DEST" checkout --quiet "$UPSTREAM_PIN"

ACTUAL="$(git -C "$DEST" rev-parse HEAD)"
if [ "$ACTUAL" != "$UPSTREAM_PIN" ]; then
  echo "ERROR: HEAD is $ACTUAL, expected $UPSTREAM_PIN" >&2
  exit 1
fi

if [ -n "$(git -C "$DEST" status --porcelain)" ]; then
  echo "WARNING: upstream tree has local modifications." >&2
  echo "         It must stay pristine; instrumentation belongs in oracle/." >&2
fi

echo "==> OK. Upstream pinned at ${UPSTREAM_PIN:0:7} in $DEST"
echo "    Export for the oracle build:  export STGRAPH_UPSTREAM=$DEST"

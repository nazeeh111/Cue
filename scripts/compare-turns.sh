#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .work/nexq
curl -fsSL --retry 2 'https://raw.githubusercontent.com/naxhq/NexQ/c756e9f796adffd3b4f5154049877b80e618836a/src/lib/autoAnswer.ts' -o .work/nexq/autoAnswer.ts
node scripts/compare-turns.mjs
.build/debug/cue-check --turns

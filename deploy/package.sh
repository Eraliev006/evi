#!/usr/bin/env bash
set -euo pipefail
sha=${1:?expected commit SHA}
output=${2:?expected output archive}
[[ $sha =~ ^[a-f0-9]{40}$ && $sha == "$(git rev-parse HEAD)" ]]
git archive --format=tar.gz --output="$output" "$sha" -- \
    package.json pnpm-workspace.yaml pnpm-lock.yaml tsconfig.base.json \
    packages/contracts/{src,package.json,tsconfig.json} \
    apps/{auth,server}/{src,drizzle,drizzle.config.ts,package.json,tsconfig.json}

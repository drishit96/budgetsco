#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

export COREPACK_ENABLE_DOWNLOAD_PROMPT=0

# 1. Resolve required Node version from .nvmrc or package.json#engines.node
REQUIRED_NODE=""
if [ -f "$REPO_DIR/.nvmrc" ]; then
  REQUIRED_NODE="$(tr -d '[:space:]' < "$REPO_DIR/.nvmrc" | sed 's/^v//')"
elif command -v node >/dev/null 2>&1; then
  REQUIRED_NODE="$(node -e '
    const pkg = require(process.argv[1]);
    const match = (pkg.engines?.node || "").match(/\d+/);
    if (match) process.stdout.write(match[0]);
  ' "$REPO_DIR/package.json")"
else
  REQUIRED_NODE="$(awk '
    /"engines"[[:space:]]*:/ { in_engines = 1; next }
    in_engines && /"node"[[:space:]]*:/ {
      if (match($0, /[0-9]+/)) print substr($0, RSTART, RLENGTH)
      exit
    }
    in_engines && /}/ { in_engines = 0 }
  ' "$REPO_DIR/package.json")"
fi

CURRENT_NODE=""
if command -v node >/dev/null 2>&1; then
  CURRENT_NODE="$(node -p 'process.versions.node.split(".")[0]')"
fi

REQUIRED_MAJOR="${REQUIRED_NODE%%.*}"
if [ -n "$REQUIRED_NODE" ] && [ "$CURRENT_NODE" != "$REQUIRED_MAJOR" ]; then
  NVM_BASE="${NVM_DIR:-$HOME/.nvm}"
  NVM_SCRIPT="$NVM_BASE/nvm.sh"
  if [ -s "$NVM_SCRIPT" ]; then
    set +u
    # shellcheck source=/dev/null
    source "$NVM_SCRIPT"
    if ! nvm version "$REQUIRED_NODE" >/dev/null 2>&1 || [ "$(nvm version "$REQUIRED_NODE")" = "N/A" ]; then
      nvm install "$REQUIRED_NODE"
    fi
    nvm use "$REQUIRED_NODE" >/dev/null
    if [ -L "$NVM_BASE/current" ]; then
      ln -sfn "$(dirname "$(dirname "$(nvm which "$REQUIRED_NODE")")")" "$NVM_BASE/current"
    fi
    set -u
  else
    echo "Warning: Node $REQUIRED_NODE is required (found ${CURRENT_NODE:-none}), and nvm was not found at $NVM_SCRIPT." >&2
  fi
fi

# 2. Ensure pnpm matches package.json#packageManager
if command -v node >/dev/null 2>&1; then
  EXPECTED_PNPM="$(node -e '
    const pkg = require(process.argv[1]);
    const match = (pkg.packageManager || "").match(/^pnpm@(.+)$/);
    if (match) process.stdout.write(match[1]);
  ' "$REPO_DIR/package.json")"

  if [ -n "$EXPECTED_PNPM" ] && [ "$(pnpm --dir "$REPO_DIR" -v 2>/dev/null || true)" != "$EXPECTED_PNPM" ]; then
    if command -v corepack >/dev/null 2>&1; then
      corepack enable
      corepack prepare "pnpm@${EXPECTED_PNPM}" --activate
    else
      echo "Warning: pnpm@${EXPECTED_PNPM} is required, and corepack was not found." >&2
    fi
  fi
fi

# 3. Install dependencies, generate Prisma Client, and install Playwright Chromium
pnpm --dir "$REPO_DIR" run setup:env

# 4. Pre-pull test Docker images if Docker is available and running (optional)
if [ -f "$REPO_DIR/docker-compose.test.yml" ] && command -v docker >/dev/null 2>&1 && docker info >/dev/null 2>&1; then
  IMAGES="$(docker compose -f "$REPO_DIR/docker-compose.test.yml" config --images)"
  NEED_PULL=0
  while IFS= read -r img; do
    [ -z "$img" ] && continue
    if ! docker image inspect "$img" >/dev/null 2>&1; then
      NEED_PULL=1
      break
    fi
  done <<< "$IMAGES"

  if [ "$NEED_PULL" -eq 1 ]; then
    docker compose -f "$REPO_DIR/docker-compose.test.yml" pull
  fi
fi

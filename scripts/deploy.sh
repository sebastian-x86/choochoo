#!/usr/bin/env bash
# Copies the addon into the local WoW Forever AddOns folder.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADDONS="${WOW_ADDONS:-/mnt/d/World of Warcraft/_forever_/Interface/AddOns}"

rsync -a --delete \
    --exclude '.*' --exclude 'tools/' --exclude 'scripts/' --exclude 'tests/' \
    "$ROOT/" "$ADDONS/ChooChoo/"

echo "Deployed to $ADDONS/ChooChoo"

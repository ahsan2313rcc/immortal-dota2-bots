#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC_BOTS="$SCRIPT_DIR/bots"

if [ ! -f "$SRC_BOTS/hero_selection.lua" ]; then
    echo "[ERROR] Could not find $SRC_BOTS/hero_selection.lua"
    exit 1
fi

VSCRIPTS_DIR=""
for cand in \
    "$HOME/.local/share/Steam/steamapps/common/dota 2 beta/game/dota/scripts/vscripts" \
    "$HOME/.steam/steam/steamapps/common/dota 2 beta/game/dota/scripts/vscripts" \
    "$HOME/.steam/debian-installation/steamapps/common/dota 2 beta/game/dota/scripts/vscripts"
do
    if [ -d "$cand" ]; then
        VSCRIPTS_DIR="$cand"
        break
    fi
done

if [ -z "$VSCRIPTS_DIR" ]; then
    read -r -p "Enter full path to your 'dota 2 beta' folder: " DOTA_ROOT
    VSCRIPTS_DIR="$DOTA_ROOT/game/dota/scripts/vscripts"
fi

if [ ! -d "$VSCRIPTS_DIR" ]; then
    echo "[ERROR] Folder not found: $VSCRIPTS_DIR"
    exit 1
fi

TARGET_BOTS="$VSCRIPTS_DIR/bots"
if [ -e "$TARGET_BOTS" ] || [ -L "$TARGET_BOTS" ]; then
    BACKUP="${TARGET_BOTS}_backup_$(date +%Y%m%d_%H%M%S)"
    echo "Backing up existing bots folder to $BACKUP"
    mv "$TARGET_BOTS" "$BACKUP"
fi

cp -R "$SRC_BOTS" "$TARGET_BOTS"
echo "Installed ImmortalAI cleanly to: $TARGET_BOTS"
echo "Launch Dota 2 -> Custom Lobbies -> Create -> Edit -> Server Location: Local Host -> Local Dev Script (Unfair)"

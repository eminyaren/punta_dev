#!/bin/bash
set -e
export HOME=$(mktemp -d)
p="$HOME/Library/PuntaWeb"
a="$HOME/Library/Preferences/PuntaWebData"
mkdir -p "$p/data" "$p/cache" "$a"
echo original > "$p/cache/file"
ln -s "$p/cache/file" "$p/data/link"
echo existing > "$a/link"
cat "$p/data/link"
source <(sed -n '/^_punta_map_legacy_path()/,/^mkdir -p "\$LOG_DIR"/{ /^mkdir -p "\$LOG_DIR"/!p; }' vm/punta-session)
cat "$a/link" "$HOME/Library/Caches/PuntaWeb/file"
for link in "$p".punta-backup-*/data/link; do
readlink "$link"
cat "$link"
done

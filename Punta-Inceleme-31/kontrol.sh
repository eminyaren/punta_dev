#!/bin/bash
set -e
for scenario in directory relative absolute empty nested; do (
export HOME=$(mktemp -d)
base="$HOME/Library"
p="$base/PuntaWeb"
mkdir -p "$p/data" "$p/cache/sub"
echo original > "$p/other"
case "$scenario" in
directory) target=../cache; echo original > "$p/cache/file";;
nested) target=../cache/sub; echo original > "$p/cache/sub/file";;
relative) target=../other;;
absolute) target="$p/other";;
empty) target=../cache/sub;;
esac
ln -s "$target" "$p/data/link"
test -e "$p/data/link"
source <(sed -n '/^_punta_map_legacy_path()/,/^mkdir -p "\$LOG_DIR"/{ /^mkdir -p "\$LOG_DIR"/!p; }' vm/punta-session)
echo "$scenario"
for link in "$base/Preferences/PuntaWebData/link" "$p".punta-backup-*/data/link; do
    [[ -L "$link" ]] || continue
    echo "$link -> $(readlink "$link")"
    if [[ -f $link/file ]]; then cat "$link/file"
    elif [[ -f $link ]]; then cat "$link"
    elif [[ -d $link ]]; then echo directory
    else echo broken; fi
done
for f in "$p".punta-backup-*/other; do [[ ! -f $f ]] || echo "backup other: $(cat "$f")"; done
); done

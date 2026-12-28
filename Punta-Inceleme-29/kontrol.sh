#!/bin/bash
set -e
for test in original conflict cache; do (
export HOME=$(mktemp -d)
base=$HOME/Library
mkdir -p "$base/PuntaWeb/"{data,cache} "$base/Preferences"
echo old > "$base/PuntaWeb/bookmarks.plist"
target=../bookmarks.plist
if [[ $test == conflict ]]; then echo new > "$base/Preferences/PuntaWebBookmarks.plist"; fi
if [[ $test == cache ]]; then target=../cache/file; echo old > "$base/PuntaWeb/cache/file"; fi
ln -s "$target" "$base/PuntaWeb/data/link"
echo "$test before=$(cat "$base/PuntaWeb/data/link")"
source <(sed -n '13,152p' vm/punta-session)
echo "$test after=$(cat "$base/Preferences/PuntaWebData/link" 2>/dev/null || echo missing)"
find "$base" -type l -printf '%P -> %l\n'
); done
source <(sed -n '824,840p' PuntaInstaller/punta-install-backend)
getent(){ return 0; }
id(){ echo users; }
usermod(){ echo "mock usermod $*"; return 1; }
awk(){ command awk "$1" "$2" <<DATA
desktop:x:1001:1001::/Users/desktop:/bin/bash
service:x:1002:1002::/home/service:/usr/sbin/nologin
daemon:x:1003:1003::/var/lib/daemon:/bin/bash
DATA
}
eval "$_upgrade_render_script"
d=$(mktemp -d)
{
echo '#include <stdlib.h>
#include <stdio.h>
#include <unistd.h>
int main(int argc,char **argv){
if(argc==1){'
sed -n '4879,4881p;4900,4901p' PuntaWeb/main.m
echo 'setenv("PUNTA_WEB_SOFTWARE","1",1);execl(argv[0],argv[0],"restart",NULL);return 1;}'
sed -n '4886,4891p;4903,4904p' PuntaWeb/main.m
echo 'puts(getenv("WEBKIT_SKIA_ENABLE_CPU_RENDERING"));puts(getenv("GST_PLUGIN_FEATURE_RANK"));}'
} | gcc -x c - -o "$d/envtest"
env -i "$d/envtest"

#!/bin/bash
set -e
for test in original conflict cache directory untracked; do (
export HOME=$(mktemp -d)
base=$HOME/Library
p=$base/PuntaWeb
mkdir -p "$p/"{data,cache} "$base/Preferences"
echo old > "$p/bookmarks.plist"
target=../bookmarks.plist
case $test in
conflict) echo new > "$base/Preferences/PuntaWebBookmarks.plist";;
cache) target=../cache/file; echo old > "$p/cache/file";;
directory) target=../cache; echo old > "$p/cache/file";;
untracked) target=../other; echo old > "$p/other";;
esac
ln -s "$target" "$p/data/link"
test -e "$p/data/link"
source <(sed -n '13,177p' vm/punta-session)
a=$base/Preferences/PuntaWebData/link
echo "$test"
if [[ -e $a ]]; then echo active; cat "$a" 2>/dev/null || ls "$a"; elif [[ -L $a ]]; then echo broken; else echo absent; fi
for b in "$p".punta-backup-*/data/link; do if [[ -L $b ]]; then echo backup; cat "$b" || true; fi; done
); done
d=$(mktemp -d)
{
echo '#include <stdlib.h>
#include <stdio.h>
#include <unistd.h>
#include <string.h>
enum {NO,YES};
typedef int BOOL;
int main(int argc,char **argv){
int gWebSetSkiaCPUEnv=0,gWebSetGstRankEnv=0,hasHW=argc==1;'
sed -n '4883,4918p' PuntaWeb/main.m | sed 's/puntaWebInitEGL()/1/; /wpe_fdo_initialize_shm/d'
echo 'if(argc==1){'
sed -n '3776,3778p' PuntaWeb/main.m
echo 'execl(argv[0],argv[0],"restart",NULL);return 1;}
puts(getenv("WEBKIT_SKIA_ENABLE_CPU_RENDERING"));puts(getenv("GST_PLUGIN_FEATURE_RANK"));}'
} | gcc -x c - -o "$d/envtest"
env -i "$d/envtest"
env -i PUNTA_WEB_VAAPI=1 "$d/envtest"
env -i GST_PLUGIN_FEATURE_RANK=custom:MAX "$d/envtest"

#!/bin/bash
set -eo pipefail
d=$(mktemp -d)
{
cat <<'C'
#include <stdio.h>
#include <stdlib.h>
#include <dirent.h>
#include <unistd.h>
#include <string.h>
typedef int BOOL;
enum {NO,YES};
C
sed -n '5130,5169p' PuntaWeb/main.m | sed 's@/dev/dri@nodes@g;s@/sys/class/drm@drivers@g;/puntaLog/d'
echo 'int main(){BOOL hasHW=puntaHasHardwareGPU();'
sed -n '5193p;5200,5250p' PuntaWeb/main.m | sed 's/puntaWebInitEGL()/1/;/wpe_fdo_initialize_shm/d'
echo 'printf("node=%s cpu=%s threads=%s gpu_threads=%s rank=%s\n",gWebPrimaryRenderNode,getenv("WEBKIT_SKIA_ENABLE_CPU_RENDERING"),getenv("WEBKIT_SKIA_CPU_PAINTING_THREADS"),getenv("WEBKIT_SKIA_GPU_PAINTING_THREADS"),getenv("GST_PLUGIN_FEATURE_RANK"));}'
} | gcc -x c - -o "$d/check"
cd "$d"
mkdir nodes
for n in 128 129; do touch "nodes/renderD$n"; mkdir -p "drivers/renderD$n/device"; done
ln -s /mock/nouveau drivers/renderD128/device/driver
ln -s /mock/i915 drivers/renderD129/device/driver
env -i ./check
env -i PUNTA_WEB_VAAPI=0 ./check
env -i WEBKIT_SKIA_ENABLE_CPU_RENDERING=0 GST_PLUGIN_FEATURE_RANK=custom:MAX ./check
ln -sfn /mock/i915 drivers/renderD128/device/driver
ln -sfn /mock/nouveau drivers/renderD129/device/driver
env -i ./check
env -i PUNTA_WEB_VAAPI=0 ./check

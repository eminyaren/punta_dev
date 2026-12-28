#!/bin/bash
set -e
r=$PWD/iso/work/chroot
lib=$r/usr/lib/x86_64-linux-gnu
d=$(mktemp -d)
gcc -fobjc-exceptions -L$r/usr/lib/gcc/x86_64-linux-gnu/14 -O2 -fconstant-string-class=NSConstantString -DGNUSTEP -DGNUSTEP_BASE_LIBRARY=1 -DGNU_RUNTIME=1 -DGNU_GUI_LIBRARY=1 -I$r/usr/include/x86_64-linux-gnu/GNUstep -I$(echo $r/usr/lib/gcc/x86_64-linux-gnu/*/include | cut -d' ' -f1) -I$lib/glib-2.0/include -I$r/usr/include/{glib-2.0,wpe-webkit-2.0,wpe-1.0,wpe-fdo-1.0,libsoup-3.0,cairo,libdrm,x86_64-linux-gnu} -I$r/usr/include PuntaWeb/main.m -L$lib -Wl,-rpath-link,$lib -lgnustep-gui -lgnustep-base -lobjc -lWPEWebKit-2.0 -lWPEBackend-fdo-1.0 -lwpe-1.0 -lwayland-server -lglib-2.0 -lgobject-2.0 -lgio-2.0 -lEGL -lGLESv2 -lX11 -lXext -l:libm.so.6 -l:libc.so.6 -nodefaultlibs -lgcc -lgcc_s -o "$d/Web"
file "$d/Web"
readelf -d "$d/Web" | grep NEEDED

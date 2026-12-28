#!/bin/bash
set -e
r=$PWD/iso/work/chroot
lib=$r/usr/lib/x86_64-linux-gnu
d=$(mktemp -d)
gcc -fobjc-exceptions -L$r/usr/lib/gcc/x86_64-linux-gnu/14 -O2 -fconstant-string-class=NSConstantString -DGNUSTEP -DGNUSTEP_BASE_LIBRARY=1 -DGNU_RUNTIME=1 -DGNU_GUI_LIBRARY=1 -I$r/usr/include/x86_64-linux-gnu/GNUstep -I$(echo $r/usr/lib/gcc/x86_64-linux-gnu/*/include | cut -d' ' -f1) -I$lib/glib-2.0/include -I$r/usr/include/{glib-2.0,wpe-webkit-2.0,wpe-1.0,wpe-fdo-1.0,libsoup-3.0,cairo,libdrm,x86_64-linux-gnu} -I$r/usr/include -fPIC -shared -IPuntaMenuServer PuntaTheme/PuntaTheme.m PuntaTheme/PuntaFileDialog.m -L$lib -Wl,-rpath-link,$lib -lgnustep-gui -lgnustep-base -lobjc -lcrypt -lX11 -lXext -l:libm.so.6 -l:libc.so.6 -nodefaultlibs -lgcc -lgcc_s -o "$d/Theme"
file "$d/Theme"
readelf -d "$d/Theme" | grep NEEDED

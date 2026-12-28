#!/bin/bash
set -eo pipefail
d=$(mktemp -d)
{
cat <<'C'
#include <stdio.h>
enum {NO,YES};
int frameCompletePending,tabActive=1,exportable=1,isShutDown,isSleeping;
int acks,domFullscreenActive,wpeBackend=1,enters,exits,requests;
#define wpe_view_backend_exportable_fdo_dispatch_frame_complete(x) acks++
#define wpe_view_backend_dispatch_did_enter_fullscreen(x) enters++
#define wpe_view_backend_dispatch_did_exit_fullscreen(x) exits++
#define wpe_view_backend_dispatch_request_exit_fullscreen(x) requests++
void dispatch(void){
C
sed -n '1409,1410p;1412,1414p' PuntaWeb/main.m
echo 'void timer(void){'
sed -n '1388,1391p' PuntaWeb/main.m
echo 'void reactivate(void){ tabActive=1;'
sed -n '1459,1461p' PuntaWeb/main.m
echo '} void notify(int fs)'
sed -n '2085,2088p;2092,2099p' PuntaWeb/main.m
echo 'void leave(void)'
sed -n '2102,2109p' PuntaWeb/main.m
echo 'double schedule(double delay){'
sed -n '1397p' PuntaWeb/main.m
cat <<'C'
return delay;}
int main(){
notify(1); notify(1); notify(0); notify(0);
printf("DOM enter=%d exit=%d request=%d\n",enters,exits,requests);
enters=exits=requests=0;
notify(1); leave(); notify(0);
printf("tab enter=%d exit=%d request=%d\n",enters,exits,requests);
printf("first ack after 16 ms arrival: %.2f ms\n",16+1000*schedule(1./60-.016));
frameCompletePending=1; timer(); printf("active ack=%d\n",acks);
acks=0; frameCompletePending=1; tabActive=0; timer(); reactivate();
printf("reactivated ack=%d pending=%d\n",acks,frameCompletePending);
}
C
} | sed 's/\[self _dispatchFrameComplete\]/dispatch()/g' | gcc -x c - -o "$d/check"
"$d/check"

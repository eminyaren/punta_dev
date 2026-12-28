#!/bin/bash
set -eo pipefail
d=$(mktemp -d)
{
cat <<'C'
#include <stdio.h>
#include <assert.h>
enum {NO,YES};
int frameCompletePending,tabActive=1,exportable=1,isShutDown,isSleeping,scheduled;
int acks,domFullscreenActive,wpeBackend=1,enters,exits,requests;
#define wpe_view_backend_exportable_fdo_dispatch_frame_complete(x) acks++
#define wpe_view_backend_dispatch_did_enter_fullscreen(x) enters++
#define wpe_view_backend_dispatch_did_exit_fullscreen(x) exits++
#define wpe_view_backend_dispatch_request_exit_fullscreen(x) requests++
void dispatch(void){
C
sed -n '1409,1418p;1420,1421p' PuntaWeb/main.m
echo 'void timer(void){scheduled=0;'
sed -n '1389,1392p' PuntaWeb/main.m
echo 'void activity(int active){'
sed -n '1447,1448p;1462,1463p;1466,1470p;1473,1475p' PuntaWeb/main.m
echo 'void notify(int fs)'
sed -n '2094,2097p;2101,2108p' PuntaWeb/main.m
echo 'void leave(void)'
sed -n '2111,2118p' PuntaWeb/main.m
cat <<'C'
int main(){
notify(1); notify(1); notify(0); notify(0);
assert(enters==1 && exits==1 && requests==0);
notify(1); leave(); notify(0);
assert(enters==2 && exits==2 && requests==1);
puts("PASS fullscreen DOM and tab exit");
frameCompletePending=scheduled=1; timer(); timer();
assert(acks==1 && !frameCompletePending);
puts("PASS active frame once");
for(int late=0;late<=1;late++){
acks=0; frameCompletePending=scheduled=1; activity(0);
assert(!scheduled && frameCompletePending);
if(late) timer();
assert(!acks && frameCompletePending);
activity(1); activity(1); timer();
assert(acks==1 && !frameCompletePending);
printf("PASS late=%d reactivated ack=%d pending=%d\n",late,acks,frameCompletePending);
}
acks=0; frameCompletePending=scheduled=1; isShutDown=1; timer();
assert(!acks && !frameCompletePending);
puts("PASS shutdown");
}
C
} | sed 's/\[self _dispatchFrameComplete\]/dispatch()/g;s/\[self _cancelFramePacingTimer\]/scheduled=0/g' | gcc -x c - -o "$d/check"
"$d/check"

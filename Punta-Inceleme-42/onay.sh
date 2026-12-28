#!/bin/bash
set -eo pipefail
d=$(mktemp -d)
{
echo '#include <assert.h>
#include <stdio.h>
#include <stdint.h>
enum {NO,YES};
typedef int BOOL;
int pendingFullscreenAck,isShutDown,pendingFullscreenAckState,acks;
uint64_t fullscreenAckGen;
uint64_t request(int fs){'
sed -n '2251,2254p' PuntaWeb/main.m
echo 'return thisAckGen;}
void resize(void){'
sed -n '2203,2206p' PuntaWeb/main.m
echo 'acks++;printf("ack state=%d count=%d\n",fs,acks);}
void timeout(uint64_t genNum){'
sed -n '2196,2198p' PuntaWeb/main.m | sed 's/\[genNum unsignedLongLongValue\]/genNum/;s/\[self completePendingFullscreenAck\]/resize()/'
echo '}
int main(){
uint64_t a=request(1);resize();assert(acks==1);
uint64_t b=request(0);timeout(a);assert(acks==1 && pendingFullscreenAck);
puts("PASS stale 150ms timer ignored");
timeout(b);timeout(b);assert(acks==2 && !pendingFullscreenAck);
puts("PASS exit acknowledged once");
a=request(1);b=request(0);resize();printf("delayed resize from entry: exit pending=%d\n",pendingFullscreenAck);
}'
} | gcc -x c - -o "$d/check"
"$d/check"

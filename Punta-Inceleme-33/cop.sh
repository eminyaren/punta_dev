#!/bin/bash
set -e
d=$(mktemp -d)
{
echo '#include <stdio.h>
typedef int BOOL;
enum { NO, YES };
static BOOL trashFull;
void pollState(BOOL hasTrash) {
BOOL stateChanged=NO;'
sed -n '1276,1283p' PuntaDock/main.m | sed 's/\[dockView setTrashFull: hasTrash\]/trashFull=hasTrash/'
echo '}
int main(void){
pollState(YES);
printf("initial=%d\n",trashFull);'
sed -n '582p' PuntaDock/main.m | sed 's/\[self setTrashFull: NO\]/trashFull=NO/'
echo 'printf("empty=%d\n",trashFull);
pollState(YES);
pollState(YES);
printf("refilled=1 displayed=%d\n",trashFull);
}'
} | gcc -x c - -o "$d/test"
"$d/test"

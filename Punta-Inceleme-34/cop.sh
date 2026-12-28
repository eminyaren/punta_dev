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
sed -n '1290,1293p' PuntaDock/main.m | sed 's/\[dockView setTrashFull: hasTrash\]/trashFull=hasTrash/;s/\[dockView isTrashFull\]/trashFull/'
echo '}
int main(void){
pollState(YES);
printf("initial=%d\n",trashFull);'
sed -n '592p' PuntaDock/main.m | sed 's/\[self setTrashFull: stillHasTrash\]/trashFull=NO/'
echo 'printf("empty=%d\n",trashFull);
pollState(YES);
pollState(YES);
printf("refilled=1 displayed=%d\n",trashFull);
}'
} | gcc -x c - -o "$d/test"
"$d/test"

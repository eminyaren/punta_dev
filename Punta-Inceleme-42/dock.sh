#!/bin/bash
set -eo pipefail
d=$(mktemp -d)
{
echo '#include <dirent.h>
#include <sys/stat.h>
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef int BOOL;
static pid_t selectPid(const char *want){'
sed -n '598,639p' PuntaDock/main.m | sed 's|/proc|mock|g'
echo 'int main(){printf("%d\n",selectPid("Web"));}'
} | gcc -x c - -o "$d/check"
cd "$d"
for i in 100 200 300; do
mkdir -p mock/$i
echo Web > mock/$i/comm
echo "$i (Web) S" > mock/$i/stat
done
echo '100 (Web) Z' > mock/100/stat
pid=$(./check)
[[ "$pid" == 200 || "$pid" == 300 ]]
echo "PASS selected one live Web PID $pid"
echo '200 (Web) Z' > mock/200/stat
echo '300 (Web) Z' > mock/300/stat
test "$(./check)" = 0
echo 'PASS no live process returns 0'

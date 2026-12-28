#!/bin/bash
set -e
d=$(mktemp -d)
lib=$PWD/iso/work/chroot/usr/lib/x86_64-linux-gnu
export XDG_RUNTIME_DIR=$d
mkdir "$d/a" "$d/b"
echo first > "$d/a/note file.txt"
echo second > "$d/b/note file.txt"
cat > "$d/test.m" <<'C'
#import "PuntaKit/PuntaSDK.h"
#include <sys/wait.h>
#include <assert.h>
int main(int argc,char **argv){
NSAutoreleasePool *pool=[NSAutoreleasePool new];
assert(chdir(argv[1])==0);
NSString *app=@"NotesTest";
if(argc==3){
NSString *p=puntaResolveAbsolutePath(@"note file.txt");
assert(!puntaAcquireSingleInstance(app,nil,p));
return 0;
}
assert(puntaAcquireSingleInstance(app,nil,@""));
pid_t pid=fork();
if(pid==0){execl(argv[0],argv[0],argv[2],"child",NULL);_exit(1);}
int status;waitpid(pid,&status,0);assert(status==0);
NSArray *a=puntaDrainSingleInstancePayloads(app);
assert([a count]==1);
NSString *s=[NSString stringWithContentsOfFile:[a objectAtIndex:0] encoding:NSUTF8StringEncoding error:NULL];
assert([s isEqualToString:@"second\n"]);
assert([puntaDrainSingleInstancePayloads(app) count]==0);
puts("PASS two processes, delayed receiver, relative filename with space, correct second file, empty queue after drain");
NSString *bad=[puntaRuntimeDir() stringByAppendingPathComponent:@"handoff_NotesTest/bad.req"];
FILE *f=fopen([bad UTF8String],"wb");assert(f);fputc(255,f);fclose(f);
NSArray *r=puntaDrainSingleInstancePayloads(app);
printf("invalid UTF-8 request: count=%lu payload_length=%lu file_exists=%d\n",(unsigned long)[r count],(unsigned long)[[r objectAtIndex:0] length],access([bad UTF8String],F_OK)==0);
[pool drain];return 0;}
C
sed -n '6p' Punta-Inceleme-41/Notes.sh | sed 's|PuntaNotes/main.m|-I. "$d/test.m" -Wl,--dynamic-linker,$lib/ld-linux-x86-64.so.2 -Wl,-rpath,$lib|' > "$d/build"
r=$PWD/iso/work/chroot
source "$d/build"
LD_LIBRARY_PATH="$lib" "$d/Notes" "$d/a" "$d/b" primary

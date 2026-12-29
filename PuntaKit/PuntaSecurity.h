#ifndef Punta_SECURITY_H
#define Punta_SECURITY_H

#import <Foundation/Foundation.h>
#include <sys/stat.h>
#include <unistd.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <dirent.h>

/* ============================================================================
 * PuntaKit Merkezi Güvenlik Yardımcıları (Pure static inline — .prefPane güvenli)
 * - puntaShellQuote: POSIX tek-tırnak kaçışı (kabuk enjeksiyonunu önler)
 * - puntaIsSafeArchiveMember: zip-slip / path traversal kontrolü
 * - puntaRuntimeDir: 0700 izinli, UID doğrulamalı kullanıcı IPC dizini
 * ============================================================================ */

static inline NSString *puntaShellQuote(NSString *s)
{
    if (!s) return @"''";
    NSString *esc = [s stringByReplacingOccurrencesOfString: @"'" withString: @"'\\''"];
    return [NSString stringWithFormat: @"'%@'", esc];
}

static inline BOOL puntaIsSafeArchiveMember(NSString *member)
{
    if (!member || [member length] == 0) return NO;
    NSString *trimmed = [member stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed length] == 0) return YES;
    if ([trimmed hasPrefix: @"/"] || [trimmed hasPrefix: @"\\"]) return NO;
    NSArray *parts = [trimmed componentsSeparatedByString: @"/"];
    NSUInteger i;
    for (i = 0; i < [parts count]; i++) {
        NSString *p = [parts objectAtIndex: i];
        if ([p isEqualToString: @".."]) return NO;
    }
    return YES;
}

static inline NSString *puntaRuntimeDir(void)
{
    uid_t uid = getuid();
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    struct stat st;
    if (xdg && xdg[0] == '/' && lstat(xdg, &st) == 0 &&
        S_ISDIR(st.st_mode) && !S_ISLNK(st.st_mode) && st.st_uid == uid) {
        NSString *d = [[NSString stringWithUTF8String: xdg] stringByAppendingPathComponent: @"punta"];
        mkdir([d UTF8String], 0700);
        if (lstat([d UTF8String], &st) == 0 && S_ISDIR(st.st_mode) && st.st_uid == uid) {
            return d;
        }
    }
    NSString *fb = [NSString stringWithFormat: @"/tmp/punta-rt-%d", (int)uid];
    mkdir([fb UTF8String], 0700);
    chmod([fb UTF8String], 0700);
    return fb;
}

static inline int puntaRunPrivileged(NSString *shellCmd)
{
    if (!shellCmd || [shellCmd length] == 0) return 1;
    if (geteuid() == 0) {
        return system([shellCmd UTF8String]);
    }
    NSString *q = puntaShellQuote(shellCmd);
    const char *ask = (access("/usr/local/bin/punta-askpass", X_OK) == 0) ? "/usr/local/bin/punta-askpass"
                    : (access("/usr/bin/punta-askpass", X_OK) == 0) ? "/usr/bin/punta-askpass" : NULL;
    NSString *full = ask
        ? [NSString stringWithFormat: @"sudo -n /bin/sh -c %@ >/dev/null 2>&1 || SUDO_ASKPASS='%s' sudo -A /bin/sh -c %@", q, ask, q]
        : [NSString stringWithFormat: @"sudo -n /bin/sh -c %@ >/dev/null 2>&1", q];
    return system([full UTF8String]);
}

/* Read /proc/<pid>/stat state character and starttime (field 22, clock ticks since boot).
 * Handles process names containing spaces or parentheses by scanning from the last ')'. */
static inline BOOL puntaReadProcStatAndTicks(pid_t pid, char *outState, unsigned long long *outStartTicks)
{
    if (outState) *outState = '\0';
    if (outStartTicks) *outStartTicks = 0ULL;
    if (pid <= 0) return NO;
    char spath[64];
    snprintf(spath, sizeof(spath), "/proc/%d/stat", (int)pid);
    FILE *fp = fopen(spath, "r");
    if (!fp) return NO;
    char buf[1024];
    size_t n = fread(buf, 1, sizeof(buf) - 1, fp);
    fclose(fp);
    if (n == 0) return NO;
    buf[n] = '\0';
    char *rp = strrchr(buf, ')');
    if (!rp || rp[1] != ' ' || rp[2] == '\0') return NO;
    char st = rp[2];
    if (outState) *outState = st;
    /* Field 3 is state (rp+2); field 22 is starttime (index 20 starting at field 3) */
    const char *p = rp + 2;
    int field = 3;
    unsigned long long ticks = 0ULL;
    while (*p && field < 22) {
        while (*p && *p != ' ') p++;
        while (*p == ' ') p++;
        field++;
    }
    if (field == 22 && *p >= '0' && *p <= '9') {
        ticks = strtoull(p, NULL, 10);
    }
    if (outStartTicks) *outStartTicks = ticks;
    return YES;
}

/* Verify PID is alive, owned by current UID, not a zombie/dead task, matches expected startTicks
 * (when > 0, blocking recycled PIDs), and matches expectedProc via exe/cmdline/comm. */
static inline BOOL puntaVerifyLiveProcessIdentity(pid_t pid, NSString *expectedProc, unsigned long long expectedStartTicks)
{
    if (pid <= 0) return NO;
    char pbuf[64];
    snprintf(pbuf, sizeof(pbuf), "/proc/%d", (int)pid);
    struct stat st;
    if (stat(pbuf, &st) != 0 || st.st_uid != getuid()) return NO;

    char pstate = '\0';
    unsigned long long actualTicks = 0ULL;
    if (!puntaReadProcStatAndTicks(pid, &pstate, &actualTicks)) return NO;
    if (pstate == 'Z' || pstate == 'X' || pstate == 'x' || pstate == '\0') return NO;
    if (expectedStartTicks > 0ULL && actualTicks != expectedStartTicks) return NO;

    if (!expectedProc || [expectedProc length] == 0) return YES;
    const char *want = [expectedProc UTF8String];
    if (!want || want[0] == '\0') return YES;

    /* 1. Check /proc/<pid>/exe basename */
    char lpath[64], lbuf[512];
    snprintf(lpath, sizeof(lpath), "/proc/%d/exe", (int)pid);
    ssize_t ln = readlink(lpath, lbuf, sizeof(lbuf) - 1);
    if (ln > 0) {
        lbuf[ln] = '\0';
        const char *bn = strrchr(lbuf, '/');
        bn = bn ? (bn + 1) : lbuf;
        if (strcmp(bn, want) == 0) return YES;
    }

    /* 2. Check /proc/<pid>/comm (exact or Linux 15-char truncation match) */
    snprintf(lpath, sizeof(lpath), "/proc/%d/comm", (int)pid);
    FILE *cf = fopen(lpath, "r");
    if (cf) {
        char cbuf[128] = {0};
        BOOL okRead = (fgets(cbuf, sizeof(cbuf), cf) != NULL);
        fclose(cf);
        if (okRead) {
            size_t clen = strlen(cbuf);
            while (clen > 0 && (cbuf[clen - 1] == '\n' || cbuf[clen - 1] == '\r')) cbuf[--clen] = '\0';
            if (strcmp(cbuf, want) == 0) return YES;
            if (clen == 15 && strncmp(cbuf, want, 15) == 0) return YES;
        }
    }

    /* 3. Check argv[0] basename from /proc/<pid>/cmdline */
    snprintf(lpath, sizeof(lpath), "/proc/%d/cmdline", (int)pid);
    FILE *af = fopen(lpath, "r");
    if (af) {
        char abuf[512] = {0};
        size_t an = fread(abuf, 1, sizeof(abuf) - 1, af);
        fclose(af);
        if (an > 0) {
            abuf[an] = '\0';
            const char *bn = strrchr(abuf, '/');
            bn = bn ? (bn + 1) : abuf;
            if (strcmp(bn, want) == 0) return YES;
        }
    }
    return NO;
}

#endif /* Punta_SECURITY_H */

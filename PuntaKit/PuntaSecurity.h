#ifndef Punta_SECURITY_H
#define Punta_SECURITY_H

#import <Foundation/Foundation.h>
#include <sys/stat.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <fcntl.h>
#include <errno.h>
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

static inline BOOL puntaVerifyOwnedDirFd(const char *path, uid_t uid, BOOL createIfMissing)
{
    if (!path || path[0] != '/') return NO;
    struct stat st;
    if (lstat(path, &st) != 0) {
        if (!createIfMissing || errno != ENOENT) return NO;
        if (mkdir(path, 0700) != 0 && errno != EEXIST) return NO;
        if (lstat(path, &st) != 0) return NO;
    }
    /* Never chmod/fchmod if path is not a real directory owned by uid (P46-04 / MENU-14) */
    if (!S_ISDIR(st.st_mode) || S_ISLNK(st.st_mode) || st.st_uid != uid) {
        return NO;
    }
    int dfd = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (dfd < 0) return NO;
    if (fstat(dfd, &st) != 0 || !S_ISDIR(st.st_mode) || st.st_uid != uid) {
        close(dfd);
        return NO;
    }
    if ((st.st_mode & 0777) != 0700) {
        if (fchmod(dfd, 0700) != 0) {
            close(dfd);
            return NO;
        }
        if (fstat(dfd, &st) != 0 || (st.st_mode & 0700) != 0700) {
            close(dfd);
            return NO;
        }
    }
    close(dfd);
    return (access(path, R_OK | W_OK | X_OK) == 0);
}

static inline NSString *puntaRuntimeDir(void)
{
    uid_t uid = getuid();
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    char dir[256];
    if (xdg && xdg[0] == '/' && strlen(xdg) < 200) {
        struct stat xst;
        int xfd = open(xdg, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
        if (xfd >= 0) {
            BOOL xok = (fstat(xfd, &xst) == 0 && S_ISDIR(xst.st_mode) && xst.st_uid == uid);
            close(xfd);
            if (xok) {
                int dn = snprintf(dir, sizeof(dir), "%s/punta", xdg);
                if (dn > 0 && dn < (int)sizeof(dir) && puntaVerifyOwnedDirFd(dir, uid, YES)) {
                    return [NSString stringWithUTF8String: dir];
                }
            }
        }
    }
    int fn = snprintf(dir, sizeof(dir), "/tmp/punta-rt-%d", (int)uid);
    if (fn > 0 && fn < (int)sizeof(dir) && puntaVerifyOwnedDirFd(dir, uid, YES)) {
        return [NSString stringWithUTF8String: dir];
    }
    /* Same strict failure contract as puntawm and PuntaScreen.h (P46-04 / MENU-13) */
    return nil;
}

static inline NSString *puntaRuntimePath(NSString *relComponent)
{
    if (!relComponent || [relComponent length] == 0) return nil;
    NSString *rt = puntaRuntimeDir();
    if (!rt || [rt length] == 0) return nil;
    return [rt stringByAppendingPathComponent: relComponent];
}

/* Strictly validate Unix domain socket path for AF_UNIX sun_path (P47-01 / PLAYER-01..02).
 * Rejects nil, empty, relative, embedded-NUL, or overlong paths WITHOUT silent truncation. */
static inline BOOL puntaValidateUnixSocketPath(NSString *sockPath, struct sockaddr_un *outAddr)
{
    if (!sockPath || [sockPath length] == 0) return NO;
    const char *utf8 = [sockPath UTF8String];
    if (!utf8 || utf8[0] != '/') return NO;
    NSUInteger byteLen = [sockPath lengthOfBytesUsingEncoding: NSUTF8StringEncoding];
    size_t cLen = strlen(utf8);
    if (byteLen == 0 || cLen != (size_t)byteLen) return NO; /* Reject embedded NUL */
    size_t cap = sizeof(((struct sockaddr_un *)0)->sun_path);
    if (cLen + 1 > cap) return NO; /* Reject without truncating */
    if (outAddr) {
        memset(outAddr, 0, sizeof(*outAddr));
        outAddr->sun_family = AF_UNIX;
        memcpy(outAddr->sun_path, utf8, cLen + 1);
    }
    return YES;
}

/* Atomically write screen_locked marker into verified runtime dir (P47-02 / MENU-16..17). */
static inline BOOL puntaWriteRuntimeLockMarker(int *outErrno)
{
    if (outErrno) *outErrno = 0;
    NSString *rtDir = puntaRuntimeDir();
    if (!rtDir || [rtDir length] == 0) {
        if (outErrno) *outErrno = ENOENT;
        return NO;
    }
    NSString *tmpPath = [rtDir stringByAppendingPathComponent:
                         [NSString stringWithFormat: @".screen_locked.tmp.%d", (int)getpid()]];
    NSString *dstPath = [rtDir stringByAppendingPathComponent: @"screen_locked"];
    const char *tmpC = [tmpPath UTF8String];
    const char *dstC = [dstPath UTF8String];
    if (!tmpC || !dstC) {
        if (outErrno) *outErrno = EINVAL;
        return NO;
    }
    int fd = open(tmpC, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (fd < 0) {
        if (outErrno) *outErrno = errno;
        return NO;
    }
    ssize_t wr = write(fd, "1\n", 2);
    int wrErr = errno;
    int cr = close(fd);
    int clErr = errno;
    if (wr != 2) {
        if (outErrno) *outErrno = wrErr ? wrErr : EIO;
        unlink(tmpC);
        return NO;
    }
    if (cr != 0) {
        if (outErrno) *outErrno = clErr ? clErr : EIO;
        unlink(tmpC);
        return NO;
    }
    if (rename(tmpC, dstC) != 0) {
        if (outErrno) *outErrno = errno;
        unlink(tmpC);
        return NO;
    }
    struct stat st;
    if (lstat(dstC, &st) != 0 || !S_ISREG(st.st_mode) || st.st_uid != getuid()) {
        if (outErrno) *outErrno = EIO;
        return NO;
    }
    return YES;
}

/* Remove screen_locked from active runtime dir AND any owned XDG/fallback dir (prevents orphan markers). */
static inline void puntaClearAllRuntimeLockMarkers(void)
{
    uid_t uid = getuid();
    NSString *rtDir = puntaRuntimeDir();
    if (rtDir && [rtDir length] > 0) {
        NSString *lp = [rtDir stringByAppendingPathComponent: @"screen_locked"];
        if ([lp UTF8String]) unlink([lp UTF8String]);
    }
    const char *xdg = getenv("XDG_RUNTIME_DIR");
    char dir[256], marker[300];
    if (xdg && xdg[0] == '/' && strlen(xdg) < 200) {
        int dn = snprintf(dir, sizeof(dir), "%s/punta", xdg);
        if (dn > 0 && dn < (int)sizeof(dir) && puntaVerifyOwnedDirFd(dir, uid, NO)) {
            int mn = snprintf(marker, sizeof(marker), "%s/screen_locked", dir);
            if (mn > 0 && mn < (int)sizeof(marker)) unlink(marker);
        }
    }
    int fn = snprintf(dir, sizeof(dir), "/tmp/punta-rt-%d", (int)uid);
    if (fn > 0 && fn < (int)sizeof(dir) && puntaVerifyOwnedDirFd(dir, uid, NO)) {
        int mn = snprintf(marker, sizeof(marker), "%s/screen_locked", dir);
        if (mn > 0 && mn < (int)sizeof(marker)) unlink(marker);
    }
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

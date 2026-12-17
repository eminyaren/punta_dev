#ifndef Punta_SECURITY_H
#define Punta_SECURITY_H

#import <Foundation/Foundation.h>
#include <sys/stat.h>
#include <unistd.h>
#include <stdlib.h>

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

#endif /* Punta_SECURITY_H */

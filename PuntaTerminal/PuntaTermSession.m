#import "PuntaTermSession.h"
#include <pty.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <signal.h>
#include <pwd.h>
#include <stdlib.h>
#include <string.h>

#define TERM_DEF_COLOR 0xFFFFFFFFU
#define MAX_SCROLLBACK 2000

static unsigned int ansi256Color(int idx)
{
    static const unsigned int base16[16] = {
        0x1e222a, 0xe06c75, 0x98c379, 0xe5c07b,
        0x61afef, 0xc678dd, 0x56b6c2, 0xabb2bf,
        0x5c6370, 0xf07178, 0xb5e890, 0xffd68a,
        0x7ec8ff, 0xdc98f0, 0x76d6e2, 0xffffff
    };
    if (idx < 0) idx = 0;
    if (idx < 16) return base16[idx];
    if (idx < 232) {
        int n = idx - 16;
        int r = (n / 36) % 6;
        int g = (n / 6) % 6;
        int b = n % 6;
        int rv = r ? (55 + r * 40) : 0;
        int gv = g ? (55 + g * 40) : 0;
        int bv = b ? (55 + b * 40) : 0;
        return (unsigned int)((rv << 16) | (gv << 8) | bv);
    }
    int gray = 8 + (idx - 232) * 10;
    return (unsigned int)((gray << 16) | (gray << 8) | gray);
}

@implementation PuntaTermSession

- (PuntaTermCell) blankCell
{
    PuntaTermCell c;
    c.ch = ' ';
    c.fg = TERM_DEF_COLOR;
    c.bg = TERM_DEF_COLOR;
    c.attrs = 0;
    return c;
}

- (void) clearGrid: (PuntaTermCell *)g cols: (int)c rows: (int)r
{
    int i, n = c * r;
    PuntaTermCell blank = [self blankCell];
    for (i = 0; i < n; i++) g[i] = blank;
}

- (id) initWithCols: (int)c rows: (int)r
{
    return [self initWithCols: c rows: r workingDirectory: nil];
}

- (id) initWithCols: (int)c rows: (int)r workingDirectory: (NSString *)cwd
{
    self = [super init];
    if (self) {
        cols = c > 10 ? c : 80;
        rows = r > 4 ? r : 24;
        scrollTop = 0;
        scrollBot = rows - 1;
        cursorVisible = YES;
        curFg = TERM_DEF_COLOR;
        curBg = TERM_DEF_COLOR;
        title = [@"Punta Terminal" retain];
        scrollback = [[NSMutableArray alloc] init];

        grid = calloc((size_t)(cols * rows), sizeof(PuntaTermCell));
        altGrid = calloc((size_t)(cols * rows), sizeof(PuntaTermCell));
        [self clearGrid: grid cols: cols rows: rows];
        [self clearGrid: altGrid cols: cols rows: rows];

        struct winsize ws;
        memset(&ws, 0, sizeof(ws));
        ws.ws_col = (unsigned short)cols;
        ws.ws_row = (unsigned short)rows;

        const char *reqCwd = (cwd && [cwd length] > 0) ? [cwd fileSystemRepresentation] : getenv("PUNTA_TERM_CWD");
        char *targetDir = (reqCwd && reqCwd[0]) ? strdup(reqCwd) : NULL;

        masterFd = -1;
        pid_t pid = forkpty(&masterFd, NULL, NULL, &ws);
        if (pid != 0) free(targetDir);
        if (pid == 0) {
            setenv("TERM", "xterm-256color", 1);
            setenv("COLORTERM", "truecolor", 1);
            unsetenv("PUNTA_TERM_CWD");
            struct passwd *pw = getpwuid(getuid());
            const char *shell = (pw && pw->pw_shell && pw->pw_shell[0]) ? pw->pw_shell : "/bin/bash";
            const char *home = (pw && pw->pw_dir && pw->pw_dir[0]) ? pw->pw_dir : getenv("HOME");
            if (targetDir && chdir(targetDir) == 0) {
                /* started in requested working directory */
            } else if (home) {
                chdir(home);
            }
            free(targetDir);
            execl(shell, shell, "-i", (char *)NULL);
            execl("/bin/bash", "/bin/bash", "-i", (char *)NULL);
            _exit(127);
        } else if (pid > 0) {
            childPid = pid;
            int fl = fcntl(masterFd, F_GETFL, 0);
            if (fl >= 0) fcntl(masterFd, F_SETFL, fl | O_NONBLOCK);
            pollTimer = [NSTimer scheduledTimerWithTimeInterval: 0.02
                                                          target: self
                                                        selector: @selector(onPoll:)
                                                        userInfo: nil
                                                         repeats: YES];
        } else {
            childExited = YES;
        }
    }
    return self;
}

- (void) closeSession
{
    [pollTimer invalidate];
    pollTimer = nil;
    if (masterFd >= 0) { close(masterFd); masterFd = -1; }
    if (childPid > 0 && !childExited) {
        kill(childPid, SIGHUP);
        waitpid(childPid, NULL, WNOHANG);
        childExited = YES;
    }
}

- (void) dealloc
{
    [self closeSession];
    if (grid) free(grid);
    if (altGrid) free(altGrid);
    RELEASE(scrollback);
    RELEASE(title);
    [super dealloc];
}

- (void) setDelegate: (id<PuntaTermSessionDelegate>)del { delegate = del; }
- (int) cols { return cols; }
- (int) rows { return rows; }
- (int) curX { return curX; }
- (int) curY { return curY; }
- (BOOL) cursorVisible { return cursorVisible; }
- (BOOL) appCursorKeys { return appCursorKeys; }
- (BOOL) altScreen { return altScreen; }
- (NSUInteger) scrollbackCount { return altScreen ? 0 : [scrollback count]; }
- (NSString *) title { return title; }

- (PuntaTermCell *) activeGrid { return altScreen ? altGrid : grid; }

- (void) scrollRegionUp: (int)top bottom: (int)bot lines: (int)n
{
    PuntaTermCell *g = [self activeGrid];
    if (top < 0) top = 0;
    if (bot >= rows) bot = rows - 1;
    if (top >= bot || n <= 0) return;

    int k;
    for (k = 0; k < n; k++) {
        if (!altScreen && top == 0) {
            NSData *rowData = [NSData dataWithBytes: &g[0] length: (NSUInteger)(cols * sizeof(PuntaTermCell))];
            [scrollback addObject: rowData];
            if ([scrollback count] > MAX_SCROLLBACK) [scrollback removeObjectAtIndex: 0];
        }
        int r;
        for (r = top; r < bot; r++) {
            memcpy(&g[r * cols], &g[(r + 1) * cols], (size_t)(cols * sizeof(PuntaTermCell)));
        }
        PuntaTermCell blank = [self blankCell];
        int c;
        for (c = 0; c < cols; c++) g[bot * cols + c] = blank;
    }
}

- (void) scrollRegionDown: (int)top bottom: (int)bot lines: (int)n
{
    PuntaTermCell *g = [self activeGrid];
    if (top < 0) top = 0;
    if (bot >= rows) bot = rows - 1;
    if (top >= bot || n <= 0) return;

    int k;
    for (k = 0; k < n; k++) {
        int r;
        for (r = bot; r > top; r--) {
            memcpy(&g[r * cols], &g[(r - 1) * cols], (size_t)(cols * sizeof(PuntaTermCell)));
        }
        PuntaTermCell blank = [self blankCell];
        int c;
        for (c = 0; c < cols; c++) g[top * cols + c] = blank;
    }
}

- (void) putChar: (unichar)ch
{
    if (curX >= cols) {
        curX = 0;
        if (curY >= scrollBot) [self scrollRegionUp: scrollTop bottom: scrollBot lines: 1];
        else if (curY < rows - 1) curY++;
    }
    PuntaTermCell *g = [self activeGrid];
    PuntaTermCell *cell = &g[curY * cols + curX];
    cell->ch = ch;
    cell->fg = curFg;
    cell->bg = curBg;
    cell->attrs = curAttrs;
    curX++;
}

- (void) handleSGR: (int *)p count: (int)cnt
{
    if (cnt == 0) {
        curFg = TERM_DEF_COLOR; curBg = TERM_DEF_COLOR; curAttrs = 0;
        return;
    }
    int i;
    for (i = 0; i < cnt; i++) {
        int v = p[i];
        if (v == 0) {
            curFg = TERM_DEF_COLOR; curBg = TERM_DEF_COLOR; curAttrs = 0;
        } else if (v == 1) {
            curAttrs |= 1;
        } else if (v == 4) {
            curAttrs |= 4;
        } else if (v == 7) {
            curAttrs |= 2;
        } else if (v == 22) {
            curAttrs &= ~1;
        } else if (v == 24) {
            curAttrs &= ~4;
        } else if (v == 27) {
            curAttrs &= ~2;
        } else if (v >= 30 && v <= 37) {
            curFg = ansi256Color(v - 30);
        } else if (v == 39) {
            curFg = TERM_DEF_COLOR;
        } else if (v >= 40 && v <= 47) {
            curBg = ansi256Color(v - 40);
        } else if (v == 49) {
            curBg = TERM_DEF_COLOR;
        } else if (v >= 90 && v <= 97) {
            curFg = ansi256Color(8 + (v - 90));
        } else if (v >= 100 && v <= 107) {
            curBg = ansi256Color(8 + (v - 100));
        } else if (v == 38 || v == 48) {
            BOOL isFg = (v == 38);
            if (i + 2 < cnt && p[i + 1] == 5) {
                unsigned int col = ansi256Color(p[i + 2]);
                if (isFg) curFg = col; else curBg = col;
                i += 2;
            } else if (i + 4 < cnt && p[i + 1] == 2) {
                unsigned int col = (unsigned int)(((p[i + 2] & 0xFF) << 16) |
                                                  ((p[i + 3] & 0xFF) << 8) |
                                                   (p[i + 4] & 0xFF));
                if (isFg) curFg = col; else curBg = col;
                i += 4;
            }
        }
    }
}

- (void) handleCSI: (char)cmd
{
    BOOL priv = (csiLen > 0 && csiBuf[0] == '?');
    const char *s = priv ? (csiBuf + 1) : csiBuf;
    int p[16];
    int cnt = 0;
    if (*s != '\0') {
        char tmp[128];
        strncpy(tmp, s, sizeof(tmp) - 1);
        tmp[sizeof(tmp) - 1] = '\0';
        char *tok = tmp;
        while (tok && cnt < 16) {
            p[cnt++] = atoi(tok);
            char *semi = strchr(tok, ';');
            if (!semi) break;
            tok = semi + 1;
        }
    }
    int p0 = (cnt > 0 && p[0] > 0) ? p[0] : 1;
    int p1 = (cnt > 1 && p[1] > 0) ? p[1] : 1;
    PuntaTermCell *g = [self activeGrid];
    PuntaTermCell blank = [self blankCell];

    if (priv) {
        if (cmd == 'h' || cmd == 'l') {
            BOOL set = (cmd == 'h');
            int k;
            for (k = 0; k < cnt; k++) {
                if (p[k] == 1) appCursorKeys = set;
                else if (p[k] == 25) cursorVisible = set;
                else if (p[k] == 1049 || p[k] == 47) {
                    if (set && !altScreen) {
                        altScreen = YES;
                        [self clearGrid: altGrid cols: cols rows: rows];
                        curX = 0; curY = 0;
                    } else if (!set && altScreen) {
                        altScreen = NO;
                    }
                }
            }
        }
        return;
    }

    switch (cmd) {
        case 'A': curY -= p0; if (curY < 0) curY = 0; break;
        case 'B': curY += p0; if (curY >= rows) curY = rows - 1; break;
        case 'C': curX += p0; if (curX >= cols) curX = cols - 1; break;
        case 'D': curX -= p0; if (curX < 0) curX = 0; break;
        case 'G': curX = p0 - 1; if (curX >= cols) curX = cols - 1; break;
        case 'd': curY = p0 - 1; if (curY >= rows) curY = rows - 1; break;
        case 'H': case 'f':
            curY = (cnt > 0 ? p0 : 1) - 1;
            curX = (cnt > 1 ? p1 : 1) - 1;
            if (curY < 0) curY = 0;
            if (curY >= rows) curY = rows - 1;
            if (curX < 0) curX = 0;
            if (curX >= cols) curX = cols - 1;
            break;
        case 'J': {
            int mode = (cnt > 0) ? p[0] : 0;
            int i;
            if (mode == 2 || mode == 3) {
                [self clearGrid: g cols: cols rows: rows];
                if (mode == 3 && !altScreen) [scrollback removeAllObjects];
            } else if (mode == 0) {
                for (i = curY * cols + curX; i < cols * rows; i++) g[i] = blank;
            } else if (mode == 1) {
                for (i = 0; i <= curY * cols + curX && i < cols * rows; i++) g[i] = blank;
            }
            break;
        }
        case 'K': {
            int mode = (cnt > 0) ? p[0] : 0;
            int start = (mode == 0) ? curX : 0;
            int end   = (mode == 1) ? curX + 1 : cols;
            int c;
            for (c = start; c < end && c < cols; c++) g[curY * cols + c] = blank;
            break;
        }
        case 'L': [self scrollRegionDown: curY bottom: scrollBot lines: p0]; break;
        case 'M': [self scrollRegionUp: curY bottom: scrollBot lines: p0]; break;
        case 'P': {
            int n = p0, c;
            if (curX + n > cols) n = cols - curX;
            for (c = curX; c < cols - n; c++) g[curY * cols + c] = g[curY * cols + c + n];
            for (c = cols - n; c < cols; c++) g[curY * cols + c] = blank;
            break;
        }
        case '@': {
            int n = p0, c;
            if (curX + n > cols) n = cols - curX;
            for (c = cols - 1; c >= curX + n; c--) g[curY * cols + c] = g[curY * cols + c - n];
            for (c = curX; c < curX + n; c++) g[curY * cols + c] = blank;
            break;
        }
        case 'X': {
            int n = p0, c;
            for (c = curX; c < curX + n && c < cols; c++) g[curY * cols + c] = blank;
            break;
        }
        case 'S': [self scrollRegionUp: scrollTop bottom: scrollBot lines: p0]; break;
        case 'T': [self scrollRegionDown: scrollTop bottom: scrollBot lines: p0]; break;
        case 'r':
            scrollTop = (cnt > 0 ? p0 : 1) - 1;
            scrollBot = (cnt > 1 ? p1 : rows) - 1;
            if (scrollTop < 0) scrollTop = 0;
            if (scrollBot >= rows) scrollBot = rows - 1;
            curX = 0; curY = 0;
            break;
        case 's': savedX = curX; savedY = curY; break;
        case 'u': curX = savedX; curY = savedY; break;
        case 'm': [self handleSGR: p count: cnt]; break;
        default: break;
    }
}

- (void) processByte: (unsigned char)b
{
    if (parseState == 3) {
        /* OSC until BEL or ST */
        if (b == 0x07) { parseState = 0; return; }
        if (b == 0x1B) { parseState = 1; return; }
        return;
    }
    if (parseState == 4) {
        parseState = 0;
        return;
    }
    if (parseState == 1) {
        if (b == '[') { parseState = 2; csiLen = 0; csiBuf[0] = '\0'; return; }
        if (b == ']') { parseState = 3; return; }
        if (b == '(' || b == ')' || b == '*' || b == '+') { parseState = 4; return; }
        if (b == 'M') {
            if (curY <= scrollTop) [self scrollRegionDown: scrollTop bottom: scrollBot lines: 1];
            else curY--;
        } else if (b == 'D') {
            if (curY >= scrollBot) [self scrollRegionUp: scrollTop bottom: scrollBot lines: 1];
            else curY++;
        } else if (b == '7') { savedX = curX; savedY = curY; }
        else if (b == '8') { curX = savedX; curY = savedY; }
        parseState = 0;
        return;
    }
    if (parseState == 2) {
        if ((b >= '0' && b <= '9') || b == ';' || b == '?' || b == '>' || b == '!') {
            if (csiLen < (int)sizeof(csiBuf) - 1) {
                csiBuf[csiLen++] = (char)b;
                csiBuf[csiLen] = '\0';
            }
            return;
        }
        parseState = 0;
        [self handleCSI: (char)b];
        return;
    }

    if (b == 0x1B) { parseState = 1; utfNeed = 0; return; }
    if (b == '\r') { curX = 0; return; }
    if (b == '\n' || b == '\v' || b == '\f') {
        if (curY >= scrollBot) [self scrollRegionUp: scrollTop bottom: scrollBot lines: 1];
        else if (curY < rows - 1) curY++;
        return;
    }
    if (b == '\b') { if (curX > 0) curX--; return; }
    if (b == '\t') {
        int nextTab = ((curX / 8) + 1) * 8;
        curX = (nextTab < cols) ? nextTab : (cols - 1);
        return;
    }
    if (b == 0x07) { NSBeep(); return; }
    if (b < 0x20) return;

    if (b < 0x80) {
        utfNeed = 0;
        [self putChar: (unichar)b];
        return;
    }

    /* UTF-8 multi-byte */
    if ((b & 0xE0) == 0xC0) { utfBuf[0] = b; utfLen = 1; utfNeed = 2; }
    else if ((b & 0xF0) == 0xE0) { utfBuf[0] = b; utfLen = 1; utfNeed = 3; }
    else if ((b & 0xF8) == 0xF0) { utfBuf[0] = b; utfLen = 1; utfNeed = 4; }
    else if ((b & 0xC0) == 0x80 && utfNeed > 0) {
        utfBuf[utfLen++] = b;
        if (utfLen == utfNeed) {
            utfBuf[utfLen] = '\0';
            NSString *s = [[[NSString alloc] initWithBytes: utfBuf length: (NSUInteger)utfLen encoding: NSUTF8StringEncoding] autorelease];
            if (s && [s length] > 0) [self putChar: [s characterAtIndex: 0]];
            utfNeed = 0;
        }
    } else {
        utfNeed = 0;
    }
}

- (void) onPoll: (NSTimer *)t
{
    if (masterFd < 0) return;
    unsigned char buf[4096];
    BOOL changed = NO;
    ssize_t n;
    while ((n = read(masterFd, buf, sizeof(buf))) > 0) {
        changed = YES;
        ssize_t i;
        for (i = 0; i < n; i++) [self processByte: buf[i]];
    }
    if (changed && delegate) [delegate termSessionDidUpdate: self];

    int st = 0;
    if (childPid > 0 && waitpid(childPid, &st, WNOHANG) > 0) {
        childExited = YES;
        [pollTimer invalidate];
        pollTimer = nil;
        if (delegate) [delegate termSessionDidExit: self];
    }
}

- (void) resizeCols: (int)c rows: (int)r
{
    if (c < 10) c = 10;
    if (r < 4) r = 4;
    if (c == cols && r == rows) return;

    PuntaTermCell *newGrid = calloc((size_t)(c * r), sizeof(PuntaTermCell));
    PuntaTermCell *newAlt  = calloc((size_t)(c * r), sizeof(PuntaTermCell));
    [self clearGrid: newGrid cols: c rows: r];
    [self clearGrid: newAlt  cols: c rows: r];

    int minC = c < cols ? c : cols;
    int minR = r < rows ? r : rows;
    int y;
    for (y = 0; y < minR; y++) {
        memcpy(&newGrid[y * c], &grid[y * cols], (size_t)(minC * sizeof(PuntaTermCell)));
        memcpy(&newAlt[y * c],  &altGrid[y * cols], (size_t)(minC * sizeof(PuntaTermCell)));
    }
    free(grid); free(altGrid);
    grid = newGrid; altGrid = newAlt;
    cols = c; rows = r;
    scrollTop = 0; scrollBot = rows - 1;
    if (curX >= cols) curX = cols - 1;
    if (curY >= rows) curY = rows - 1;

    if (masterFd >= 0) {
        struct winsize ws;
        memset(&ws, 0, sizeof(ws));
        ws.ws_col = (unsigned short)cols;
        ws.ws_row = (unsigned short)rows;
        ioctl(masterFd, TIOCSWINSZ, &ws);
        pid_t pgrp = tcgetpgrp(masterFd);
        if (pgrp > 0) kill(-pgrp, SIGWINCH);
        else if (childPid > 0) kill(childPid, SIGWINCH);
    }
}

- (void) sendBytes: (const char *)bytes length: (NSUInteger)len
{
    if (masterFd >= 0 && bytes && len > 0) {
        write(masterFd, bytes, len);
    }
}

- (void) sendString: (NSString *)str
{
    if (!str) return;
    NSData *d = [str dataUsingEncoding: NSUTF8StringEncoding];
    if (d && [d length] > 0) {
        [self sendBytes: (const char *)[d bytes] length: [d length]];
    }
}

- (void) clearScrollbackAndScreen
{
    [scrollback removeAllObjects];
    [self clearGrid: [self activeGrid] cols: cols rows: rows];
    curX = 0; curY = 0;
    if (delegate) [delegate termSessionDidUpdate: self];
}

- (const PuntaTermCell *) rowCellsAtDisplayRow: (int)dRow scrollOffset: (NSInteger)scrollOff outCols: (int *)outCols
{
    if (altScreen || scrollOff <= 0) {
        if (outCols) *outCols = cols;
        if (dRow < 0 || dRow >= rows) return NULL;
        PuntaTermCell *g = [self activeGrid];
        return &g[dRow * cols];
    }
    NSInteger sbCnt = (NSInteger)[scrollback count];
    if (scrollOff > sbCnt) scrollOff = sbCnt;
    NSInteger virtualRow = (sbCnt - scrollOff) + dRow;
    if (virtualRow < sbCnt) {
        NSData *rowData = [scrollback objectAtIndex: (NSUInteger)virtualRow];
        if (outCols) *outCols = (int)([rowData length] / sizeof(PuntaTermCell));
        return (const PuntaTermCell *)[rowData bytes];
    }
    NSInteger gr = virtualRow - sbCnt;
    if (outCols) *outCols = cols;
    if (gr < 0 || gr >= rows) return NULL;
    return &grid[gr * cols];
}

@end

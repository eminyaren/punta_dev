#import "PuntaCEFBridge.h"
#import <GNUstepGUI/GSDisplayServer.h>
#import "../PuntaKit/PuntaLocalize.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <unistd.h>
#include <dirent.h>
#include <pthread.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>

#define CEF_X11 1
#include "include/cef_api_hash.h"
#include "include/capi/cef_app_capi.h"
#include "include/capi/cef_browser_capi.h"
#include "include/capi/cef_browser_process_handler_capi.h"
#include "include/capi/cef_client_capi.h"
#include "include/capi/cef_command_line_capi.h"
#include "include/capi/cef_cookie_capi.h"
#include "include/capi/cef_display_handler_capi.h"
#include "include/capi/cef_download_handler_capi.h"
#include "include/capi/cef_download_item_capi.h"
#include "include/capi/cef_find_handler_capi.h"
#include "include/capi/cef_frame_capi.h"
#include "include/capi/cef_life_span_handler_capi.h"
#include "include/capi/cef_load_handler_capi.h"
#include "include/capi/cef_request_context_capi.h"
#include "include/capi/cef_string_visitor_capi.h"

/* ============================================================================
 * Helpers: CEF UTF-16 <-> NSString
 * ============================================================================ */
static void puntaCefStrFromNS(NSString *ns, cef_string_t *out)
{
    memset(out, 0, sizeof(*out));
    if (!ns) return;
    const char *u8 = [ns UTF8String];
    if (u8) cef_string_utf8_to_utf16(u8, strlen(u8), out);
}

static void puntaCefStrFromC(const char *u8, cef_string_t *out)
{
    memset(out, 0, sizeof(*out));
    if (u8) cef_string_utf8_to_utf16(u8, strlen(u8), out);
}

static NSString *puntaNSFromCefStr(const cef_string_t *cs)
{
    if (!cs || !cs->str || cs->length == 0) return @"";
    cef_string_utf8_t u8;
    memset(&u8, 0, sizeof(u8));
    cef_string_utf16_to_utf8(cs->str, cs->length, &u8);
    NSString *res = u8.str ? [NSString stringWithUTF8String: u8.str] : @"";
    cef_string_utf8_clear(&u8);
    return res ? res : @"";
}

/* ============================================================================
 * X11 Helpers (NSWindow -> XID, _NET_WM_STATE_FULLSCREEN)
 * ============================================================================ */
static Display *gCefXDpy = NULL;
static volatile int gCefXErrSeq = 0;

static int puntaCefXErrHandler(Display *d, XErrorEvent *e)
{
    (void)d; (void)e;
    __sync_add_and_fetch(&gCefXErrSeq, 1);
    return 0;
}

static Display *puntaCefXDisplay(void)
{
    if (!gCefXDpy) {
        gCefXDpy = XOpenDisplay(NULL);
        if (gCefXDpy) {
            /* Install once at startup — never swap XSetErrorHandler per-call while CEF threads run */
            XSetErrorHandler(puntaCefXErrHandler);
        }
    }
    return gCefXDpy;
}

static BOOL puntaCefIsValidX11Window(Display *dpy, Window w)
{
    if (!dpy || w == None) return NO;
    XWindowAttributes attr;
    int errBefore = __sync_fetch_and_add(&gCefXErrSeq, 0);
    Status st = XGetWindowAttributes(dpy, w, &attr);
    XSync(dpy, False);
    return (st != 0 && __sync_fetch_and_add(&gCefXErrSeq, 0) == errBefore);
}

static Window puntaCefFindWindowByPid(Display *dpy, Window node, Atom pidAtom, unsigned long targetPid)
{
    if (!dpy || node == None) return None;
    Atom actType = None;
    int actFmt = 0;
    unsigned long nitems = 0, bytesAfter = 0;
    unsigned char *prop = NULL;
    if (XGetWindowProperty(dpy, node, pidAtom, 0, 1, False, XA_CARDINAL,
                           &actType, &actFmt, &nitems, &bytesAfter, &prop) == Success && prop) {
        unsigned long wp = *(unsigned long *)prop;
        XFree(prop);
        if (wp == targetPid) return node;
    }
    Window root = None, parent = None, *children = NULL;
    unsigned int nchild = 0;
    Window found = None;
    if (XQueryTree(dpy, node, &root, &parent, &children, &nchild) && children) {
        unsigned int i;
        for (i = 0; i < nchild && found == None; i++) {
            found = puntaCefFindWindowByPid(dpy, children[i], pidAtom, targetPid);
        }
        XFree(children);
    }
    return found;
}

unsigned long puntaWebResolveX11Window(NSWindow *nsWin)
{
    if (!nsWin) return 0;
    Display *dpy = puntaCefXDisplay();
    if (!dpy) return 0;
    NSInteger wn = [nsWin windowNumber];
    void *dev = [GSCurrentServer() windowDevice: (int)wn];
    if (dev) {
        Window cand = (Window)(uintptr_t)dev;
        if (puntaCefIsValidX11Window(dpy, cand)) return (unsigned long)cand;
    }
    return 0;
}

void puntaWebSetWindowFullscreen(NSWindow *nsWin, BOOL enable)
{
    if (!nsWin) return;
    Display *dpy = puntaCefXDisplay();
    if (!dpy) return;
    Window xw = (Window)puntaWebResolveX11Window(nsWin);
    if (xw == None) return;
    Atom wmState = XInternAtom(dpy, "_NET_WM_STATE", False);
    Atom wmFs    = XInternAtom(dpy, "_NET_WM_STATE_FULLSCREEN", False);
    XEvent ev;
    memset(&ev, 0, sizeof(ev));
    ev.type = ClientMessage;
    ev.xclient.window = xw;
    ev.xclient.message_type = wmState;
    ev.xclient.format = 32;
    ev.xclient.data.l[0] = enable ? 1 : 0;
    ev.xclient.data.l[1] = (long)wmFs;
    ev.xclient.data.l[2] = 0;
    ev.xclient.data.l[3] = 1;
    XSendEvent(dpy, DefaultRootWindow(dpy), False,
               SubstructureRedirectMask | SubstructureNotifyMask, &ev);
    XFlush(dpy);
}

/* ============================================================================
 * Shared CEF Globals & Downloads Registry
 * ============================================================================ */
static BOOL gCefInitialized = NO;
static NSString *gCefDownloadDir = nil;
static NSMutableArray *gCefDownloads = nil;
static id gCefDownloadObserverTarget = nil;
static SEL gCefDownloadObserverSel = NULL;
static cef_request_context_t *gCefIncognitoCtx = NULL;

NSMutableArray *puntaCEFDownloadsList(void)
{
    if (!gCefDownloads) gCefDownloads = [[NSMutableArray alloc] init];
    return gCefDownloads;
}

void puntaCEFSetDownloadObserver(id target, SEL sel)
{
    gCefDownloadObserverTarget = target;
    gCefDownloadObserverSel = sel;
}

static void puntaCEFNotifyDownloadsChanged(void)
{
    if (gCefDownloadObserverTarget && gCefDownloadObserverSel &&
        [gCefDownloadObserverTarget respondsToSelector: gCefDownloadObserverSel]) {
        [gCefDownloadObserverTarget performSelectorOnMainThread: gCefDownloadObserverSel
                                                     withObject: nil
                                                  waitUntilDone: NO];
    }
}

void puntaCEFPauseDownloadAtIndex(NSUInteger idx)
{
    NSMutableArray *list = puntaCEFDownloadsList();
    if (idx >= [list count]) return;
    NSMutableDictionary *d = [list objectAtIndex: idx];
    cef_download_item_callback_t *cb = (cef_download_item_callback_t *)[[d objectForKey: @"cefCancelPtr"] pointerValue];
    if (cb && cb->pause) {
        cb->pause(cb);
    }
    [d setObject: @"Paused" forKey: @"status"];
    puntaCEFNotifyDownloadsChanged();
}

void puntaCEFResumeDownloadAtIndex(NSUInteger idx)
{
    NSMutableArray *list = puntaCEFDownloadsList();
    if (idx >= [list count]) return;
    NSMutableDictionary *d = [list objectAtIndex: idx];
    cef_download_item_callback_t *cb = (cef_download_item_callback_t *)[[d objectForKey: @"cefCancelPtr"] pointerValue];
    if (cb && cb->resume) {
        cb->resume(cb);
        [d setObject: @"Downloading" forKey: @"status"];
        puntaCEFNotifyDownloadsChanged();
    }
}

void puntaCEFCancelDownloadAtIndex(NSUInteger idx)
{
    NSMutableArray *list = puntaCEFDownloadsList();
    if (idx >= [list count]) return;
    NSMutableDictionary *d = [list objectAtIndex: idx];
    cef_download_item_callback_t *cb = (cef_download_item_callback_t *)[[d objectForKey: @"cefCancelPtr"] pointerValue];
    if (cb) {
        cb->cancel(cb);
        cb->base.release(&cb->base);
        [d removeObjectForKey: @"cefCancelPtr"];
    }
    [d setObject: @"Cancelled" forKey: @"status"];
    puntaCEFNotifyDownloadsChanged();
}

void puntaCEFCancelAllDownloads(void)
{
    NSMutableArray *list = puntaCEFDownloadsList();
    NSUInteger i;
    for (i = 0; i < [list count]; i++) {
        NSMutableDictionary *d = [list objectAtIndex: i];
        cef_download_item_callback_t *cb = (cef_download_item_callback_t *)[[d objectForKey: @"cefCancelPtr"] pointerValue];
        if (cb) {
            cb->cancel(cb);
            cb->base.release(&cb->base);
            [d removeObjectForKey: @"cefCancelPtr"];
        }
    }
}

/* ============================================================================
 * Singleton cef_app_t (Command-line switches for X11 + GPU + VA-API)
 * ============================================================================ */
static void CEF_CALLBACK app_add_ref(cef_base_ref_counted_t *self) { (void)self; }
static int  CEF_CALLBACK app_release(cef_base_ref_counted_t *self) { (void)self; return 0; }
static int  CEF_CALLBACK app_has_one_ref(cef_base_ref_counted_t *self) { (void)self; return 1; }
static int  CEF_CALLBACK app_has_at_least_one_ref(cef_base_ref_counted_t *self) { (void)self; return 1; }

static BOOL puntaCefHasHardwareGPU(void)
{
    DIR *dir = opendir("/dev/dri");
    if (!dir) return NO;
    BOOL found = NO;
    struct dirent *ent;
    char devpath[128], drvpath[160], linkbuf[256];
    while ((ent = readdir(dir)) != NULL) {
        if (strncmp(ent->d_name, "renderD", 7) != 0) continue;
        snprintf(devpath, sizeof(devpath), "/dev/dri/%s", ent->d_name);
        if (access(devpath, R_OK | W_OK) != 0) continue;
        snprintf(drvpath, sizeof(drvpath), "/sys/class/drm/%s/device/driver", ent->d_name);
        ssize_t n = readlink(drvpath, linkbuf, sizeof(linkbuf) - 1);
        if (n > 0) {
            linkbuf[n] = '\0';
            const char *base = strrchr(linkbuf, '/');
            base = base ? (base + 1) : linkbuf;
            if (strcmp(base, "i915") == 0 || strcmp(base, "xe") == 0 ||
                strcmp(base, "amdgpu") == 0 || strcmp(base, "radeon") == 0 ||
                strcmp(base, "nvidia") == 0) {
                found = YES;
                break;
            }
        }
    }
    closedir(dir);
    return found;
}

static void CEF_CALLBACK app_on_before_cmd_line(
    cef_app_t *self,
    const cef_string_t *process_type,
    cef_command_line_t *cl)
{
    (void)self;
    if (!cl || !cl->is_valid(cl)) return;
    if (process_type && process_type->length > 0) return;

    cef_string_t k, v;
    puntaCefStrFromC("ozone-platform", &k);
    puntaCefStrFromC("x11", &v);
    cl->append_switch_with_value(cl, &k, &v);
    cef_string_clear(&k); cef_string_clear(&v);

    puntaCefStrFromC("password-store", &k);
    puntaCefStrFromC("basic", &v);
    cl->append_switch_with_value(cl, &k, &v);
    cef_string_clear(&k); cef_string_clear(&v);

    if (puntaCefHasHardwareGPU()) {
        puntaCefStrFromC("enable-features", &k);
        puntaCefStrFromC("VaapiVideoDecoder,VaapiIgnoreDriverChecks", &v);
        cl->append_switch_with_value(cl, &k, &v);
        cef_string_clear(&k); cef_string_clear(&v);

        puntaCefStrFromC("ignore-gpu-blocklist", &k);
        cl->append_switch(cl, &k);
        cef_string_clear(&k);

        puntaCefStrFromC("enable-gpu-rasterization", &k);
        cl->append_switch(cl, &k);
        cef_string_clear(&k);
    } else {
        /* VirtualBox / QEMU without real hardware DRI GPU: avoid broken VA-API/GL GPU process */
        puntaCefStrFromC("disable-gpu", &k);
        cl->append_switch(cl, &k);
        cef_string_clear(&k);
    }

    const char *flags[] = {
        "no-first-run",
        "disable-sync",
        "disable-gpu-sandbox",
        "disable-component-update",
        "disable-background-networking",
        NULL
    };
    int i;
    for (i = 0; flags[i]; i++) {
        puntaCefStrFromC(flags[i], &k);
        cl->append_switch(cl, &k);
        cef_string_clear(&k);
    }
}

/* Helper for dispatching X11 & download updates onto GNUstep main runloop */
typedef enum {
    PUNTA_CEF_STATE_UNINIT = 0,
    PUNTA_CEF_STATE_RUNNING = 1,
    PUNTA_CEF_STATE_CLOSING = 2,
    PUNTA_CEF_STATE_SHUTDOWN = 3
} PuntaCefRunState;

static volatile int gCefRunState = PUNTA_CEF_STATE_UNINIT;
static volatile int gCefLiveClients = 0;
static volatile int gCefLiveBrowsers = 0;
static volatile int gCefLiveReqCtxHandlers = 0;
static volatile unsigned long gCefCreateAttemptSeq = 0;
static pthread_mutex_t gCefPopupsLock = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t gCefRchTraceLock = PTHREAD_MUTEX_INITIALIZER;
static NSMutableArray *gCefOpenPopups = nil;
static NSMutableArray *gCefOpenBrowsers = nil;
static NSString *gCefShutdownDiag = nil;

typedef struct PuntaCefRchTraceEntry {
    void *addr;
    int kind; /* 1=base, 2=shared */
    int cefAdds;
    int cefRels;
    int localRels;
    int wrapConsumed;
    int freeCount;
} PuntaCefRchTraceEntry;

static PuntaCefRchTraceEntry gCefRchTrace[128];
static unsigned int gCefRchTraceNext = 0;

typedef struct PuntaCefReqCtxHandler {
    cef_request_context_handler_t handler;
    volatile int refcount;
    volatile int cefAddsSeen;
    volatile int cefRelsSeen;
    int traceSlot;
    int kind;
} PuntaCefReqCtxHandler;

static void puntaRchDestroyIfZero(PuntaCefReqCtxHandler *h, BOOL fromLocal)
{
    pthread_mutex_lock(&gCefRchTraceLock);
    if (h->traceSlot >= 0 && h->traceSlot < 128 && gCefRchTrace[h->traceSlot].addr == h) {
        if (fromLocal) gCefRchTrace[h->traceSlot].localRels++;
        else gCefRchTrace[h->traceSlot].cefRels++;
    }
    pthread_mutex_unlock(&gCefRchTraceLock);

    if (__sync_sub_and_fetch(&h->refcount, 1) == 0) {
        pthread_mutex_lock(&gCefRchTraceLock);
        if (h->traceSlot >= 0 && h->traceSlot < 128 && gCefRchTrace[h->traceSlot].addr == h) {
            gCefRchTrace[h->traceSlot].freeCount++;
        }
        pthread_mutex_unlock(&gCefRchTraceLock);
        free(h);
        __sync_sub_and_fetch(&gCefLiveReqCtxHandlers, 1);
    }
}

static void CEF_CALLBACK rch_add_ref(cef_base_ref_counted_t *base)
{
    PuntaCefReqCtxHandler *h = (PuntaCefReqCtxHandler *)base;
    __sync_add_and_fetch(&h->cefAddsSeen, 1);
    __sync_add_and_fetch(&h->refcount, 1);
    pthread_mutex_lock(&gCefRchTraceLock);
    if (h->traceSlot >= 0 && h->traceSlot < 128 && gCefRchTrace[h->traceSlot].addr == h) {
        gCefRchTrace[h->traceSlot].cefAdds++;
    }
    pthread_mutex_unlock(&gCefRchTraceLock);
}
static int CEF_CALLBACK rch_release(cef_base_ref_counted_t *base)
{
    PuntaCefReqCtxHandler *h = (PuntaCefReqCtxHandler *)base;
    __sync_add_and_fetch(&h->cefRelsSeen, 1);
    int prev = __sync_fetch_and_add(&h->refcount, 0);
    puntaRchDestroyIfZero(h, NO);
    return (prev == 1) ? 1 : 0;
}
static int CEF_CALLBACK rch_has_one(cef_base_ref_counted_t *base)
{
    return (__sync_fetch_and_add(&((PuntaCefReqCtxHandler *)base)->refcount, 0) == 1) ? 1 : 0;
}
static int CEF_CALLBACK rch_has_any(cef_base_ref_counted_t *base)
{
    return (__sync_fetch_and_add(&((PuntaCefReqCtxHandler *)base)->refcount, 0) > 0) ? 1 : 0;
}

static void puntaRchLocalRelease(PuntaCefReqCtxHandler *h)
{
    if (!h) return;
    puntaRchDestroyIfZero(h, YES);
}

static PuntaCefReqCtxHandler *puntaCreateReqCtxHandler(int kind)
{
    PuntaCefReqCtxHandler *h = (PuntaCefReqCtxHandler *)calloc(1, sizeof(PuntaCefReqCtxHandler));
    if (!h) return NULL;
    /* Start with refcount==2: 1 transferred ref for CEF + 1 local observer ref (P47-08 / WEB-26..27) */
    h->refcount = 2;
    h->kind = kind;
    h->traceSlot = -1;
    pthread_mutex_lock(&gCefRchTraceLock);
    int slot = (int)(gCefRchTraceNext % 128U);
    gCefRchTraceNext++;
    memset(&gCefRchTrace[slot], 0, sizeof(gCefRchTrace[slot]));
    gCefRchTrace[slot].addr = h;
    gCefRchTrace[slot].kind = kind;
    h->traceSlot = slot;
    pthread_mutex_unlock(&gCefRchTraceLock);
    __sync_add_and_fetch(&gCefLiveReqCtxHandlers, 1);
    h->handler.base.size = sizeof(cef_request_context_handler_t);
    h->handler.base.add_ref = rch_add_ref;
    h->handler.base.release = rch_release;
    h->handler.base.has_one_ref = rch_has_one;
    h->handler.base.has_at_least_one_ref = rch_has_any;
    return h;
}

static BOOL puntaFinalizeReqCtxHandlerTransfer(PuntaCefReqCtxHandler *h)
{
    if (!h) return NO;
    /* Single atomic monotonic check: CefCToCppRefCounted::Wrap releases the transferred param ref
     * on BOTH success and post-wrap failure (cefRelsSeen >= 1), and leaves it 0 on early reject. */
    BOOL hConsumed = (__sync_fetch_and_add(&h->cefRelsSeen, 0) > 0);
    pthread_mutex_lock(&gCefRchTraceLock);
    if (h->traceSlot >= 0 && h->traceSlot < 128 && gCefRchTrace[h->traceSlot].addr == h) {
        gCefRchTrace[h->traceSlot].wrapConsumed = hConsumed ? 1 : 0;
    }
    pthread_mutex_unlock(&gCefRchTraceLock);
    if (!hConsumed) {
        puntaRchLocalRelease(h);
    }
    puntaRchLocalRelease(h);
    return hConsumed;
}

NSString *puntaCEFHandlerRefTraceSummary(void)
{
    NSMutableString *s = [NSMutableString stringWithFormat: @"live=%d ",
                          __sync_fetch_and_add(&gCefLiveReqCtxHandlers, 0)];
    pthread_mutex_lock(&gCefRchTraceLock);
    int i;
    for (i = 0; i < 128; i++) {
        if (!gCefRchTrace[i].addr) continue;
        [s appendFormat: @"[k=%d a=%d r=%d l=%d w=%d f=%d] ",
         gCefRchTrace[i].kind, gCefRchTrace[i].cefAdds, gCefRchTrace[i].cefRels,
         gCefRchTrace[i].localRels, gCefRchTrace[i].wrapConsumed, gCefRchTrace[i].freeCount];
    }
    pthread_mutex_unlock(&gCefRchTraceLock);
    return s;
}

static void puntaCefCloseBrowserArrayLockedSnap(NSArray *snap)
{
    if (!snap) return;
    NSUInteger i;
    for (i = 0; i < [snap count]; i++) {
        cef_browser_t *br = (cef_browser_t *)[[snap objectAtIndex: i] pointerValue];
        if (br) {
            cef_browser_host_t *host = br->get_host(br);
            if (host) {
                host->close_browser(host, 1);
                host->base.release(&host->base);
            }
            br->base.release(&br->base);
        }
    }
}

static void puntaCefCloseAllPopups(void)
{
    NSMutableArray *snap = [NSMutableArray array];
    pthread_mutex_lock(&gCefPopupsLock);
    NSUInteger i;
    if (gCefOpenPopups) {
        for (i = 0; i < [gCefOpenPopups count]; i++) {
            cef_browser_t *br = (cef_browser_t *)[[gCefOpenPopups objectAtIndex: i] pointerValue];
            if (br) {
                br->base.add_ref(&br->base);
                [snap addObject: [NSValue valueWithPointer: br]];
            }
        }
    }
    if (gCefOpenBrowsers) {
        for (i = 0; i < [gCefOpenBrowsers count]; i++) {
            cef_browser_t *br = (cef_browser_t *)[[gCefOpenBrowsers objectAtIndex: i] pointerValue];
            if (br) {
                br->base.add_ref(&br->base);
                [snap addObject: [NSValue valueWithPointer: br]];
            }
        }
    }
    pthread_mutex_unlock(&gCefPopupsLock);

    /* CEF close_browser calls MUST stay outside gCefPopupsLock (P45-06) */
    puntaCefCloseBrowserArrayLockedSnap(snap);
}

@interface PuntaCefPumpHelper : NSObject
- (void) destroyContainerNum: (NSNumber *)num;
- (void) setPopupTitleDict: (NSDictionary *)info;
- (void) releaseObjOnMain: (id)obj;
- (void) addDownloadEntryDict: (NSDictionary *)info;
- (void) updateDownloadEntryDict: (NSDictionary *)info;
- (void) finalizeShutdownIfReady;
@end

static PuntaCefPumpHelper *gCefPumpHelper = nil;

static void puntaCefOnCounterDecremented(void)
{
    if (__sync_fetch_and_add(&gCefRunState, 0) != PUNTA_CEF_STATE_CLOSING) return;
    if (__sync_fetch_and_add(&gCefLiveClients, 0) == 0 &&
        __sync_fetch_and_add(&gCefLiveBrowsers, 0) == 0 &&
        gCefPumpHelper) {
        [gCefPumpHelper performSelectorOnMainThread: @selector(finalizeShutdownIfReady)
                                         withObject: nil
                                      waitUntilDone: NO];
    }
}

@implementation PuntaCefPumpHelper

- (void) finalizeShutdownIfReady
{
    if (__sync_fetch_and_add(&gCefLiveClients, 0) > 0 ||
        __sync_fetch_and_add(&gCefLiveBrowsers, 0) > 0) {
        return;
    }
    if (__sync_bool_compare_and_swap(&gCefRunState, PUNTA_CEF_STATE_CLOSING, PUNTA_CEF_STATE_SHUTDOWN)) {
        gCefInitialized = NO;
        cef_shutdown();
    }
}

- (void) destroyContainerNum: (NSNumber *)num
{
    unsigned long cw = [num unsignedLongValue];
    if (cw == 0) return;
    Display *dpy = puntaCefXDisplay();
    if (!dpy) return;
    XDestroyWindow(dpy, (Window)cw);
    XFlush(dpy);
}

- (void) setPopupTitleDict: (NSDictionary *)info
{
    unsigned long xw = [[info objectForKey: @"xwin"] unsignedLongValue];
    NSString *title = [info objectForKey: @"title"];
    if (xw == 0 || !title || [title length] == 0) return;
    Display *dpy = puntaCefXDisplay();
    if (!dpy) return;
    const char *u8 = [title UTF8String];
    if (!u8) return;
    XStoreName(dpy, (Window)xw, u8);
    Atom netName = XInternAtom(dpy, "_NET_WM_NAME", False);
    Atom utf8 = XInternAtom(dpy, "UTF8_STRING", False);
    if (netName != None && utf8 != None) {
        XChangeProperty(dpy, (Window)xw, netName, utf8, 8, PropModeReplace,
                        (const unsigned char *)u8, (int)strlen(u8));
    }
    XFlush(dpy);
}

- (void) releaseObjOnMain: (id)obj
{
    [obj release];
}

- (void) addDownloadEntryDict: (NSDictionary *)info
{
    if (!info) return;
    NSMutableArray *list = puntaCEFDownloadsList();
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithDictionary: info];
    [list insertObject: entry atIndex: 0];
    puntaCEFNotifyDownloadsChanged();
}

- (void) updateDownloadEntryDict: (NSDictionary *)info
{
    if (!info) return;
    uint32_t dlId = [[info objectForKey: @"cefId"] unsignedIntValue];
    cef_download_item_callback_t *newCb = (cef_download_item_callback_t *)[[info objectForKey: @"cefCancelPtr"] pointerValue];

    NSMutableArray *list = puntaCEFDownloadsList();
    NSMutableDictionary *entry = nil;
    NSUInteger i;
    for (i = 0; i < [list count]; i++) {
        NSMutableDictionary *d = [list objectAtIndex: i];
        if ([[d objectForKey: @"cefId"] unsignedIntValue] == dlId) {
            entry = d;
            break;
        }
    }
    if (!entry) {
        if (newCb) newCb->base.release(&newCb->base);
        return;
    }

    NSString *fullPath = [info objectForKey: @"path"];
    if (fullPath && [fullPath length] > 0) {
        [entry setObject: fullPath forKey: @"path"];
        [entry setObject: [fullPath lastPathComponent] forKey: @"filename"];
    }
    NSNumber *rec = [info objectForKey: @"receivedBytes"];
    NSNumber *tot = [info objectForKey: @"totalBytes"];
    NSNumber *spd = [info objectForKey: @"speed"];
    NSNumber *prg = [info objectForKey: @"progress"];
    if (rec) [entry setObject: rec forKey: @"receivedBytes"];
    if (tot) [entry setObject: tot forKey: @"totalBytes"];
    if (spd) [entry setObject: spd forKey: @"speed"];
    if (prg) [entry setObject: prg forKey: @"progress"];

    cef_download_item_callback_t *oldCb = (cef_download_item_callback_t *)[[entry objectForKey: @"cefCancelPtr"] pointerValue];
    NSString *status = [info objectForKey: @"status"];
    if (status) {
        [entry setObject: status forKey: @"status"];
    }
    BOOL isTerminal = (status && ([status isEqualToString: @"Completed"] || [status isEqualToString: @"Cancelled"]));
    if (isTerminal) {
        if (oldCb) { oldCb->base.release(&oldCb->base); [entry removeObjectForKey: @"cefCancelPtr"]; }
        if (newCb) { newCb->base.release(&newCb->base); }
    } else if (newCb) {
        if (oldCb) oldCb->base.release(&oldCb->base);
        [entry setObject: [NSValue valueWithPointer: newCb] forKey: @"cefCancelPtr"];
    }
    puntaCEFNotifyDownloadsChanged();
}
@end

static cef_browser_process_handler_t gCefBPH;
static cef_app_t gCefApp;

static cef_browser_process_handler_t *CEF_CALLBACK app_get_bph(cef_app_t *self)
{
    (void)self;
    return &gCefBPH;
}

static void puntaInitCefAppStruct(void)
{
    static BOOL inited = NO;
    if (inited) return;
    inited = YES;
    memset(&gCefBPH, 0, sizeof(gCefBPH));
    gCefBPH.base.size = sizeof(cef_browser_process_handler_t);
    gCefBPH.base.add_ref = app_add_ref;
    gCefBPH.base.release = app_release;
    gCefBPH.base.has_one_ref = app_has_one_ref;
    gCefBPH.base.has_at_least_one_ref = app_has_at_least_one_ref;
    /* MTML mode (multi_threaded_message_loop = 1): never register external pump callback */
    gCefBPH.on_schedule_message_pump_work = NULL;

    memset(&gCefApp, 0, sizeof(gCefApp));
    gCefApp.base.size = sizeof(cef_app_t);
    gCefApp.base.add_ref = app_add_ref;
    gCefApp.base.release = app_release;
    gCefApp.base.has_one_ref = app_has_one_ref;
    gCefApp.base.has_at_least_one_ref = app_has_at_least_one_ref;
    gCefApp.on_before_command_line_processing = app_on_before_cmd_line;
    gCefApp.get_browser_process_handler = app_get_bph;
}

int puntaCEFBootstrap(int argc, char **argv)
{
    XInitThreads();
    cef_api_hash(CEF_API_VERSION, 0);
    puntaInitCefAppStruct();
    cef_main_args_t main_args;
    main_args.argc = argc;
    main_args.argv = argv;
    return cef_execute_process(&main_args, &gCefApp, NULL);
}

BOOL puntaCEFInitialize(int argc, char **argv, NSString *cacheRoot, NSString *cefResDir, NSString *downloadDir)
{
    if (gCefInitialized) return YES;
    puntaInitCefAppStruct();
    ASSIGN(gCefDownloadDir, downloadDir);

    /* Ensure unique root_cache_path per running Web process if another instance holds the lock */
    NSString *effectiveCache = cacheRoot;
    NSString *lockFile = [cacheRoot stringByAppendingPathComponent: @"SingletonLock"];
    if ([[NSFileManager defaultManager] fileExistsAtPath: lockFile]) {
        /* If SingletonLock points to another alive PID, isolate secondary Web window cache */
        char lbuf[256] = {0};
        ssize_t ln = readlink([lockFile UTF8String], lbuf, sizeof(lbuf) - 1);
        if (ln > 0) {
            char *dash = strrchr(lbuf, '-');
            if (dash && atoi(dash + 1) > 0 && kill((pid_t)atoi(dash + 1), 0) == 0) {
                effectiveCache = [NSString stringWithFormat: @"%@_%d", cacheRoot, (int)getpid()];
            }
        }
    }
    [[NSFileManager defaultManager] createDirectoryAtPath: effectiveCache
                              withIntermediateDirectories: YES
                                               attributes: nil
                                                    error: NULL];

    cef_main_args_t main_args;
    main_args.argc = argc;
    main_args.argv = argv;

    if (!gCefPumpHelper) {
        gCefPumpHelper = [[PuntaCefPumpHelper alloc] init];
    }

    cef_settings_t settings;
    memset(&settings, 0, sizeof(settings));
    settings.size = sizeof(cef_settings_t);
    settings.no_sandbox = 1;
    /* Run Chromium UI/X11/IPC message loop on its own native high-speed thread on Linux! */
    settings.multi_threaded_message_loop = 1;
    settings.external_message_pump = 0;
    settings.log_severity = LOGSEVERITY_WARNING;

    puntaCefStrFromNS(effectiveCache, &settings.root_cache_path);
    if (cefResDir && [cefResDir length] > 0) {
        puntaCefStrFromNS(cefResDir, &settings.resources_dir_path);
        puntaCefStrFromNS([cefResDir stringByAppendingPathComponent: @"locales"], &settings.locales_dir_path);
    }

    int ok = cef_initialize(&main_args, &settings, &gCefApp, NULL);
    cef_string_clear(&settings.root_cache_path);
    cef_string_clear(&settings.resources_dir_path);
    cef_string_clear(&settings.locales_dir_path);

    if (!ok) {
        NSLog(@"PuntaWeb: cef_initialize failed (resDir=%@)", cefResDir);
        return NO;
    }
    gCefInitialized = YES;
    __sync_lock_test_and_set(&gCefRunState, PUNTA_CEF_STATE_RUNNING);
    return YES;
}

void puntaCEFDoMessageLoopWork(void)
{
    /* No-op when multi_threaded_message_loop = 1 */
}

NSString *puntaCEFShutdownDiagnostic(void)
{
    return gCefShutdownDiag ? gCefShutdownDiag : @"ok";
}

BOOL puntaCEFShutdown(void)
{
    int st = __sync_fetch_and_add(&gCefRunState, 0);
    if (st == PUNTA_CEF_STATE_UNINIT || st == PUNTA_CEF_STATE_SHUTDOWN) return YES;

    BOOL enteredClosing = NO;
    /* Transition RUNNING -> CLOSING while holding gCefPopupsLock so pop_on_after_created /
     * ls_on_after_created cannot register a browser after snapshot begins (P45-06 / WEB-19). */
    pthread_mutex_lock(&gCefPopupsLock);
    if (__sync_bool_compare_and_swap(&gCefRunState, PUNTA_CEF_STATE_RUNNING, PUNTA_CEF_STATE_CLOSING)) {
        enteredClosing = YES;
    }
    pthread_mutex_unlock(&gCefPopupsLock);

    if (enteredClosing) {
        if (gCefIncognitoCtx) {
            gCefIncognitoCtx->base.base.release(&gCefIncognitoCtx->base.base);
            gCefIncognitoCtx = NULL;
        }
        puntaCEFCancelAllDownloads();
        puntaCefCloseAllPopups();
    } else {
        puntaCefCloseAllPopups();
    }

    /* Pump main runloop (never sleep-block) while waiting for all normal + popup browsers/clients to close */
    NSTimeInterval start = [NSDate timeIntervalSinceReferenceDate];
    NSTimeInterval deadline = start + 8.0;
    BOOL loggedSlow = NO;
    while ((__sync_fetch_and_add(&gCefLiveClients, 0) > 0 ||
            __sync_fetch_and_add(&gCefLiveBrowsers, 0) > 0) &&
           [NSDate timeIntervalSinceReferenceDate] < deadline) {
        if (!loggedSlow && ([NSDate timeIntervalSinceReferenceDate] - start) >= 3.0) {
            loggedSlow = YES;
            NSLog(@"PuntaWeb CEF: waiting for slow shutdown (clients=%d browsers=%d)",
                  __sync_fetch_and_add(&gCefLiveClients, 0),
                  __sync_fetch_and_add(&gCefLiveBrowsers, 0));
        }
        [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.025]];
    }

    int remClients = __sync_fetch_and_add(&gCefLiveClients, 0);
    int remBrowsers = __sync_fetch_and_add(&gCefLiveBrowsers, 0);
    if (remClients > 0 || remBrowsers > 0) {
        NSUInteger remPopups = 0, remTabs = 0;
        pthread_mutex_lock(&gCefPopupsLock);
        remPopups = gCefOpenPopups ? [gCefOpenPopups count] : 0;
        remTabs = gCefOpenBrowsers ? [gCefOpenBrowsers count] : 0;
        pthread_mutex_unlock(&gCefPopupsLock);
        int remRch = __sync_fetch_and_add(&gCefLiveReqCtxHandlers, 0);
        RELEASE(gCefShutdownDiag);
        gCefShutdownDiag = [[NSString stringWithFormat:
            @"incomplete shutdown: liveClients=%d liveBrowsers=%d trackedPopups=%lu trackedTabs=%lu liveReqCtxHandlers=%d",
            remClients, remBrowsers, (unsigned long)remPopups, (unsigned long)remTabs, remRch] retain];
        NSLog(@"PuntaWeb CEF: ERROR: %@", gCefShutdownDiag);
        fprintf(stderr, "PuntaWeb CEF: ERROR: %s\n", [gCefShutdownDiag UTF8String]);
        fflush(stderr);
        return NO;
    }

    if (__sync_bool_compare_and_swap(&gCefRunState, PUNTA_CEF_STATE_CLOSING, PUNTA_CEF_STATE_SHUTDOWN)) {
        gCefInitialized = NO;
        cef_shutdown();
    }
    return (__sync_fetch_and_add(&gCefRunState, 0) == PUNTA_CEF_STATE_SHUTDOWN);
}

void puntaCEFClearBrowsingData(void)
{
    if (!gCefInitialized) return;
    cef_cookie_manager_t *cm = cef_cookie_manager_get_global_manager(NULL);
    if (cm) {
        cm->delete_cookies(cm, NULL, NULL, NULL);
        cm->base.release(&cm->base);
    }
}

/* ============================================================================
 * Refcounted Per-Tab CEF Client & Handlers
 * ============================================================================ */
typedef struct PuntaCefClient {
    cef_client_t client;
    cef_life_span_handler_t life_span;
    cef_display_handler_t display;
    cef_load_handler_t load;
    cef_find_handler_t find;
    cef_download_handler_t download;
    volatile int refcount;
    volatile int cefAddsSeen;
    volatile int cefRelsSeen;
    pthread_mutex_t viewLock;
    PuntaWebView *view; /* non-owning; guarded by viewLock, cleared in shutdown/dealloc */
    unsigned long pendingDestroyContainer; /* destroyed on main thread AFTER on_before_close */
} PuntaCefClient;

static void puntaCefScheduleContainerDestroy(unsigned long cw)
{
    if (cw == 0 || !gCefPumpHelper) return;
    [gCefPumpHelper performSelectorOnMainThread: @selector(destroyContainerNum:)
                                     withObject: [NSNumber numberWithUnsignedLong: cw]
                                  waitUntilDone: NO];
}

static void pccDispatchToView(PuntaCefClient *pc, SEL sel, id arg)
{
    if (!pc) return;
    pthread_mutex_lock(&pc->viewLock);
    PuntaWebView *v = pc->view ? [pc->view retain] : nil;
    pthread_mutex_unlock(&pc->viewLock);
    if (v) {
        [v performSelectorOnMainThread: sel withObject: arg waitUntilDone: NO];
        [v release];
    }
}

static int puntaPccDestroyIfZero(PuntaCefClient *c)
{
    if (__sync_sub_and_fetch(&c->refcount, 1) == 0) {
        pthread_mutex_lock(&c->viewLock);
        unsigned long cw = c->pendingDestroyContainer;
        c->pendingDestroyContainer = 0;
        pthread_mutex_unlock(&c->viewLock);
        if (cw != 0) {
            puntaCefScheduleContainerDestroy(cw);
        }
        pthread_mutex_destroy(&c->viewLock);
        free(c);
        __sync_sub_and_fetch(&gCefLiveClients, 1);
        puntaCefOnCounterDecremented();
        return 1;
    }
    return 0;
}

static void puntaPccLocalAddRef(PuntaCefClient *c)
{
    if (c) __sync_add_and_fetch(&c->refcount, 1);
}

static int puntaPccLocalRelease(PuntaCefClient *c)
{
    return c ? puntaPccDestroyIfZero(c) : 0;
}

static void CEF_CALLBACK pcc_add_ref(cef_base_ref_counted_t *base)
{
    PuntaCefClient *c = (PuntaCefClient *)base;
    __sync_add_and_fetch(&c->cefAddsSeen, 1);
    __sync_add_and_fetch(&c->refcount, 1);
}
static int CEF_CALLBACK pcc_release(cef_base_ref_counted_t *base)
{
    PuntaCefClient *c = (PuntaCefClient *)base;
    __sync_add_and_fetch(&c->cefRelsSeen, 1);
    return puntaPccDestroyIfZero(c);
}
static int CEF_CALLBACK pcc_has_one_ref(cef_base_ref_counted_t *base)
{
    PuntaCefClient *c = (PuntaCefClient *)base;
    return (__sync_fetch_and_add(&c->refcount, 0) == 1) ? 1 : 0;
}
static int CEF_CALLBACK pcc_has_at_least_one_ref(cef_base_ref_counted_t *base)
{
    PuntaCefClient *c = (PuntaCefClient *)base;
    return (__sync_fetch_and_add(&c->refcount, 0) > 0) ? 1 : 0;
}

#define DEFINE_SUBHANDLER_REF(prefix, field) \
static PuntaCefClient *prefix##_parent(void *sub) { \
    return (PuntaCefClient *)((char *)sub - offsetof(PuntaCefClient, field)); \
} \
static void CEF_CALLBACK prefix##_add_ref(cef_base_ref_counted_t *b) { pcc_add_ref(&prefix##_parent(b)->client.base); } \
static int  CEF_CALLBACK prefix##_release(cef_base_ref_counted_t *b) { return pcc_release(&prefix##_parent(b)->client.base); } \
static int  CEF_CALLBACK prefix##_has_one(cef_base_ref_counted_t *b) { return pcc_has_one_ref(&prefix##_parent(b)->client.base); } \
static int  CEF_CALLBACK prefix##_has_any(cef_base_ref_counted_t *b) { return pcc_has_at_least_one_ref(&prefix##_parent(b)->client.base); }

DEFINE_SUBHANDLER_REF(ls, life_span)
DEFINE_SUBHANDLER_REF(dp, display)
DEFINE_SUBHANDLER_REF(ld, load)
DEFINE_SUBHANDLER_REF(fn, find)
DEFINE_SUBHANDLER_REF(dl, download)

/* Forward private Obj-C callbacks on PuntaWebView (all dispatched onto GNUstep main thread) */
@interface PuntaWebView (CEFCallbacks)
- (void) _cefAfterCreatedDict: (NSDictionary *)info;
- (void) _cefBeforeCloseClientVal: (NSValue *)clientVal;
- (void) _cefOpenPopupURL: (NSString *)url;
- (void) _cefAddressChanged: (NSString *)url;
- (void) _cefTitleChanged: (NSString *)title;
- (void) _cefProgressChangedNum: (NSNumber *)num;
- (void) _cefLoadingStateDict: (NSDictionary *)info;
- (void) _cefFullscreenChangedNum: (NSNumber *)num;
- (void) _cefFindResultCountNum: (NSNumber *)num;
- (void) _cefConsoleMessage: (NSString *)msg;
- (void) _cefSourceReceivedDict: (NSDictionary *)info;
- (void) _cefDidStartDownloadFromBlankTab;
@end

/* --- Dedicated Lightweight Client for Native OAuth / window.opener Popups --- */
typedef struct PuntaPopupCefClient {
    cef_client_t client;
    cef_life_span_handler_t life_span;
    cef_display_handler_t display;
    volatile int refcount;
} PuntaPopupCefClient;

static void CEF_CALLBACK pop_add_ref(cef_base_ref_counted_t *base)
{
    __sync_add_and_fetch(&((PuntaPopupCefClient *)base)->refcount, 1);
}
static int CEF_CALLBACK pop_release(cef_base_ref_counted_t *base)
{
    PuntaPopupCefClient *c = (PuntaPopupCefClient *)base;
    if (__sync_sub_and_fetch(&c->refcount, 1) == 0) {
        free(c);
        __sync_sub_and_fetch(&gCefLiveClients, 1);
        puntaCefOnCounterDecremented();
        return 1;
    }
    return 0;
}
static int CEF_CALLBACK pop_has_one(cef_base_ref_counted_t *base)
{
    return (__sync_fetch_and_add(&((PuntaPopupCefClient *)base)->refcount, 0) == 1) ? 1 : 0;
}
static int CEF_CALLBACK pop_has_any(cef_base_ref_counted_t *base)
{
    return (__sync_fetch_and_add(&((PuntaPopupCefClient *)base)->refcount, 0) > 0) ? 1 : 0;
}

static PuntaPopupCefClient *pop_ls_parent(void *sub)
{
    return (PuntaPopupCefClient *)((char *)sub - offsetof(PuntaPopupCefClient, life_span));
}
static void CEF_CALLBACK pop_ls_add_ref(cef_base_ref_counted_t *b) { pop_add_ref(&pop_ls_parent(b)->client.base); }
static int  CEF_CALLBACK pop_ls_release(cef_base_ref_counted_t *b) { return pop_release(&pop_ls_parent(b)->client.base); }
static int  CEF_CALLBACK pop_ls_has_one(cef_base_ref_counted_t *b) { return pop_has_one(&pop_ls_parent(b)->client.base); }
static int  CEF_CALLBACK pop_ls_has_any(cef_base_ref_counted_t *b) { return pop_has_any(&pop_ls_parent(b)->client.base); }

static PuntaPopupCefClient *pop_dp_parent(void *sub)
{
    return (PuntaPopupCefClient *)((char *)sub - offsetof(PuntaPopupCefClient, display));
}
static void CEF_CALLBACK pop_dp_add_ref(cef_base_ref_counted_t *b) { pop_add_ref(&pop_dp_parent(b)->client.base); }
static int  CEF_CALLBACK pop_dp_release(cef_base_ref_counted_t *b) { return pop_release(&pop_dp_parent(b)->client.base); }
static int  CEF_CALLBACK pop_dp_has_one(cef_base_ref_counted_t *b) { return pop_has_one(&pop_dp_parent(b)->client.base); }
static int  CEF_CALLBACK pop_dp_has_any(cef_base_ref_counted_t *b) { return pop_has_any(&pop_dp_parent(b)->client.base); }

static PuntaPopupCefClient *puntaCreatePopupCefClient(void);

static int CEF_CALLBACK pop_on_before_popup(
    cef_life_span_handler_t *self,
    cef_browser_t *browser,
    cef_frame_t *frame,
    int popup_id,
    const cef_string_t *target_url,
    const cef_string_t *target_frame_name,
    cef_window_open_disposition_t target_disposition,
    int user_gesture,
    const cef_popup_features_t *popupFeatures,
    cef_window_info_t *windowInfo,
    cef_client_t **client,
    cef_browser_settings_t *settings,
    cef_dictionary_value_t **extra_info,
    int *no_javascript_access)
{
    (void)self; (void)browser; (void)frame; (void)popup_id; (void)target_url;
    (void)target_frame_name; (void)target_disposition; (void)user_gesture;
    (void)settings; (void)extra_info; (void)no_javascript_access;
    if (__sync_fetch_and_add(&gCefRunState, 0) != PUNTA_CEF_STATE_RUNNING) {
        return 1; /* Block new popups while closing/shutting down */
    }
    if (windowInfo) {
        windowInfo->parent_window = 0;
        windowInfo->runtime_style = CEF_RUNTIME_STYLE_ALLOY;
        windowInfo->bounds.width  = (popupFeatures && popupFeatures->widthSet  && popupFeatures->width  >= 240) ? popupFeatures->width  : 560;
        windowInfo->bounds.height = (popupFeatures && popupFeatures->heightSet && popupFeatures->height >= 240) ? popupFeatures->height : 680;
    }
    if (client) {
        PuntaPopupCefClient *pc = puntaCreatePopupCefClient();
        if (!pc) return 1;
        *client = &pc->client;
    }
    return 0;
}

static void CEF_CALLBACK pop_on_after_created(cef_life_span_handler_t *self, cef_browser_t *browser)
{
    (void)self;
    if (!browser) return;
    __sync_add_and_fetch(&gCefLiveBrowsers, 1);
    /* Re-check gCefRunState UNDER gCefPopupsLock so shutdown snapshot cannot miss a racing popup (P45-06 / WEB-19) */
    pthread_mutex_lock(&gCefPopupsLock);
    BOOL runningNow = (__sync_fetch_and_add(&gCefRunState, 0) == PUNTA_CEF_STATE_RUNNING);
    if (runningNow) {
        browser->base.add_ref(&browser->base);
        if (!gCefOpenPopups) gCefOpenPopups = [[NSMutableArray alloc] init];
        [gCefOpenPopups addObject: [NSValue valueWithPointer: browser]];
    }
    pthread_mutex_unlock(&gCefPopupsLock);

    if (!runningNow) {
        /* CEF calls MUST stay outside gCefPopupsLock */
        cef_browser_host_t *host = browser->get_host(browser);
        if (host) {
            host->close_browser(host, 1);
            host->base.release(&host->base);
        }
    }
}

static void CEF_CALLBACK pop_on_before_close(cef_life_span_handler_t *self, cef_browser_t *browser)
{
    (void)self;
    cef_browser_t *removed = NULL;
    int closeId = browser ? browser->get_identifier(browser) : -1;
    pthread_mutex_lock(&gCefPopupsLock);
    if (gCefOpenPopups) {
        NSUInteger i;
        for (i = 0; i < [gCefOpenPopups count]; i++) {
            cef_browser_t *cur = (cef_browser_t *)[[gCefOpenPopups objectAtIndex: i] pointerValue];
            if (cur == browser || (cur && closeId >= 0 && cur->get_identifier(cur) == closeId)) {
                removed = cur;
                [gCefOpenPopups removeObjectAtIndex: i];
                break;
            }
        }
    }
    pthread_mutex_unlock(&gCefPopupsLock);
    if (removed) {
        removed->base.release(&removed->base);
    }
    __sync_sub_and_fetch(&gCefLiveBrowsers, 1);
    puntaCefOnCounterDecremented();
}

static void CEF_CALLBACK pop_on_title_change(cef_display_handler_t *self, cef_browser_t *browser,
                                             const cef_string_t *title)
{
    (void)self;
    if (!browser || !title || !gCefPumpHelper) return;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    cef_browser_host_t *host = browser->get_host(browser);
    if (host) {
        unsigned long xw = (unsigned long)host->get_window_handle(host);
        host->base.release(&host->base);
        NSString *t = puntaNSFromCefStr(title);
        if (xw != 0 && [t length] > 0) {
            NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
                [NSNumber numberWithUnsignedLong: xw], @"xwin",
                t, @"title",
                nil];
            [gCefPumpHelper performSelectorOnMainThread: @selector(setPopupTitleDict:)
                                             withObject: info
                                          waitUntilDone: NO];
        }
    }
    [pool release];
}

static cef_life_span_handler_t *CEF_CALLBACK pop_get_life_span(cef_client_t *s)
{
    PuntaPopupCefClient *c = (PuntaPopupCefClient *)s;
    pop_add_ref(&c->client.base);
    return &c->life_span;
}
static cef_display_handler_t *CEF_CALLBACK pop_get_display(cef_client_t *s)
{
    PuntaPopupCefClient *c = (PuntaPopupCefClient *)s;
    pop_add_ref(&c->client.base);
    return &c->display;
}

static PuntaPopupCefClient *puntaCreatePopupCefClient(void)
{
    PuntaPopupCefClient *c = (PuntaPopupCefClient *)calloc(1, sizeof(PuntaPopupCefClient));
    if (!c) return NULL;
    c->refcount = 1;
    __sync_add_and_fetch(&gCefLiveClients, 1);
    c->client.base.size = sizeof(cef_client_t);
    c->client.base.add_ref = pop_add_ref;
    c->client.base.release = pop_release;
    c->client.base.has_one_ref = pop_has_one;
    c->client.base.has_at_least_one_ref = pop_has_any;
    c->client.get_life_span_handler = pop_get_life_span;
    c->client.get_display_handler   = pop_get_display;

    c->life_span.base.size = sizeof(cef_life_span_handler_t);
    c->life_span.base.add_ref = pop_ls_add_ref;
    c->life_span.base.release = pop_ls_release;
    c->life_span.base.has_one_ref = pop_ls_has_one;
    c->life_span.base.has_at_least_one_ref = pop_ls_has_any;
    c->life_span.on_before_popup = pop_on_before_popup;
    c->life_span.on_after_created = pop_on_after_created;
    c->life_span.on_before_close = pop_on_before_close;

    c->display.base.size = sizeof(cef_display_handler_t);
    c->display.base.add_ref = pop_dp_add_ref;
    c->display.base.release = pop_dp_release;
    c->display.base.has_one_ref = pop_dp_has_one;
    c->display.base.has_at_least_one_ref = pop_dp_has_any;
    c->display.on_title_change = pop_on_title_change;
    return c;
}

static BOOL puntaCefURLNeedsOpenerPopup(NSString *u)
{
    if (!u || [u length] == 0) return NO;
    NSString *lo = [u lowercaseString];
    if ([lo rangeOfString: @"accounts.google."].location != NSNotFound ||
        [lo rangeOfString: @"oauth"].location != NSNotFound ||
        [lo rangeOfString: @"openid"].location != NSNotFound ||
        [lo rangeOfString: @"login.microsoftonline."].location != NSNotFound ||
        [lo rangeOfString: @"login.live."].location != NSNotFound ||
        [lo rangeOfString: @"appleid.apple."].location != NSNotFound ||
        [lo rangeOfString: @"github.com/login"].location != NSNotFound ||
        [lo rangeOfString: @"auth0.com"].location != NSNotFound ||
        [lo rangeOfString: @"okta.com"].location != NSNotFound ||
        [lo rangeOfString: @"facebook.com/v"].location != NSNotFound ||
        [lo rangeOfString: @"facebook.com/dialog/"].location != NSNotFound ||
        [lo rangeOfString: @"__/auth/handler"].location != NSNotFound) {
        return YES;
    }
    return NO;
}

/* --- LifeSpan Handler --- */
static int CEF_CALLBACK ls_on_before_popup(
    cef_life_span_handler_t *self,
    cef_browser_t *browser,
    cef_frame_t *frame,
    int popup_id,
    const cef_string_t *target_url,
    const cef_string_t *target_frame_name,
    cef_window_open_disposition_t target_disposition,
    int user_gesture,
    const cef_popup_features_t *popupFeatures,
    cef_window_info_t *windowInfo,
    cef_client_t **client,
    cef_browser_settings_t *settings,
    cef_dictionary_value_t **extra_info,
    int *no_javascript_access)
{
    (void)browser; (void)frame; (void)popup_id; (void)target_frame_name;
    (void)user_gesture; (void)settings; (void)extra_info;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = ls_parent(self);
    NSString *u = (target_url && target_url->length > 0) ? puntaNSFromCefStr(target_url) : @"";
    BOOL jsAccessAllowed = (!no_javascript_access || *no_javascript_access == 0);
    BOOL wantNativePopup = (target_disposition == CEF_WOD_NEW_POPUP) ||
                           (popupFeatures && popupFeatures->isPopup != 0) ||
                           (jsAccessAllowed && puntaCefURLNeedsOpenerPopup(u));
    if (__sync_fetch_and_add(&gCefRunState, 0) != PUNTA_CEF_STATE_RUNNING) {
        [pool release];
        return 1; /* Block popups/tabs during closing/shutdown */
    }
    if (wantNativePopup) {
        /* Preserve window.opener, postMessage(), cookies & window.close() for OAuth / Sign-In popups */
        if (windowInfo) {
            windowInfo->parent_window = 0;
            windowInfo->runtime_style = CEF_RUNTIME_STYLE_ALLOY;
            int pw = (popupFeatures && popupFeatures->widthSet  && popupFeatures->width  >= 240) ? popupFeatures->width  : 560;
            int ph = (popupFeatures && popupFeatures->heightSet && popupFeatures->height >= 240) ? popupFeatures->height : 680;
            windowInfo->bounds.width = pw;
            windowInfo->bounds.height = ph;
            cef_string_clear(&windowInfo->window_name);
            puntaCefStrFromC("Sign In — Web", &windowInfo->window_name);
        }
        if (client) {
            PuntaPopupCefClient *pop = puntaCreatePopupCefClient();
            if (!pop) {
                [pool release];
                return 1;
            }
            *client = &pop->client;
        }
        [pool release];
        return 0; /* Allow genuine CEF popup with intact window.opener */
    }
    if ([u length] > 0) {
        pccDispatchToView(pc, @selector(_cefOpenPopupURL:), [[u copy] autorelease]);
    }
    [pool release];
    return 1; /* Normal target=_blank link: open in PuntaWeb tab */
}

static void CEF_CALLBACK ls_on_after_created(cef_life_span_handler_t *self, cef_browser_t *browser)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = ls_parent(self);
    if (pc && browser) {
        __sync_add_and_fetch(&gCefLiveBrowsers, 1);
        pthread_mutex_lock(&gCefPopupsLock);
        BOOL runningNow = (__sync_fetch_and_add(&gCefRunState, 0) == PUNTA_CEF_STATE_RUNNING);
        if (runningNow) {
            browser->base.add_ref(&browser->base);
            if (!gCefOpenBrowsers) gCefOpenBrowsers = [[NSMutableArray alloc] init];
            [gCefOpenBrowsers addObject: [NSValue valueWithPointer: browser]];
        }
        pthread_mutex_unlock(&gCefPopupsLock);

        pthread_mutex_lock(&pc->viewLock);
        PuntaWebView *v = pc->view ? [pc->view retain] : nil;
        pthread_mutex_unlock(&pc->viewLock);
        if (v && runningNow) {
            browser->base.add_ref(&browser->base);
            NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
                [NSValue valueWithPointer: browser], @"browser",
                [NSValue valueWithPointer: pc], @"client",
                nil];
            [v performSelectorOnMainThread: @selector(_cefAfterCreatedDict:)
                                withObject: info
                             waitUntilDone: NO];
            [v release];
        } else {
            if (v) [v release];
            /* View already shut down or app closing: close immediately on CEF UI thread */
            cef_browser_host_t *host = browser->get_host(browser);
            if (host) {
                host->close_browser(host, 1);
                host->base.release(&host->base);
            }
        }
    }
    [pool release];
}

static void CEF_CALLBACK ls_on_before_close(cef_life_span_handler_t *self, cef_browser_t *browser)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    cef_browser_t *removed = NULL;
    int closeId = browser ? browser->get_identifier(browser) : -1;
    pthread_mutex_lock(&gCefPopupsLock);
    if (gCefOpenBrowsers) {
        NSUInteger i;
        for (i = 0; i < [gCefOpenBrowsers count]; i++) {
            cef_browser_t *cur = (cef_browser_t *)[[gCefOpenBrowsers objectAtIndex: i] pointerValue];
            if (cur == browser || (cur && closeId >= 0 && cur->get_identifier(cur) == closeId)) {
                removed = cur;
                [gCefOpenBrowsers removeObjectAtIndex: i];
                break;
            }
        }
    }
    pthread_mutex_unlock(&gCefPopupsLock);
    if (removed) {
        removed->base.release(&removed->base);
    }

    PuntaCefClient *pc = ls_parent(self);
    if (pc) {
        pthread_mutex_lock(&pc->viewLock);
        unsigned long cw = pc->pendingDestroyContainer;
        pc->pendingDestroyContainer = 0;
        pthread_mutex_unlock(&pc->viewLock);
        if (cw != 0) {
            puntaCefScheduleContainerDestroy(cw);
        }
        pccDispatchToView(pc, @selector(_cefBeforeCloseClientVal:), [NSValue valueWithPointer: pc]);
    }
    __sync_sub_and_fetch(&gCefLiveBrowsers, 1);
    puntaCefOnCounterDecremented();
    [pool release];
}

/* --- Display Handler --- */
static void CEF_CALLBACK dp_on_address_change(cef_display_handler_t *self, cef_browser_t *browser,
                                              cef_frame_t *frame, const cef_string_t *url)
{
    (void)browser;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = dp_parent(self);
    if (frame && frame->is_main(frame)) {
        pccDispatchToView(pc, @selector(_cefAddressChanged:), [[puntaNSFromCefStr(url) copy] autorelease]);
    }
    [pool release];
}

static void CEF_CALLBACK dp_on_title_change(cef_display_handler_t *self, cef_browser_t *browser,
                                            const cef_string_t *title)
{
    (void)browser;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = dp_parent(self);
    pccDispatchToView(pc, @selector(_cefTitleChanged:), [[puntaNSFromCefStr(title) copy] autorelease]);
    [pool release];
}

static void CEF_CALLBACK dp_on_fullscreen_change(cef_display_handler_t *self, cef_browser_t *browser, int fullscreen)
{
    (void)browser;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = dp_parent(self);
    pccDispatchToView(pc, @selector(_cefFullscreenChangedNum:), [NSNumber numberWithBool: (fullscreen != 0)]);
    [pool release];
}

static void CEF_CALLBACK dp_on_progress_change(cef_display_handler_t *self, cef_browser_t *browser, double progress)
{
    (void)browser;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = dp_parent(self);
    pccDispatchToView(pc, @selector(_cefProgressChangedNum:), [NSNumber numberWithDouble: progress]);
    [pool release];
}

static int CEF_CALLBACK dp_on_console_msg(cef_display_handler_t *self, cef_browser_t *browser,
                                          cef_log_severity_t level, const cef_string_t *message,
                                          const cef_string_t *source, int line)
{
    (void)browser; (void)level;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = dp_parent(self);
    if (message) {
        NSString *m = [NSString stringWithFormat: @"%@ (%@:%d)",
                       puntaNSFromCefStr(message), puntaNSFromCefStr(source), line];
        pccDispatchToView(pc, @selector(_cefConsoleMessage:), m);
    }
    [pool release];
    return 0;
}

/* --- Load Handler --- */
static void CEF_CALLBACK ld_on_loading_state_change(cef_load_handler_t *self, cef_browser_t *browser,
                                                    int isLoading, int canGoBack, int canGoForward)
{
    (void)browser;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = ld_parent(self);
    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithBool: (isLoading != 0)], @"loading",
        [NSNumber numberWithBool: (canGoBack != 0)], @"back",
        [NSNumber numberWithBool: (canGoForward != 0)], @"fwd",
        nil];
    pccDispatchToView(pc, @selector(_cefLoadingStateDict:), info);
    [pool release];
}

/* --- Find Handler --- */
static void CEF_CALLBACK fn_on_find_result(cef_find_handler_t *self, cef_browser_t *browser,
                                           int identifier, int count, const cef_rect_t *selectionRect,
                                           int activeMatchOrdinal, int finalUpdate)
{
    (void)browser; (void)identifier; (void)selectionRect; (void)activeMatchOrdinal; (void)finalUpdate;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = fn_parent(self);
    pccDispatchToView(pc, @selector(_cefFindResultCountNum:), [NSNumber numberWithInt: count]);
    [pool release];
}

/* --- Download Handler --- */
static int CEF_CALLBACK dl_can_download(cef_download_handler_t *self, cef_browser_t *browser,
                                        const cef_string_t *url, const cef_string_t *request_method)
{
    (void)self; (void)browser; (void)url; (void)request_method;
    return 1;
}

static int CEF_CALLBACK dl_on_before_download(cef_download_handler_t *self, cef_browser_t *browser,
                                              cef_download_item_t *item, const cef_string_t *suggested_name,
                                              cef_before_download_callback_t *callback)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaCefClient *pc = dl_parent(self);
    int brId = browser ? browser->get_identifier(browser) : 0;
    NSString *fname = puntaNSFromCefStr(suggested_name);
    if ([fname length] == 0) fname = @"download";
    NSString *dir = gCefDownloadDir ? gCefDownloadDir : [NSHomeDirectory() stringByAppendingPathComponent: @"Downloads"];
    [[NSFileManager defaultManager] createDirectoryAtPath: dir withIntermediateDirectories: YES attributes: nil error: NULL];
    NSString *dest = [dir stringByAppendingPathComponent: fname];
    int n = 1;
    while ([[NSFileManager defaultManager] fileExistsAtPath: dest]) {
        NSString *ext = [fname pathExtension];
        NSString *base = [fname stringByDeletingPathExtension];
        NSString *alt = ([ext length] > 0)
            ? [NSString stringWithFormat: @"%@ (%d).%@", base, n++, ext]
            : [NSString stringWithFormat: @"%@ (%d)", fname, n++];
        dest = [dir stringByAppendingPathComponent: alt];
    }
    uint32_t dlId = item ? item->get_id(item) : 0;
    NSString *dlURL = @"";
    if (item && item->get_url) {
        cef_string_userfree_t u = item->get_url(item);
        if (u) {
            dlURL = puntaNSFromCefStr(u);
            cef_string_userfree_free(u);
        }
    }
    NSDictionary *entry = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithUnsignedInt: dlId], @"cefId",
        [NSNumber numberWithInt: brId], @"ownerBrowserId",
        [dest lastPathComponent], @"filename",
        dest, @"path",
        dlURL, @"url",
        @"Downloading", @"status",
        [NSNumber numberWithDouble: 0.0], @"progress",
        [NSNumber numberWithLongLong: 0], @"receivedBytes",
        [NSNumber numberWithLongLong: 0], @"totalBytes",
        [NSNumber numberWithLongLong: 0], @"speed",
        nil];
    if (gCefPumpHelper) {
        [gCefPumpHelper performSelectorOnMainThread: @selector(addDownloadEntryDict:)
                                         withObject: entry
                                      waitUntilDone: NO];
    }

    /* If this download was triggered inside a newly-opened blank popup tab, hide/detach
     * the blank tab from the tab bar while keeping its browser alive in the background. */
    pccDispatchToView(pc, @selector(_cefDidStartDownloadFromBlankTab), nil);

    cef_string_t cdest;
    puntaCefStrFromNS(dest, &cdest);
    callback->cont(callback, &cdest, 0);
    cef_string_clear(&cdest);
    [pool release];
    return 1;
}

static void CEF_CALLBACK dl_on_download_updated(cef_download_handler_t *self, cef_browser_t *browser,
                                                cef_download_item_t *item, cef_download_item_callback_t *callback)
{
    (void)self; (void)browser;
    if (!item || !gCefPumpHelper) return;
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    uint32_t dlId = item->get_id(item);

    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    [info setObject: [NSNumber numberWithUnsignedInt: dlId] forKey: @"cefId"];

    if (item->get_full_path) {
        cef_string_userfree_t fp = item->get_full_path(item);
        if (fp) {
            NSString *fullPath = puntaNSFromCefStr(fp);
            cef_string_userfree_free(fp);
            if ([fullPath length] > 0) {
                [info setObject: fullPath forKey: @"path"];
            }
        }
    }
    int64_t rec = item->get_received_bytes ? item->get_received_bytes(item) : 0;
    int64_t tot = item->get_total_bytes ? item->get_total_bytes(item) : 0;
    int64_t spd = item->get_current_speed ? item->get_current_speed(item) : 0;
    [info setObject: [NSNumber numberWithLongLong: rec] forKey: @"receivedBytes"];
    [info setObject: [NSNumber numberWithLongLong: tot] forKey: @"totalBytes"];
    [info setObject: [NSNumber numberWithLongLong: spd] forKey: @"speed"];

    int pct = item->get_percent_complete(item);
    if (pct >= 0) {
        [info setObject: [NSNumber numberWithDouble: (double)pct / 100.0] forKey: @"progress"];
    } else if (tot > 0 && rec >= 0) {
        [info setObject: [NSNumber numberWithDouble: (double)rec / (double)tot] forKey: @"progress"];
    }

    if (item->is_complete(item)) {
        [info setObject: @"Completed" forKey: @"status"];
        [info setObject: [NSNumber numberWithDouble: 1.0] forKey: @"progress"];
        [info setObject: [NSNumber numberWithLongLong: 0] forKey: @"speed"];
    } else if (item->is_canceled(item)) {
        [info setObject: @"Cancelled" forKey: @"status"];
        [info setObject: [NSNumber numberWithLongLong: 0] forKey: @"speed"];
    } else if (item->is_interrupted && item->is_interrupted(item)) {
        [info setObject: @"Interrupted" forKey: @"status"];
        [info setObject: [NSNumber numberWithLongLong: 0] forKey: @"speed"];
        if (callback) {
            callback->base.add_ref(&callback->base);
            [info setObject: [NSValue valueWithPointer: callback] forKey: @"cefCancelPtr"];
        }
    } else if (callback) {
        callback->base.add_ref(&callback->base);
        [info setObject: [NSValue valueWithPointer: callback] forKey: @"cefCancelPtr"];
    }

    [gCefPumpHelper performSelectorOnMainThread: @selector(updateDownloadEntryDict:)
                                     withObject: [[info copy] autorelease]
                                  waitUntilDone: NO];
    [pool release];
}

/* --- Client Getters --- */
static cef_life_span_handler_t * CEF_CALLBACK cl_get_life_span(cef_client_t *s)
{
    PuntaCefClient *c = (PuntaCefClient *)s;
    pcc_add_ref(&c->client.base);
    return &c->life_span;
}
static cef_display_handler_t * CEF_CALLBACK cl_get_display(cef_client_t *s)
{
    PuntaCefClient *c = (PuntaCefClient *)s;
    pcc_add_ref(&c->client.base);
    return &c->display;
}
static cef_load_handler_t * CEF_CALLBACK cl_get_load(cef_client_t *s)
{
    PuntaCefClient *c = (PuntaCefClient *)s;
    pcc_add_ref(&c->client.base);
    return &c->load;
}
static cef_find_handler_t * CEF_CALLBACK cl_get_find(cef_client_t *s)
{
    PuntaCefClient *c = (PuntaCefClient *)s;
    pcc_add_ref(&c->client.base);
    return &c->find;
}
static cef_download_handler_t * CEF_CALLBACK cl_get_download(cef_client_t *s)
{
    PuntaCefClient *c = (PuntaCefClient *)s;
    pcc_add_ref(&c->client.base);
    return &c->download;
}

static PuntaCefClient *puntaCreateCefClient(PuntaWebView *view)
{
    PuntaCefClient *c = (PuntaCefClient *)calloc(1, sizeof(PuntaCefClient));
    if (!c) return NULL;
    c->refcount = 1;
    __sync_add_and_fetch(&gCefLiveClients, 1);
    pthread_mutex_init(&c->viewLock, NULL);
    c->view = view;

    c->client.base.size = sizeof(cef_client_t);
    c->client.base.add_ref = pcc_add_ref;
    c->client.base.release = pcc_release;
    c->client.base.has_one_ref = pcc_has_one_ref;
    c->client.base.has_at_least_one_ref = pcc_has_at_least_one_ref;
    c->client.get_life_span_handler = cl_get_life_span;
    c->client.get_display_handler   = cl_get_display;
    c->client.get_load_handler      = cl_get_load;
    c->client.get_find_handler      = cl_get_find;
    c->client.get_download_handler  = cl_get_download;

    c->life_span.base.size = sizeof(cef_life_span_handler_t);
    c->life_span.base.add_ref = ls_add_ref;
    c->life_span.base.release = ls_release;
    c->life_span.base.has_one_ref = ls_has_one;
    c->life_span.base.has_at_least_one_ref = ls_has_any;
    c->life_span.on_before_popup  = ls_on_before_popup;
    c->life_span.on_after_created = ls_on_after_created;
    c->life_span.on_before_close  = ls_on_before_close;

    c->display.base.size = sizeof(cef_display_handler_t);
    c->display.base.add_ref = dp_add_ref;
    c->display.base.release = dp_release;
    c->display.base.has_one_ref = dp_has_one;
    c->display.base.has_at_least_one_ref = dp_has_any;
    c->display.on_address_change          = dp_on_address_change;
    c->display.on_title_change            = dp_on_title_change;
    c->display.on_fullscreen_mode_change  = dp_on_fullscreen_change;
    c->display.on_loading_progress_change = dp_on_progress_change;
    c->display.on_console_message         = dp_on_console_msg;

    c->load.base.size = sizeof(cef_load_handler_t);
    c->load.base.add_ref = ld_add_ref;
    c->load.base.release = ld_release;
    c->load.base.has_one_ref = ld_has_one;
    c->load.base.has_at_least_one_ref = ld_has_any;
    c->load.on_loading_state_change = ld_on_loading_state_change;

    c->find.base.size = sizeof(cef_find_handler_t);
    c->find.base.add_ref = fn_add_ref;
    c->find.base.release = fn_release;
    c->find.base.has_one_ref = fn_has_one;
    c->find.base.has_at_least_one_ref = fn_has_any;
    c->find.on_find_result = fn_on_find_result;

    c->download.base.size = sizeof(cef_download_handler_t);
    c->download.base.add_ref = dl_add_ref;
    c->download.base.release = dl_release;
    c->download.base.has_one_ref = dl_has_one;
    c->download.base.has_at_least_one_ref = dl_has_any;
    c->download.can_download        = dl_can_download;
    c->download.on_before_download  = dl_on_before_download;
    c->download.on_download_updated = dl_on_download_updated;

    return c;
}

/* --- Source String Visitor --- */
typedef struct PuntaSourceVisitor {
    cef_string_visitor_t visitor;
    volatile int refcount;
    PuntaWebView *view;
    NSString *action;
} PuntaSourceVisitor;

static void CEF_CALLBACK sv_add_ref(cef_base_ref_counted_t *b)
{
    __sync_add_and_fetch(&((PuntaSourceVisitor *)b)->refcount, 1);
}
static int CEF_CALLBACK sv_release(cef_base_ref_counted_t *b)
{
    PuntaSourceVisitor *sv = (PuntaSourceVisitor *)b;
    if (__sync_sub_and_fetch(&sv->refcount, 1) == 0) {
        if (sv->view) {
            if (gCefPumpHelper) {
                [gCefPumpHelper performSelectorOnMainThread: @selector(releaseObjOnMain:)
                                                 withObject: sv->view
                                              waitUntilDone: NO];
            } else {
                [sv->view release];
            }
            sv->view = nil;
        }
        [sv->action release];
        free(sv);
        return 1;
    }
    return 0;
}
static int CEF_CALLBACK sv_has_one(cef_base_ref_counted_t *b) { return (__sync_fetch_and_add(&((PuntaSourceVisitor *)b)->refcount, 0) == 1); }
static int CEF_CALLBACK sv_has_any(cef_base_ref_counted_t *b) { return (__sync_fetch_and_add(&((PuntaSourceVisitor *)b)->refcount, 0) > 0); }

static void CEF_CALLBACK sv_visit(cef_string_visitor_t *self, const cef_string_t *str)
{
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    PuntaSourceVisitor *sv = (PuntaSourceVisitor *)self;
    if (sv->view) {
        NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
            puntaNSFromCefStr(str), @"html",
            (sv->action ? sv->action : @""), @"action",
            nil];
        [sv->view performSelectorOnMainThread: @selector(_cefSourceReceivedDict:)
                                   withObject: info
                                waitUntilDone: NO];
    }
    [pool release];
}

/* ============================================================================
 * PuntaWebView Implementation (Pure X11 Child Browser Window)
 * ============================================================================ */
@implementation PuntaWebView

- (id) initWithFrame: (NSRect)frame ephemeral: (BOOL)priv
{
    self = [super initWithFrame: frame];
    if (self) {
        isPrivate = priv;
        tabActive = YES;
        ASSIGN(currentTitle, (priv ? PUNTAL(@"Private Tab", @"Private Tab") : PUNTAL(@"New Tab", @"New Tab")));
        ASSIGN(currentURI, @"");
        lastActiveTime = [NSDate timeIntervalSinceReferenceDate];
    }
    return self;
}

- (void) dealloc
{
    [self shutdown];
    RELEASE(pendingURL);
    RELEASE(sleepingURI);
    RELEASE(currentTitle);
    RELEASE(currentURI);
    RELEASE(lastFindQuery);
    [super dealloc];
}

- (void) _createCEFBrowserIfNeeded
{
    if (__sync_fetch_and_add(&gCefRunState, 0) != PUNTA_CEF_STATE_RUNNING ||
        isShutDown || hasContextError || cefBrowser || cefClient || hostXWin == 0) return;
    unsigned long attemptId = __sync_add_and_fetch(&gCefCreateAttemptSeq, 1);
    int w = (lastW > 32) ? lastW : 820;
    int h = (lastH > 32) ? lastH : 500;

    Display *dpy = puntaCefXDisplay();
    if (!dpy) return;
    if (containerXWin == 0) {
        int errBefore = __sync_fetch_and_add(&gCefXErrSeq, 0);
        Window cw = XCreateSimpleWindow(dpy, (Window)hostXWin, lastX, lastY,
                                        (unsigned int)w, (unsigned int)h, 0, 0, 0xFFFFFF);
        XSync(dpy, False);
        if (cw != None && __sync_fetch_and_add(&gCefXErrSeq, 0) == errBefore) {
            XSetWindowAttributes swa;
            swa.bit_gravity = NorthWestGravity;
            XChangeWindowAttributes(dpy, cw, CWBitGravity, &swa);
            XMapWindow(dpy, cw);
            if (tabActive) {
                XRaiseWindow(dpy, cw);
            } else {
                XLowerWindow(dpy, cw);
            }
            XSync(dpy, False);
            containerXWin = (unsigned long)cw;
        }
    }
    PuntaCefClient *pc = puntaCreateCefClient(self);
    if (!pc) return;
    cefClient = pc;

    cef_window_info_t wi;
    memset(&wi, 0, sizeof(wi));
    wi.size = sizeof(cef_window_info_t);
    /* Create as native X11 window on root with Chromium's own visual/depth/colormap
     * (avoids BadMatch when parent is 24-bit GNUstep window and Chromium picks 32-bit ARGB),
     * then immediately XReparentWindow into containerXWin in _cefAfterCreated:. */
    puntaCefStrFromC("PuntaCEFEmbed", &wi.window_name);
    wi.parent_window = 0;
    wi.bounds.x = 0;
    wi.bounds.y = 0;
    wi.bounds.width = w;
    wi.bounds.height = h;
    wi.runtime_style = CEF_RUNTIME_STYLE_ALLOY;

    cef_browser_settings_t bs;
    memset(&bs, 0, sizeof(bs));
    bs.size = sizeof(cef_browser_settings_t);
    bs.background_color = 0xFFFFFFFF;

    NSString *initURL = (pendingURL && [pendingURL length] > 0) ? [[pendingURL copy] autorelease] : @"about:blank";
    RELEASE(pendingURL); pendingURL = nil;
    cef_string_t curl;
    puntaCefStrFromNS(initURL, &curl);

    cef_request_context_t *reqCtx = NULL;
    const char *ctxFailStage = "private_shared_context";
    if (isPrivate) {
        if (!gCefIncognitoCtx) {
            ctxFailStage = "private_base_context";
            cef_request_context_settings_t rcs;
            memset(&rcs, 0, sizeof(rcs));
            rcs.size = sizeof(cef_request_context_settings_t);
            PuntaCefReqCtxHandler *baseRch = puntaCreateReqCtxHandler(1);
            gCefIncognitoCtx = cef_request_context_create_context(&rcs, baseRch ? &baseRch->handler : NULL);
            if (baseRch) puntaFinalizeReqCtxHandlerTransfer(baseRch);
        }
        if (gCefIncognitoCtx) {
            ctxFailStage = "private_shared_context";
            /* Create a per-tab shared context backed by the private incognito storage (P46-09 / WEB-23).
             * Each shared context starts with refcount==1 so its ref transfer into create_browser is
             * directly observable via has_one_ref (no size-based assumption). */
            PuntaCefReqCtxHandler *tabRch = puntaCreateReqCtxHandler(2);
            gCefIncognitoCtx->base.base.add_ref(&gCefIncognitoCtx->base.base);
            reqCtx = cef_request_context_cef_create_context_shared(gCefIncognitoCtx, tabRch ? &tabRch->handler : NULL);
            if (tabRch) puntaFinalizeReqCtxHandlerTransfer(tabRch);
        }
        /* P46-02 / WEB-21: NEVER pass NULL reqCtx for a private tab (CEF would silently use the global profile!). */
        if (!reqCtx) {
            cef_string_clear(&wi.window_name);
            cef_string_clear(&curl);
            if (initURL && [initURL length] > 0) {
                ASSIGN(pendingURL, initURL);
            }
            pthread_mutex_lock(&pc->viewLock);
            pc->view = nil;
            pthread_mutex_unlock(&pc->viewLock);
            puntaPccLocalRelease(pc);
            cefClient = NULL;
            if (containerXWin != 0) {
                Display *dpy = puntaCefXDisplay();
                if (dpy) {
                    XUnmapWindow(dpy, (Window)containerXWin);
                    XFlush(dpy);
                }
            }
            hasContextError = YES;
            isLoading = NO;
            loadProgress = 0.0;
            /* P47-03 / WEB-24: NEVER log URL or query string for private tabs */
            NSLog(@"PuntaWeb CEF: ERROR: stage=%s attemptId=%lu private=1 — refusing global profile fallback",
                  ctxFailStage, attemptId);
            [self setNeedsDisplay: YES];
            if (delegate) [delegate webViewDidUpdate: self];
            return;
        }
        /* Add 1 observer ref so create_browser consumes 1 transferred ref (2 -> 1 iff consumed). */
        reqCtx->base.base.add_ref(&reqCtx->base.base);
    }

    /* CEF 150 empirically verified contract (client & reqCtx measured independently):
     * - Local caller refs stay separated from CEF base.add_ref/release callbacks so cefRelsSeen
     *   strictly records CEF Wrap/Unwrap consumption (P47-08 / WEB-26..27). */
    puntaPccLocalAddRef(pc);
    __sync_lock_test_and_set(&pc->cefAddsSeen, 0);
    __sync_lock_test_and_set(&pc->cefRelsSeen, 0);
    int created = cef_browser_host_create_browser(&wi, &pc->client, &curl, &bs, NULL, reqCtx);
    cef_string_clear(&wi.window_name);
    cef_string_clear(&curl);
    if (created) {
        hasContextError = NO;
        if (reqCtx) {
            /* Drop our single observer ref; CEF owns the transferred ref. */
            reqCtx->base.base.release(&reqCtx->base.base);
        }
    } else {
        int cAdds = __sync_fetch_and_add(&pc->cefAddsSeen, 0);
        int cRels = __sync_fetch_and_add(&pc->cefRelsSeen, 0);
        BOOL clientConsumed = (cRels > 0);
        BOOL reqCtxConsumed = NO;
        if (reqCtx) {
            /* Direct observation on per-tab shared reqCtx (refcount was exactly 1 before observer add_ref). */
            reqCtxConsumed = (reqCtx->base.base.has_one_ref(&reqCtx->base.base) != 0);
            if (!reqCtxConsumed) {
                reqCtx->base.base.release(&reqCtx->base.base);
            }
            reqCtx->base.base.release(&reqCtx->base.base);
        }
        /* P47-03 / WEB-24: NEVER log URL or query string for private tabs */
        NSLog(@"PuntaWeb CEF: stage=create_browser attemptId=%lu private=%d failed (clientAdds=%d clientRels=%d clientConsumed=%d reqCtxConsumed=%d)",
              attemptId, (int)isPrivate, cAdds, cRels, (int)clientConsumed, (int)reqCtxConsumed);
        if (initURL && ![initURL isEqualToString: @"about:blank"]) {
            ASSIGN(pendingURL, initURL);
        }
        pthread_mutex_lock(&pc->viewLock);
        pc->view = nil;
        pthread_mutex_unlock(&pc->viewLock);
        if (!clientConsumed) {
            puntaPccLocalRelease(pc);
        }
        puntaPccLocalRelease(pc);
        cefClient = NULL;
        if (containerXWin != 0) {
            Display *dpy = puntaCefXDisplay();
            if (dpy) {
                XUnmapWindow(dpy, (Window)containerXWin);
                XFlush(dpy);
            }
        }
        hasContextError = YES;
        isLoading = NO;
        loadProgress = 0.0;
        [self setNeedsDisplay: YES];
        if (delegate) [delegate webViewDidUpdate: self];
    }
}

- (void) _applyX11Geometry
{
    if (lastW < 16 || lastH < 16) return;
    Display *dpy = puntaCefXDisplay();
    if (!dpy) return;
    if (hasContextError || (!cefBrowser && !cefClient)) {
        if (containerXWin != 0) {
            XUnmapWindow(dpy, (Window)containerXWin);
            XFlush(dpy);
        }
        return;
    }
    if (containerXWin != 0) {
        XMoveResizeWindow(dpy, (Window)containerXWin, lastX, lastY, (unsigned int)lastW, (unsigned int)lastH);
        XMapWindow(dpy, (Window)containerXWin);
        if (tabActive) {
            XRaiseWindow(dpy, (Window)containerXWin);
        } else {
            XLowerWindow(dpy, (Window)containerXWin);
        }
    }
    if (browserXWin != 0) {
        int bx = (containerXWin != 0) ? 0 : lastX;
        int by = (containerXWin != 0) ? 0 : lastY;
        XMoveResizeWindow(dpy, (Window)browserXWin, bx, by, (unsigned int)lastW, (unsigned int)lastH);

        /* Also resize direct X11 child windows of browserXWin (Chromium's Ozone X11Window)
         * and send ConfigureNotify so Chromium re-layouts the web viewport 1:1 on maximize/resize! */
        Window root = None, parent = None, *children = NULL;
        unsigned int nchild = 0;
        if (XQueryTree(dpy, (Window)browserXWin, &root, &parent, &children, &nchild) && children) {
            unsigned int ci;
            for (ci = 0; ci < nchild; ci++) {
                XMoveResizeWindow(dpy, children[ci], 0, 0, (unsigned int)lastW, (unsigned int)lastH);
                XConfigureEvent cev;
                memset(&cev, 0, sizeof(cev));
                cev.type = ConfigureNotify;
                cev.display = dpy;
                cev.event = children[ci];
                cev.window = children[ci];
                cev.x = 0;
                cev.y = 0;
                cev.width = lastW;
                cev.height = lastH;
                XSendEvent(dpy, children[ci], False, StructureNotifyMask, (XEvent *)&cev);
            }
            XFree(children);
        }
        {
            XConfigureEvent cev;
            memset(&cev, 0, sizeof(cev));
            cev.type = ConfigureNotify;
            cev.display = dpy;
            cev.event = (Window)browserXWin;
            cev.window = (Window)browserXWin;
            cev.x = bx;
            cev.y = by;
            cev.width = lastW;
            cev.height = lastH;
            XSendEvent(dpy, (Window)browserXWin, False, StructureNotifyMask, (XEvent *)&cev);
        }

        /* Keep browserXWin always mapped inside containerXWin (visibility is controlled by
         * raising/lowering containerXWin). Never XUnmapWindow(browserXWin), which causes Mesa
         * eglSwapBuffers parent-size errors, GPU process crashes, and YouTube A/V pause desync! */
        XMapWindow(dpy, (Window)browserXWin);
        if (tabActive) {
            XRaiseWindow(dpy, (Window)browserXWin);
        }
    }
    XFlush(dpy);
    if (cefBrowser && !isShutDown) {
        cef_browser_t *br = (cef_browser_t *)cefBrowser;
        cef_browser_host_t *host = br->get_host(br);
        if (host) {
            host->notify_move_or_resize_started(host);
            host->was_resized(host);
            host->base.release(&host->base);
        }
    }
}

- (void) syncHostWindow: (NSWindow *)nsWin x: (int)x y: (int)y w: (int)w h: (int)h
{
    if (isShutDown || !nsWin || w < 16 || h < 16) return;
    unsigned long xw = puntaWebResolveX11Window(nsWin);
    if (xw == 0) return;
    hostXWin = xw;
    lastX = x; lastY = y; lastW = w; lastH = h;
    if (!cefClient && !isSleeping && !hasContextError) {
        [self _createCEFBrowserIfNeeded];
    } else {
        [self _applyX11Geometry];
    }
}

- (void) setTabActive: (BOOL)active
{
    tabActive = active;
    if (active) {
        lastActiveTime = [NSDate timeIntervalSinceReferenceDate];
        if (isSleeping) {
            isSleeping = NO;
            if (sleepingURI && [sleepingURI length] > 0) {
                ASSIGN(pendingURL, sleepingURI);
            }
            if (!hasContextError) {
                [self _createCEFBrowserIfNeeded];
            }
        }
    }
    [self _applyX11Geometry];
    if (active) {
        [self focusBrowser];
    } else if (cefBrowser && !isShutDown) {
        cef_browser_t *br = (cef_browser_t *)cefBrowser;
        cef_browser_host_t *host = br->get_host(br);
        if (host) {
            host->set_focus(host, 0);
            host->base.release(&host->base);
        }
    }
}

- (void) focusBrowser
{
    if (!cefBrowser || isShutDown || !tabActive) return;
    if (browserXWin != 0) {
        Display *dpy = puntaCefXDisplay();
        if (dpy) {
            XSetInputFocus(dpy, (Window)browserXWin, RevertToParent, CurrentTime);
            XFlush(dpy);
        }
    }
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    if (host) {
        host->set_focus(host, 1);
        host->base.release(&host->base);
    }
}

- (void) suspendToSleep
{
    if (isSleeping || isShutDown || tabActive) return;
    ASSIGN(sleepingURI, ([currentURI length] > 0 ? currentURI : pendingURL));
    isSleeping = YES;
    [self shutdown];
    isShutDown = NO; /* Allowed to wake up */
}

- (BOOL) isSleeping { return isSleeping; }
- (NSTimeInterval) lastActiveTime { return lastActiveTime; }
- (BOOL) isShutDown { return isShutDown; }
- (BOOL) hasActiveDownload
{
    if (!cefBrowser || isShutDown) return NO;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    int myId = br->get_identifier(br);
    NSMutableArray *list = puntaCEFDownloadsList();
    NSUInteger i;
    for (i = 0; i < [list count]; i++) {
        NSDictionary *d = [list objectAtIndex: i];
        if ([[d objectForKey: @"ownerBrowserId"] intValue] == myId) {
            NSString *st = [d objectForKey: @"status"] ?: @"";
            if ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"] ||
                [st isEqualToString: @"Paused"] || [st isEqualToString: @"Interrupted"]) {
                return YES;
            }
        }
    }
    return NO;
}
- (BOOL) isPrivate { return isPrivate; }
- (BOOL) hasTLSError { return hasTLSError; }
- (BOOL) hasContextError { return hasContextError; }
- (NSString *) currentTitle { return currentTitle; }
- (NSString *) currentURI { return currentURI; }
- (double) loadProgress { return loadProgress; }
- (void) setDelegate: (id)del { delegate = del; }

- (void) shutdown
{
    if (isShutDown) return;
    isShutDown = YES;
    BOOL deferContainerDestroy = (cefClient != NULL && containerXWin != 0);
    if (cefClient) {
        PuntaCefClient *pc = (PuntaCefClient *)cefClient;
        pthread_mutex_lock(&pc->viewLock);
        pc->view = nil;
        if (deferContainerDestroy) {
            pc->pendingDestroyContainer = containerXWin;
        }
        pthread_mutex_unlock(&pc->viewLock);
        if (deferContainerDestroy) {
            /* Lower behind active tab immediately, but keep containerXWin mapped & alive until
             * ls_on_before_close so Chromium's GPU/EGL surface is never destroyed mid-swap! */
            Display *dpy = puntaCefXDisplay();
            if (dpy) {
                XLowerWindow(dpy, (Window)containerXWin);
                XFlush(dpy);
            }
            containerXWin = 0;
        }
        puntaPccLocalRelease(pc);
        cefClient = NULL;
    }
    if (cefBrowser) {
        cef_browser_t *br = (cef_browser_t *)cefBrowser;
        cef_browser_host_t *host = br->get_host(br);
        if (host) {
            host->close_browser(host, 1);
            host->base.release(&host->base);
        }
        br->base.release(&br->base);
        cefBrowser = NULL;
    }
    if (containerXWin != 0) {
        Display *dpy = puntaCefXDisplay();
        if (dpy) {
            XDestroyWindow(dpy, (Window)containerXWin);
            XFlush(dpy);
        }
        containerXWin = 0;
    }
    browserXWin = 0;
}

- (void) _cefAfterCreatedDict: (NSDictionary *)info
{
    cef_browser_t *browser = (cef_browser_t *)[[info objectForKey: @"browser"] pointerValue];
    PuntaCefClient *cbClient = (PuntaCefClient *)[[info objectForKey: @"client"] pointerValue];
    if (!browser) return;
    /* Generation guard (WEB-16): ignore stale callbacks from a superseded/sleeping browser client */
    if (isShutDown || cbClient != (PuntaCefClient *)cefClient ||
        __sync_fetch_and_add(&gCefRunState, 0) != PUNTA_CEF_STATE_RUNNING) {
        cef_browser_host_t *host = browser->get_host(browser);
        if (host) {
            host->close_browser(host, 1);
            host->base.release(&host->base);
        }
        browser->base.release(&browser->base);
        return;
    }
    cefBrowser = browser; /* Takes ownership of ref added in ls_on_after_created */
    cef_browser_host_t *host = browser->get_host(browser);
    if (host) {
        browserXWin = (unsigned long)host->get_window_handle(host);
        host->base.release(&host->base);
    }
    Display *dpy = puntaCefXDisplay();
    unsigned long brParent = 0;
    BOOL brValid = NO;
    if (dpy && browserXWin != 0) {
        brValid = puntaCefIsValidX11Window(dpy, (Window)browserXWin);
        if (brValid) {
            Window root = None, parent = None, *children = NULL;
            unsigned int nchild = 0;
            if (XQueryTree(dpy, (Window)browserXWin, &root, &parent, &children, &nchild)) {
                brParent = (unsigned long)parent;
                if (children) XFree(children);
            }
            if (containerXWin != 0 && brParent != containerXWin) {
                XReparentWindow(dpy, (Window)browserXWin, (Window)containerXWin, 0, 0);
                XSync(dpy, False);
            }
        }
    }
    NSLog(@"PuntaWeb CEF: afterCreated host=0x%lx cont=0x%lx br=0x%lx valid=%d brParent=0x%lx rect=%d,%d %dx%d",
          hostXWin, containerXWin, browserXWin, (int)brValid, brParent, lastX, lastY, lastW, lastH);
    [self _applyX11Geometry];
    if (tabActive) [self focusBrowser];
    if (pendingURL && [pendingURL length] > 0) {
        NSString *u = [[pendingURL copy] autorelease];
        RELEASE(pendingURL); pendingURL = nil;
        [self loadURLString: u];
    }
}

- (void) _cefBeforeCloseClientVal: (NSValue *)clientVal
{
    PuntaCefClient *cbClient = (PuntaCefClient *)[clientVal pointerValue];
    if (cefClient && cbClient != (PuntaCefClient *)cefClient) {
        return; /* Stale close callback from an earlier sleeping/replaced browser */
    }
    if (cefBrowser) {
        cef_browser_t *br = (cef_browser_t *)cefBrowser;
        br->base.release(&br->base);
        cefBrowser = NULL;
    }
    browserXWin = 0;
}

- (void) _cefOpenPopupURL: (NSString *)url
{
    if (delegate && [delegate respondsToSelector: @selector(webView:openNewTabWithURL:)]) {
        [delegate webView: self openNewTabWithURL: url];
    }
}

- (void) _cefAddressChanged: (NSString *)url
{
    ASSIGN(currentURI, url);
    if (delegate) [delegate webViewDidUpdate: self];
}

- (void) _cefTitleChanged: (NSString *)title
{
    if ([title length] > 0) {
        ASSIGN(currentTitle, title);
        if (delegate) [delegate webViewDidUpdate: self];
    }
}

- (void) _cefProgressChangedNum: (NSNumber *)num
{
    loadProgress = [num doubleValue];
    if (delegate) [delegate webViewDidUpdate: self];
}

- (void) _cefLoadingStateDict: (NSDictionary *)info
{
    isLoading = [[info objectForKey: @"loading"] boolValue];
    canGoBack = [[info objectForKey: @"back"] boolValue];
    canGoForward = [[info objectForKey: @"fwd"] boolValue];
    if (!isLoading) loadProgress = 1.0;
    if (delegate) [delegate webViewDidUpdate: self];
}

- (void) _cefFullscreenChangedNum: (NSNumber *)num
{
    BOOL fs = [num boolValue];
    domFullscreenActive = fs;
    if (delegate && [delegate respondsToSelector: @selector(webView:didChangeFullscreen:)]) {
        [delegate webView: self didChangeFullscreen: fs];
    }
}

- (void) _cefFindResultCountNum: (NSNumber *)num
{
    int count = [num intValue];
    if (delegate && [delegate respondsToSelector: @selector(webView:didUpdateFindMatches:)]) {
        [delegate webView: self didUpdateFindMatches: count];
    }
}

- (void) _cefConsoleMessage: (NSString *)msg
{
    if (delegate && [delegate respondsToSelector: @selector(webView:didReceiveConsoleLog:)]) {
        [delegate webView: self didReceiveConsoleLog: msg];
    }
}

- (void) _cefSourceReceivedDict: (NSDictionary *)info
{
    if (isShutDown) return;
    NSString *html = [info objectForKey: @"html"] ?: @"";
    NSString *act  = [info objectForKey: @"action"] ?: @"";
    if (delegate && [delegate respondsToSelector: @selector(webView:didFinishSourceHTML:action:)]) {
        [delegate webView: self didFinishSourceHTML: html action: act];
    }
}

- (void) _cefDidStartDownloadFromBlankTab
{
    if (isShutDown) return;
    BOOL isBlank = (!currentURI || [currentURI length] == 0 || [currentURI isEqualToString: @"about:blank"]);
    if (isBlank && delegate && [delegate respondsToSelector: @selector(webViewDidStartDownloadFromBlankTab:)]) {
        [delegate webViewDidStartDownloadFromBlankTab: self];
    }
}

- (void) loadURLString: (NSString *)urlStr
{
    if (!urlStr) return;
    NSString *trimmed = [urlStr stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([trimmed length] == 0) return;

    NSString *target = trimmed;
    if (![trimmed hasPrefix: @"http://"] && ![trimmed hasPrefix: @"https://"] &&
        ![trimmed hasPrefix: @"file://"] && ![trimmed hasPrefix: @"about:"] &&
        ![trimmed hasPrefix: @"chrome://"]) {
        if ([trimmed rangeOfString: @" "].location != NSNotFound ||
            [trimmed rangeOfString: @"."].location == NSNotFound) {
            NSString *q = [trimmed stringByAddingPercentEscapesUsingEncoding: NSUTF8StringEncoding];
            target = [NSString stringWithFormat: @"https://duckduckgo.com/?q=%@", (q ? q : trimmed)];
        } else {
            target = [@"https://" stringByAppendingString: trimmed];
        }
    }

    ASSIGN(currentURI, target);
    if (!cefBrowser) {
        hasContextError = NO;
        ASSIGN(pendingURL, target);
        [self setNeedsDisplay: YES];
        if (hostXWin != 0) [self _createCEFBrowserIfNeeded];
        return;
    }
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_frame_t *fr = br->get_main_frame(br);
    if (fr) {
        cef_string_t curl;
        puntaCefStrFromNS(target, &curl);
        fr->load_url(fr, &curl);
        cef_string_clear(&curl);
        fr->base.release(&fr->base);
    }
}

- (void) downloadURI: (NSString *)uri
{
    if (!cefBrowser || !uri || [uri length] == 0) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    if (host) {
        cef_string_t curl;
        puntaCefStrFromNS(uri, &curl);
        host->start_download(host, &curl);
        cef_string_clear(&curl);
        host->base.release(&host->base);
    }
}

- (void) goBack      { if (cefBrowser) { cef_browser_t *b = cefBrowser; b->go_back(b); } }
- (void) goForward   { if (cefBrowser) { cef_browser_t *b = cefBrowser; b->go_forward(b); } }
- (void) reload
{
    if (cefBrowser) {
        cef_browser_t *b = cefBrowser;
        b->reload(b);
    } else if (!isShutDown) {
        /* Retry creating browser (e.g. after private context failure — WEB-22) */
        hasContextError = NO;
        if ((!pendingURL || [pendingURL length] == 0) && currentURI && [currentURI length] > 0) {
            ASSIGN(pendingURL, currentURI);
        }
        [self setNeedsDisplay: YES];
        if (hostXWin != 0) [self _createCEFBrowserIfNeeded];
    }
}
- (void) stopLoading { if (cefBrowser) { cef_browser_t *b = cefBrowser; b->stop_load(b); } }

- (void) _applyZoom
{
    if (!cefBrowser) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    if (host) {
        host->set_zoom_level(host, zoomLevel);
        host->base.release(&host->base);
    }
}

- (void) zoomIn    { zoomLevel += 0.5; if (zoomLevel > 5.0) zoomLevel = 5.0; [self _applyZoom]; }
- (void) zoomOut   { zoomLevel -= 0.5; if (zoomLevel < -3.0) zoomLevel = -3.0; [self _applyZoom]; }
- (void) zoomReset { zoomLevel = 0.0; [self _applyZoom]; }
- (void) applySettingsToWebView {}

- (BOOL) isMuted
{
    if (!cefBrowser) return NO;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    BOOL m = NO;
    if (host) {
        m = (host->is_audio_muted(host) != 0);
        host->base.release(&host->base);
    }
    return m;
}

- (void) setMuted: (BOOL)m
{
    if (!cefBrowser) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    if (host) {
        host->set_audio_muted(host, m ? 1 : 0);
        host->base.release(&host->base);
    }
    if (delegate) [delegate webViewDidUpdate: self];
}

- (void) toggleMute { [self setMuted: ![self isMuted]]; }

- (void) findText: (NSString *)q
{
    ASSIGN(lastFindQuery, q);
    if (!cefBrowser || !q || [q length] == 0) {
        [self findFinish];
        return;
    }
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    if (host) {
        cef_string_t cq;
        puntaCefStrFromNS(q, &cq);
        host->find(host, &cq, 1, 0, 0);
        cef_string_clear(&cq);
        host->base.release(&host->base);
    }
}

- (void) findNext
{
    if (!cefBrowser || !lastFindQuery || [lastFindQuery length] == 0) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    if (host) {
        cef_string_t cq;
        puntaCefStrFromNS(lastFindQuery, &cq);
        host->find(host, &cq, 1, 0, 1);
        cef_string_clear(&cq);
        host->base.release(&host->base);
    }
}

- (void) findPrevious
{
    if (!cefBrowser || !lastFindQuery || [lastFindQuery length] == 0) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    if (host) {
        cef_string_t cq;
        puntaCefStrFromNS(lastFindQuery, &cq);
        host->find(host, &cq, 0, 0, 1);
        cef_string_clear(&cq);
        host->base.release(&host->base);
    }
}

- (void) findFinish
{
    if (!cefBrowser) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_browser_host_t *host = br->get_host(br);
    if (host) {
        host->stop_finding(host, 1);
        host->base.release(&host->base);
    }
}

- (void) requestPageSourceForAction: (NSString *)act
{
    if (!cefBrowser) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_frame_t *fr = br->get_main_frame(br);
    if (!fr) return;
    PuntaSourceVisitor *sv = (PuntaSourceVisitor *)calloc(1, sizeof(PuntaSourceVisitor));
    if (!sv) {
        fr->base.release(&fr->base);
        return;
    }
    sv->refcount = 1;
    sv->view = [self retain];
    sv->action = [act copy];
    sv->visitor.base.size = sizeof(cef_string_visitor_t);
    sv->visitor.base.add_ref = sv_add_ref;
    sv->visitor.base.release = sv_release;
    sv->visitor.base.has_one_ref = sv_has_one;
    sv->visitor.base.has_at_least_one_ref = sv_has_any;
    sv->visitor.visit = sv_visit;
    fr->get_source(fr, &sv->visitor);
    fr->base.release(&fr->base);
}

- (void) evalJavaScript: (NSString *)js
{
    if (!cefBrowser || !js || [js length] == 0) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_frame_t *fr = br->get_main_frame(br);
    if (fr) {
        cef_string_t cjs, curl;
        puntaCefStrFromNS(js, &cjs);
        puntaCefStrFromC("about:blank", &curl);
        fr->execute_java_script(fr, &cjs, &curl, 0);
        cef_string_clear(&cjs);
        cef_string_clear(&curl);
        fr->base.release(&fr->base);
    }
}

- (void) execEditCommand: (const char *)cmd
{
    if (!cefBrowser || !cmd) return;
    cef_browser_t *br = (cef_browser_t *)cefBrowser;
    cef_frame_t *fr = br->get_focused_frame(br);
    if (!fr) fr = br->get_main_frame(br);
    if (!fr) return;
    if (strcmp(cmd, "SelectAll") == 0) fr->select_all(fr);
    else if (strcmp(cmd, "Copy") == 0) fr->copy(fr);
    else if (strcmp(cmd, "Cut") == 0) fr->cut(fr);
    else if (strcmp(cmd, "Paste") == 0) fr->paste(fr);
    else if (strcmp(cmd, "Undo") == 0) fr->undo(fr);
    else if (strcmp(cmd, "Redo") == 0) fr->redo(fr);
    fr->base.release(&fr->base);
}

- (void) copyToPasteboard  { [self execEditCommand: "Copy"]; }
- (void) cutToPasteboard   { [self execEditCommand: "Cut"]; }
- (void) pasteFromPasteboard { [self execEditCommand: "Paste"]; }

- (void) exitDOMFullscreen
{
    if (!domFullscreenActive) return;
    domFullscreenActive = NO;
    [self evalJavaScript: @"if (document.fullscreenElement) { document.exitFullscreen(); }"];
}

- (void) drawRect: (NSRect)dirtyRect
{
    if (hasContextError && !cefBrowser) {
        NSRect b = [self bounds];
        [[NSColor colorWithCalibratedRed: 0.98 green: 0.95 blue: 0.95 alpha: 1.0] setFill];
        NSRectFill(b);
        NSString *title = PUNTAL(@"PrivateContextErrorTitle", @"Private Session Could Not Start");
        NSString *msg = PUNTAL(@"PrivateContextErrorMsg", @"Isolated private browsing context could not be created. Normal profile was not used for your privacy. Click Reload to try again.");
        NSDictionary *tAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 16.0], NSFontAttributeName,
            [NSColor colorWithCalibratedRed: 0.65 green: 0.12 blue: 0.12 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSDictionary *mAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 12.5], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.25 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSSize ts = [title sizeWithAttributes: tAttrs];
        CGFloat cy = NSMidY(b);
        [title drawAtPoint: NSMakePoint(MAX(20.0, NSMidX(b) - ts.width * 0.5), cy + 16.0) withAttributes: tAttrs];
        NSRect mRect = NSMakeRect(MAX(24.0, NSMidX(b) - 240.0), cy - 52.0, MIN(480.0, b.size.width - 48.0), 58.0);
        [msg drawInRect: mRect withAttributes: mAttrs];
        return;
    }
    [[NSColor whiteColor] set];
    NSRectFill(dirtyRect);
}

@end

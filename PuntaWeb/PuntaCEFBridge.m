#import "PuntaCEFBridge.h"
#import "../PuntaKit/PuntaKit.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>

#define CEF_X11 1
#include "include/cef_api_hash.h"
#include "include/capi/cef_app_capi.h"
#include "include/capi/cef_browser_capi.h"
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
static int gCefXErr = 0;

static int puntaCefXErrHandler(Display *d, XErrorEvent *e)
{
    (void)d; (void)e;
    gCefXErr = 1;
    return 0;
}

static Display *puntaCefXDisplay(void)
{
    if (!gCefXDpy) {
        gCefXDpy = XOpenDisplay(NULL);
    }
    return gCefXDpy;
}

unsigned long puntaWebResolveX11Window(NSWindow *nsWin)
{
    if (!nsWin) return 0;
    Display *dpy = puntaCefXDisplay();
    if (!dpy) return 0;
    unsigned long xwin = 0;
    if ([nsWin respondsToSelector: @selector(windowRef)]) {
        xwin = (unsigned long)[nsWin windowRef];
    }
    if (xwin == 0 && [nsWin windowNumber] > 0) {
        NSInteger wn = [nsWin windowNumber];
        Atom clAtom = XInternAtom(dpy, "_NET_CLIENT_LIST", False);
        Atom pidAtom = XInternAtom(dpy, "_NET_WM_PID", False);
        Atom actType = None;
        int actFmt = 0;
        unsigned long nitems = 0, bytesAfter = 0;
        unsigned char *prop = NULL;
        pid_t myPid = getpid();
        if (XGetWindowProperty(dpy, DefaultRootWindow(dpy), clAtom, 0, 256, False, XA_WINDOW,
                               &actType, &actFmt, &nitems, &bytesAfter, &prop) == Success && prop) {
            Window *wins = (Window *)prop;
            unsigned long i;
            for (i = 0; i < nitems; i++) {
                unsigned char *pprop = NULL;
                Atom pt = None; int pf = 0; unsigned long pn = 0, pb = 0;
                if (XGetWindowProperty(dpy, wins[i], pidAtom, 0, 1, False, XA_CARDINAL,
                                       &pt, &pf, &pn, &pb, &pprop) == Success && pprop) {
                    pid_t wp = (pid_t)(*(unsigned long *)pprop);
                    XFree(pprop);
                    if (wp == myPid) {
                        xwin = (unsigned long)wins[i];
                        break;
                    }
                }
            }
            XFree(prop);
        }
        if (xwin == 0) xwin = (unsigned long)wn;
    }
    return xwin;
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
        [gCefDownloadObserverTarget performSelector: gCefDownloadObserverSel];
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

    puntaCefStrFromC("enable-features", &k);
    puntaCefStrFromC("VaapiVideoDecoder,VaapiIgnoreDriverChecks", &v);
    cl->append_switch_with_value(cl, &k, &v);
    cef_string_clear(&k); cef_string_clear(&v);

    puntaCefStrFromC("password-store", &k);
    puntaCefStrFromC("basic", &v);
    cl->append_switch_with_value(cl, &k, &v);
    cef_string_clear(&k); cef_string_clear(&v);

    const char *flags[] = {
        "ignore-gpu-blocklist",
        "no-first-run",
        "disable-sync",
        "disable-gpu-sandbox",
        NULL
    };
    int i;
    for (i = 0; flags[i]; i++) {
        puntaCefStrFromC(flags[i], &k);
        cl->append_switch(cl, &k);
        cef_string_clear(&k);
    }
}

static cef_app_t gCefApp;

static void puntaInitCefAppStruct(void)
{
    static BOOL inited = NO;
    if (inited) return;
    inited = YES;
    memset(&gCefApp, 0, sizeof(gCefApp));
    gCefApp.base.size = sizeof(cef_app_t);
    gCefApp.base.add_ref = app_add_ref;
    gCefApp.base.release = app_release;
    gCefApp.base.has_one_ref = app_has_one_ref;
    gCefApp.base.has_at_least_one_ref = app_has_at_least_one_ref;
    gCefApp.on_before_command_line_processing = app_on_before_cmd_line;
}

int puntaCEFBootstrap(int argc, char **argv)
{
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

    cef_settings_t settings;
    memset(&settings, 0, sizeof(settings));
    settings.size = sizeof(cef_settings_t);
    settings.no_sandbox = 1;
    settings.multi_threaded_message_loop = 0;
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
        puntaLog(@"PuntaWeb", @"cef_initialize failed (resDir=%@)", cefResDir);
        return NO;
    }
    gCefInitialized = YES;
    return YES;
}

void puntaCEFDoMessageLoopWork(void)
{
    if (gCefInitialized) {
        cef_do_message_loop_work();
    }
}

void puntaCEFShutdown(void)
{
    if (!gCefInitialized) return;
    if (gCefIncognitoCtx) {
        gCefIncognitoCtx->base.base.release(&gCefIncognitoCtx->base.base);
        gCefIncognitoCtx = NULL;
    }
    puntaCEFCancelAllDownloads();
    gCefInitialized = NO;
    cef_shutdown();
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
    PuntaWebView *view; /* non-owning; cleared in shutdown/dealloc */
} PuntaCefClient;

static void CEF_CALLBACK pcc_add_ref(cef_base_ref_counted_t *base)
{
    PuntaCefClient *c = (PuntaCefClient *)base;
    __sync_add_and_fetch(&c->refcount, 1);
}
static int CEF_CALLBACK pcc_release(cef_base_ref_counted_t *base)
{
    PuntaCefClient *c = (PuntaCefClient *)base;
    if (__sync_sub_and_fetch(&c->refcount, 1) == 0) {
        free(c);
        return 1;
    }
    return 0;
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

/* Forward private Obj-C callbacks on PuntaWebView */
@interface PuntaWebView (CEFCallbacks)
- (void) _cefAfterCreated: (cef_browser_t *)browser;
- (void) _cefBeforeClose: (cef_browser_t *)browser;
- (void) _cefOpenPopupURL: (NSString *)url;
- (void) _cefAddressChanged: (NSString *)url;
- (void) _cefTitleChanged: (NSString *)title;
- (void) _cefProgressChanged: (double)prog;
- (void) _cefLoadingStateChanged: (BOOL)loading back: (BOOL)b fwd: (BOOL)f;
- (void) _cefFullscreenChanged: (BOOL)fs;
- (void) _cefFindResultCount: (int)count;
- (void) _cefConsoleMessage: (NSString *)msg;
- (void) _cefSourceReceived: (NSString *)html action: (NSString *)act;
@end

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
    (void)target_disposition; (void)user_gesture; (void)popupFeatures;
    (void)windowInfo; (void)client; (void)settings; (void)extra_info; (void)no_javascript_access;
    PuntaCefClient *pc = ls_parent(self);
    if (pc->view && target_url && target_url->length > 0) {
        NSString *u = puntaNSFromCefStr(target_url);
        if ([u length] > 0) {
            [pc->view _cefOpenPopupURL: u];
        }
    }
    return 1; /* Cancel native popup; open in Punta tab instead */
}

static void CEF_CALLBACK ls_on_after_created(cef_life_span_handler_t *self, cef_browser_t *browser)
{
    PuntaCefClient *pc = ls_parent(self);
    if (pc->view && browser) {
        [pc->view _cefAfterCreated: browser];
    }
}

static void CEF_CALLBACK ls_on_before_close(cef_life_span_handler_t *self, cef_browser_t *browser)
{
    PuntaCefClient *pc = ls_parent(self);
    if (pc->view) {
        [pc->view _cefBeforeClose: browser];
    }
}

/* --- Display Handler --- */
static void CEF_CALLBACK dp_on_address_change(cef_display_handler_t *self, cef_browser_t *browser,
                                              cef_frame_t *frame, const cef_string_t *url)
{
    (void)browser;
    PuntaCefClient *pc = dp_parent(self);
    if (pc->view && frame && frame->is_main(frame)) {
        [pc->view _cefAddressChanged: puntaNSFromCefStr(url)];
    }
}

static void CEF_CALLBACK dp_on_title_change(cef_display_handler_t *self, cef_browser_t *browser,
                                            const cef_string_t *title)
{
    (void)browser;
    PuntaCefClient *pc = dp_parent(self);
    if (pc->view) {
        [pc->view _cefTitleChanged: puntaNSFromCefStr(title)];
    }
}

static void CEF_CALLBACK dp_on_fullscreen_change(cef_display_handler_t *self, cef_browser_t *browser, int fullscreen)
{
    (void)browser;
    PuntaCefClient *pc = dp_parent(self);
    if (pc->view) {
        [pc->view _cefFullscreenChanged: (fullscreen != 0)];
    }
}

static void CEF_CALLBACK dp_on_progress_change(cef_display_handler_t *self, cef_browser_t *browser, double progress)
{
    (void)browser;
    PuntaCefClient *pc = dp_parent(self);
    if (pc->view) {
        [pc->view _cefProgressChanged: progress];
    }
}

static int CEF_CALLBACK dp_on_console_msg(cef_display_handler_t *self, cef_browser_t *browser,
                                          cef_log_severity_t level, const cef_string_t *message,
                                          const cef_string_t *source, int line)
{
    (void)browser; (void)level;
    PuntaCefClient *pc = dp_parent(self);
    if (pc->view && message) {
        NSString *m = [NSString stringWithFormat: @"%@ (%@:%d)",
                       puntaNSFromCefStr(message), puntaNSFromCefStr(source), line];
        [pc->view _cefConsoleMessage: m];
    }
    return 0;
}

/* --- Load Handler --- */
static void CEF_CALLBACK ld_on_loading_state_change(cef_load_handler_t *self, cef_browser_t *browser,
                                                    int isLoading, int canGoBack, int canGoForward)
{
    (void)browser;
    PuntaCefClient *pc = ld_parent(self);
    if (pc->view) {
        [pc->view _cefLoadingStateChanged: (isLoading != 0) back: (canGoBack != 0) fwd: (canGoForward != 0)];
    }
}

/* --- Find Handler --- */
static void CEF_CALLBACK fn_on_find_result(cef_find_handler_t *self, cef_browser_t *browser,
                                           int identifier, int count, const cef_rect_t *selectionRect,
                                           int activeMatchOrdinal, int finalUpdate)
{
    (void)browser; (void)identifier; (void)selectionRect; (void)activeMatchOrdinal; (void)finalUpdate;
    PuntaCefClient *pc = fn_parent(self);
    if (pc->view) {
        [pc->view _cefFindResultCount: count];
    }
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
    (void)self; (void)browser;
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
    NSMutableArray *list = puntaCEFDownloadsList();
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithUnsignedInt: dlId], @"cefId",
        [dest lastPathComponent], @"name",
        dest, @"dest",
        @"Downloading...", @"status",
        [NSNumber numberWithDouble: 0.0], @"progress",
        nil];
    [list insertObject: entry atIndex: 0];
    puntaCEFNotifyDownloadsChanged();

    cef_string_t cdest;
    puntaCefStrFromNS(dest, &cdest);
    callback->cont(callback, &cdest, 0);
    cef_string_clear(&cdest);
    return 1;
}

static void CEF_CALLBACK dl_on_download_updated(cef_download_handler_t *self, cef_browser_t *browser,
                                                cef_download_item_t *item, cef_download_item_callback_t *callback)
{
    (void)self; (void)browser;
    if (!item) return;
    uint32_t dlId = item->get_id(item);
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
    if (!entry) return;

    int pct = item->get_percent_complete(item);
    if (pct >= 0) [entry setObject: [NSNumber numberWithDouble: (double)pct / 100.0] forKey: @"progress"];

    cef_download_item_callback_t *oldCb = (cef_download_item_callback_t *)[[entry objectForKey: @"cefCancelPtr"] pointerValue];
    if (item->is_complete(item)) {
        [entry setObject: @"Completed" forKey: @"status"];
        [entry setObject: [NSNumber numberWithDouble: 1.0] forKey: @"progress"];
        if (oldCb) { oldCb->base.release(&oldCb->base); [entry removeObjectForKey: @"cefCancelPtr"]; }
    } else if (item->is_canceled(item)) {
        [entry setObject: @"Cancelled" forKey: @"status"];
        if (oldCb) { oldCb->base.release(&oldCb->base); [entry removeObjectForKey: @"cefCancelPtr"]; }
    } else if (callback) {
        if (oldCb) oldCb->base.release(&oldCb->base);
        callback->base.add_ref(&callback->base);
        [entry setObject: [NSValue valueWithPointer: callback] forKey: @"cefCancelPtr"];
    }
    puntaCEFNotifyDownloadsChanged();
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
    c->refcount = 1;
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
    PuntaSourceVisitor *sv = (PuntaSourceVisitor *)self;
    if (sv->view && ![sv->view isShutDown]) {
        [sv->view _cefSourceReceived: puntaNSFromCefStr(str) action: sv->action];
    }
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
    if (!gCefInitialized || isShutDown || cefBrowser || cefClient || hostXWin == 0) return;
    int w = (lastW > 32) ? lastW : 820;
    int h = (lastH > 32) ? lastH : 500;

    PuntaCefClient *pc = puntaCreateCefClient(self);
    cefClient = pc;

    cef_window_info_t wi;
    memset(&wi, 0, sizeof(wi));
    wi.size = sizeof(cef_window_info_t);
    wi.parent_window = (cef_window_handle_t)hostXWin;
    wi.bounds.x = lastX;
    wi.bounds.y = lastY;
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
    if (isPrivate) {
        if (!gCefIncognitoCtx) {
            cef_request_context_settings_t rcs;
            memset(&rcs, 0, sizeof(rcs));
            rcs.size = sizeof(cef_request_context_settings_t);
            gCefIncognitoCtx = cef_request_context_create_context(&rcs, NULL);
        }
        reqCtx = gCefIncognitoCtx;
        if (reqCtx) reqCtx->base.base.add_ref(&reqCtx->base.base);
    }

    /* CEF takes one ref on client */
    pcc_add_ref(&pc->client.base);
    cef_browser_host_create_browser(&wi, &pc->client, &curl, &bs, NULL, reqCtx);
    cef_string_clear(&curl);
}

- (void) _applyX11Geometry
{
    if (browserXWin == 0 || lastW < 16 || lastH < 16) return;
    Display *dpy = puntaCefXDisplay();
    if (!dpy) return;
    gCefXErr = 0;
    XErrorHandler prev = XSetErrorHandler(puntaCefXErrHandler);
    XMoveResizeWindow(dpy, (Window)browserXWin, lastX, lastY, (unsigned int)lastW, (unsigned int)lastH);
    if (tabActive) {
        XMapWindow(dpy, (Window)browserXWin);
    } else {
        XUnmapWindow(dpy, (Window)browserXWin);
    }
    XFlush(dpy);
    XSetErrorHandler(prev);
}

- (void) syncHostWindow: (NSWindow *)nsWin x: (int)x y: (int)y w: (int)w h: (int)h
{
    if (isShutDown || !nsWin || w < 16 || h < 16) return;
    unsigned long xw = puntaWebResolveX11Window(nsWin);
    if (xw == 0) return;
    hostXWin = xw;
    lastX = x; lastY = y; lastW = w; lastH = h;
    if (!cefClient && !isSleeping) {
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
            [self _createCEFBrowserIfNeeded];
        }
    }
    [self _applyX11Geometry];
    if (active) [self focusBrowser];
}

- (void) focusBrowser
{
    if (!cefBrowser || isShutDown || !tabActive) return;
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
- (BOOL) isPrivate { return isPrivate; }
- (BOOL) hasTLSError { return hasTLSError; }
- (NSString *) currentTitle { return currentTitle; }
- (NSString *) currentURI { return currentURI; }
- (double) loadProgress { return loadProgress; }
- (void) setDelegate: (id)del { delegate = del; }

- (void) shutdown
{
    if (isShutDown) return;
    isShutDown = YES;
    if (cefClient) {
        PuntaCefClient *pc = (PuntaCefClient *)cefClient;
        pc->view = nil;
        pcc_release(&pc->client.base);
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
    browserXWin = 0;
}

- (void) _cefAfterCreated: (cef_browser_t *)browser
{
    if (isShutDown || !browser) return;
    browser->base.add_ref(&browser->base);
    cefBrowser = browser;
    cef_browser_host_t *host = browser->get_host(browser);
    if (host) {
        browserXWin = (unsigned long)host->get_window_handle(host);
        host->base.release(&host->base);
    }
    [self _applyX11Geometry];
    if (pendingURL && [pendingURL length] > 0) {
        NSString *u = [[pendingURL copy] autorelease];
        RELEASE(pendingURL); pendingURL = nil;
        [self loadURLString: u];
    }
}

- (void) _cefBeforeClose: (cef_browser_t *)browser
{
    (void)browser;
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

- (void) _cefProgressChanged: (double)prog
{
    loadProgress = prog;
    if (delegate) [delegate webViewDidUpdate: self];
}

- (void) _cefLoadingStateChanged: (BOOL)loading back: (BOOL)b fwd: (BOOL)f
{
    isLoading = loading;
    canGoBack = b;
    canGoForward = f;
    if (!loading) loadProgress = 1.0;
    if (delegate) [delegate webViewDidUpdate: self];
}

- (void) _cefFullscreenChanged: (BOOL)fs
{
    domFullscreenActive = fs;
    if (delegate && [delegate respondsToSelector: @selector(webView:didChangeFullscreen:)]) {
        [delegate webView: self didChangeFullscreen: fs];
    }
}

- (void) _cefFindResultCount: (int)count
{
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

- (void) _cefSourceReceived: (NSString *)html action: (NSString *)act
{
    if (delegate && [delegate respondsToSelector: @selector(webView:didFinishSourceHTML:action:)]) {
        [delegate webView: self didFinishSourceHTML: html action: act];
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
        ASSIGN(pendingURL, target);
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
- (void) reload      { if (cefBrowser) { cef_browser_t *b = cefBrowser; b->reload(b); } }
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
    sv->refcount = 1;
    sv->view = self;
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
    [[NSColor whiteColor] set];
    NSRectFill(dirtyRect);
}

@end

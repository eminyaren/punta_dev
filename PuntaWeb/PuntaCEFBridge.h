#ifndef PUNTA_CEF_BRIDGE_H
#define PUNTA_CEF_BRIDGE_H

#import <AppKit/AppKit.h>

@class PuntaWebView;

@protocol PuntaWebViewDelegate <NSObject>
- (void) webViewDidUpdate: (PuntaWebView *)wv;
- (void) webView: (PuntaWebView *)wv openNewTabWithURL: (NSString *)url;
- (void) webView: (PuntaWebView *)wv didUpdateFindMatches: (int)count;
- (void) webView: (PuntaWebView *)wv didReceiveConsoleLog: (NSString *)msg;
- (void) webView: (PuntaWebView *)wv didFinishSourceHTML: (NSString *)html action: (NSString *)act;
- (void) webView: (PuntaWebView *)wv didChangeFullscreen: (BOOL)fs;
@optional
- (void) webViewDidUpdateDownloads;
- (void) webViewDidStartDownloadFromBlankTab: (PuntaWebView *)wv;
@end

/* Call at the very top of main(), BEFORE [NSApplication sharedApplication].
 * Returns >= 0 if this process was a CEF helper subprocess (caller must exit with that code),
 * or -1 if this is the main browser UI process. */
int puntaCEFBootstrap(int argc, char **argv);

/* Initialize CEF runtime in the main browser UI process. */
BOOL puntaCEFInitialize(int argc, char **argv, NSString *cacheRoot, NSString *cefResDir, NSString *downloadDir);

/* Pump CEF work on the main UI thread (call from NSTimer ~10ms). */
void puntaCEFDoMessageLoopWork(void);

/* Shutdown CEF cleanly before process exit.
 * Returns YES iff cef_shutdown() completed (or CEF was never initialized); NO on timeout with live objects. */
BOOL puntaCEFShutdown(void);
NSString *puntaCEFShutdownDiagnostic(void);
NSString *puntaCEFHandlerRefTraceSummary(void);

/* Clear all CEF cookies & cache data. */
void puntaCEFClearBrowsingData(void);

/* Shared downloads array (NSMutableDictionary entries compatible with PuntaWeb UI) */
NSMutableArray *puntaCEFDownloadsList(void);
void puntaCEFPauseDownloadAtIndex(NSUInteger idx);
void puntaCEFResumeDownloadAtIndex(NSUInteger idx);
void puntaCEFCancelDownloadAtIndex(NSUInteger idx);
void puntaCEFCancelAllDownloads(void);
void puntaCEFSetDownloadObserver(id target, SEL sel);

/* Resolve NSWindow's underlying X11 Window ID */
unsigned long puntaWebResolveX11Window(NSWindow *nsWin);

/* Set or clear _NET_WM_STATE_FULLSCREEN on an NSWindow via puntawm */
void puntaWebSetWindowFullscreen(NSWindow *nsWin, BOOL enable);

@interface PuntaWebView : NSView
{
    void *cefClient;      /* PuntaCefClient* (refcounted C struct) */
    void *cefBrowser;     /* cef_browser_t* (owned ref) */
    unsigned long hostXWin;
    unsigned long containerXWin;
    unsigned long browserXWin;
    int lastX, lastY, lastW, lastH;
    BOOL tabActive;
    BOOL isShutDown;
    BOOL isSleeping;
    BOOL isPrivate;
    BOOL isLoading;
    BOOL canGoBack;
    BOOL canGoForward;
    BOOL hasTLSError;
    BOOL hasContextError;
    BOOL domFullscreenActive;
    double loadProgress;
    double zoomLevel;
    NSString *pendingURL;
    NSString *sleepingURI;
    NSString *currentTitle;
    NSString *currentURI;
    NSString *lastFindQuery;
    NSTimeInterval lastActiveTime;
    id delegate;
}
- (id) initWithFrame: (NSRect)frame ephemeral: (BOOL)priv;
- (void) setDelegate: (id)del;
- (void) syncHostWindow: (NSWindow *)nsWin x: (int)x y: (int)y w: (int)w h: (int)h;
- (void) setTabActive: (BOOL)active;
- (void) suspendToSleep;
- (BOOL) isSleeping;
- (NSTimeInterval) lastActiveTime;
- (void) shutdown;
- (BOOL) isShutDown;
- (BOOL) hasActiveDownload;
- (BOOL) isPrivate;
- (BOOL) hasTLSError;
- (BOOL) hasContextError;
- (BOOL) isMuted;
- (void) setMuted: (BOOL)m;
- (void) toggleMute;
- (void) loadURLString: (NSString *)urlStr;
- (void) downloadURI: (NSString *)uri;
- (void) goBack;
- (void) goForward;
- (void) reload;
- (void) stopLoading;
- (void) zoomIn;
- (void) zoomOut;
- (void) zoomReset;
- (void) applySettingsToWebView;
- (void) findText: (NSString *)q;
- (void) findNext;
- (void) findPrevious;
- (void) findFinish;
- (void) requestPageSourceForAction: (NSString *)act;
- (void) evalJavaScript: (NSString *)js;
- (void) execEditCommand: (const char *)cmd;
- (void) copyToPasteboard;
- (void) cutToPasteboard;
- (void) pasteFromPasteboard;
- (void) exitDOMFullscreen;
- (void) focusBrowser;
- (NSString *) currentTitle;
- (NSString *) currentURI;
- (double) loadProgress;
@end

#endif /* PUNTA_CEF_BRIDGE_H */

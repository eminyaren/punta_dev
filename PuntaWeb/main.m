#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#import "../PuntaKit/PuntaKit.h"
#import "../PuntaKit/PuntaToolbar.h"

#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <math.h>
#include <dirent.h>
#include <X11/Xlib.h>
#include <X11/Xatom.h>
#include <X11/Xutil.h>
#include <X11/extensions/shape.h>
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES2/gl2.h>
#include <GLES2/gl2ext.h>
#include <wpe/webkit.h>
#include <wpe/fdo.h>
#include <wpe/fdo-egl.h>
#include <wpe/unstable/fdo-shm.h>
#include <wayland-server-core.h>

/* ============================================================================
 * X11 / EGL / GLES2 Donanımsal GPU Sunum Katmanı (VM/Hata durumunda wl_shm yedekli)
 * ============================================================================ */
static BOOL       gWebUseEGL          = NO;
static BOOL       gWebUseExternalOES  = NO;
static BOOL       gWebEGLVisible      = NO;
static int        gWebEGLConsecErrors = 0;
static BOOL       gWebEGLRestarting   = NO;
static BOOL       gWebSetSkiaCPUEnv   = NO;
static BOOL       gWebSetGstRankEnv   = NO;
static char       gWebArgv0[512]      = {0};
static Display   *gWebXDpy            = NULL;
static EGLDisplay gWebEGLDpy          = EGL_NO_DISPLAY;
static EGLConfig  gWebEGLCfg          = NULL;
static EGLContext gWebEGLCtx          = EGL_NO_CONTEXT;
static Window     gWebEGLWin          = None;
static Window     gWebEGLParent       = None;
static Colormap   gWebEGLCmap         = None;
static EGLSurface gWebEGLSurf         = EGL_NO_SURFACE;
static GLuint     gWebEGLProg         = 0;
static GLuint     gWebEGLTex          = 0;
static GLint      gWebEGLAttrPos      = -1;
static GLint      gWebEGLAttrUV       = -1;
static GLint      gWebEGLUnifTex      = -1;
static int        gWebEGLX            = -1;
static int        gWebEGLY            = -1;
static int        gWebEGLW            = 0;
static int        gWebEGLH            = 0;
static PFNGLEGLIMAGETARGETTEXTURE2DOESPROC gGLImageTargetTex2D = NULL;

static int gWebX11ErrFlag = 0;
static int puntaWebX11ErrHandler(Display *d, XErrorEvent *ev)
{
    (void)d; (void)ev;
    gWebX11ErrFlag = 1;
    return 0;
}

static BOOL puntaWebIsValidX11Window(Display *dpy, Window w)
{
    if (!dpy || w == None) return NO;
    XWindowAttributes attr;
    gWebX11ErrFlag = 0;
    XErrorHandler prev = XSetErrorHandler(puntaWebX11ErrHandler);
    Status ok = XGetWindowAttributes(dpy, w, &attr);
    XSync(dpy, False);
    XSetErrorHandler(prev);
    return (ok != 0 && gWebX11ErrFlag == 0);
}

static Window puntaWebFindWindowByPid(Display *dpy, Window node, Atom pidAtom, unsigned long targetPid)
{
    Window rootRet = None, parentRet = None, *children = NULL;
    unsigned int nchildren = 0, i;
    if (!XQueryTree(dpy, node, &rootRet, &parentRet, &children, &nchildren)) return None;
    Window found = None;
    for (i = 0; i < nchildren && found == None; i++) {
        Atom actualType = None;
        int actualFmt = 0;
        unsigned long nitems = 0, bytesAfter = 0;
        unsigned char *prop = NULL;
        if (XGetWindowProperty(dpy, children[i], pidAtom, 0, 1, False, XA_CARDINAL,
                               &actualType, &actualFmt, &nitems, &bytesAfter, &prop) == Success && prop) {
            unsigned long wpid = *(unsigned long *)prop;
            XFree(prop);
            if (wpid == targetPid) {
                XWindowAttributes a;
                if (XGetWindowAttributes(dpy, children[i], &a) && a.width >= 300 && a.height >= 200) {
                    found = children[i];
                    break;
                }
            }
        }
        found = puntaWebFindWindowByPid(dpy, children[i], pidAtom, targetPid);
    }
    if (children) XFree(children);
    return found;
}

static Window puntaWebResolveX11Window(Display *dpy, NSWindow *nsWin)
{
    if (!dpy || !nsWin) return None;
    NSInteger wn = [nsWin windowNumber];
    void *dev = [GSCurrentServer() windowDevice: (int)wn];
    if (dev) {
        Window cand = (Window)(uintptr_t)dev;
        if (puntaWebIsValidX11Window(dpy, cand)) return cand;
    }
    if (wn > 0 && puntaWebIsValidX11Window(dpy, (Window)wn)) return (Window)wn;
    Atom pidAtom = XInternAtom(dpy, "_NET_WM_PID", True);
    if (pidAtom != None) {
        return puntaWebFindWindowByPid(dpy, DefaultRootWindow(dpy), pidAtom, (unsigned long)getpid());
    }
    return None;
}

static void puntaWebSetWindowFullscreen(NSWindow *nsWin, BOOL enable)
{
    if (!nsWin) return;
    Display *dpy = gWebXDpy;
    BOOL ownDpy = NO;
    if (!dpy) {
        dpy = XOpenDisplay(NULL);
        if (!dpy) return;
        ownDpy = YES;
    }
    Window xw = puntaWebResolveX11Window(dpy, nsWin);
    if (xw != None) {
        Atom wmState = XInternAtom(dpy, "_NET_WM_STATE", False);
        Atom wmFs    = XInternAtom(dpy, "_NET_WM_STATE_FULLSCREEN", False);
        XEvent ev;
        memset(&ev, 0, sizeof(ev));
        ev.xclient.type         = ClientMessage;
        ev.xclient.window       = xw;
        ev.xclient.message_type = wmState;
        ev.xclient.format       = 32;
        ev.xclient.data.l[0]    = enable ? 1 : 0; /* _NET_WM_STATE_ADD / REMOVE */
        ev.xclient.data.l[1]    = (long)wmFs;
        ev.xclient.data.l[2]    = 0;
        ev.xclient.data.l[3]    = 1;
        XSendEvent(dpy, DefaultRootWindow(dpy), False,
                   SubstructureRedirectMask | SubstructureNotifyMask, &ev);
        XFlush(dpy);
    }
    if (ownDpy) XCloseDisplay(dpy);
}

static GLuint puntaWebCompileShader(GLenum type, const char *src)
{
    GLuint s = glCreateShader(type);
    if (!s) return 0;
    glShaderSource(s, 1, &src, NULL);
    glCompileShader(s);
    GLint ok = 0;
    glGetShaderiv(s, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        glDeleteShader(s);
        return 0;
    }
    return s;
}

static BOOL puntaWebInitGLResources(void)
{
    if (gWebEGLProg != 0 && gWebEGLTex != 0) return YES;
    static const char *kVS =
        "attribute vec2 aPos;\n"
        "attribute vec2 aUV;\n"
        "varying vec2 vUV;\n"
        "void main() { vUV = aUV; gl_Position = vec4(aPos, 0.0, 1.0); }\n";
    static const char *kFS2D =
        "precision mediump float;\n"
        "varying vec2 vUV;\n"
        "uniform sampler2D uTex;\n"
        "void main() { gl_FragColor = vec4(texture2D(uTex, vUV).rgb, 1.0); }\n";
    static const char *kFSExt =
        "#extension GL_OES_EGL_image_external : require\n"
        "precision mediump float;\n"
        "varying vec2 vUV;\n"
        "uniform samplerExternalOES uTex;\n"
        "void main() { gl_FragColor = vec4(texture2D(uTex, vUV).rgb, 1.0); }\n";

    GLuint vs = puntaWebCompileShader(GL_VERTEX_SHADER, kVS);
    GLuint fs = puntaWebCompileShader(GL_FRAGMENT_SHADER, gWebUseExternalOES ? kFSExt : kFS2D);
    if (!fs && gWebUseExternalOES) {
        gWebUseExternalOES = NO;
        fs = puntaWebCompileShader(GL_FRAGMENT_SHADER, kFS2D);
    }
    if (!vs || !fs) {
        if (vs) glDeleteShader(vs);
        if (fs) glDeleteShader(fs);
        return NO;
    }
    gWebEGLProg = glCreateProgram();
    glAttachShader(gWebEGLProg, vs);
    glAttachShader(gWebEGLProg, fs);
    glLinkProgram(gWebEGLProg);
    glDeleteShader(vs);
    glDeleteShader(fs);
    GLint ok = 0;
    glGetProgramiv(gWebEGLProg, GL_LINK_STATUS, &ok);
    if (!ok) {
        glDeleteProgram(gWebEGLProg);
        gWebEGLProg = 0;
        return NO;
    }
    gWebEGLAttrPos = glGetAttribLocation(gWebEGLProg, "aPos");
    gWebEGLAttrUV  = glGetAttribLocation(gWebEGLProg, "aUV");
    gWebEGLUnifTex = glGetUniformLocation(gWebEGLProg, "uTex");
    GLenum texTarget = gWebUseExternalOES ? GL_TEXTURE_EXTERNAL_OES : GL_TEXTURE_2D;
    glGenTextures(1, &gWebEGLTex);
    glBindTexture(texTarget, gWebEGLTex);
    glTexParameteri(texTarget, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(texTarget, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(texTarget, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(texTarget, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glBindTexture(texTarget, 0);
    return YES;
}

static BOOL puntaWebInitEGL(void)
{
    gWebXDpy = XOpenDisplay(NULL);
    if (!gWebXDpy) {
        puntaLog(@"PuntaWeb", @"EGL init skipped: XOpenDisplay failed");
        return NO;
    }
    gWebEGLDpy = eglGetDisplay((EGLNativeDisplayType)gWebXDpy);
    if (gWebEGLDpy == EGL_NO_DISPLAY) {
        puntaLog(@"PuntaWeb", @"EGL init failed: EGL_NO_DISPLAY");
        goto fail;
    }
    EGLint maj = 0, min = 0;
    if (!eglInitialize(gWebEGLDpy, &maj, &min)) {
        puntaLog(@"PuntaWeb", @"EGL init failed: eglInitialize err=0x%x", (unsigned)eglGetError());
        goto fail;
    }
    if (!eglBindAPI(EGL_OPENGL_ES_API)) goto fail;

    /* 24-bit opak TrueColor yapılandırma: GNUstep X11 üst penceresiyle uyumlu */
    static const EGLint cfgAttrs[] = {
        EGL_SURFACE_TYPE,    EGL_WINDOW_BIT | EGL_PBUFFER_BIT,
        EGL_RED_SIZE,        8,
        EGL_GREEN_SIZE,      8,
        EGL_BLUE_SIZE,       8,
        EGL_ALPHA_SIZE,      0,
        EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT,
        EGL_NONE
    };
    EGLint numCfg = 0;
    if (!eglChooseConfig(gWebEGLDpy, cfgAttrs, &gWebEGLCfg, 1, &numCfg) || numCfg < 1) {
        static const EGLint cfgAttrs2[] = {
            EGL_SURFACE_TYPE,    EGL_WINDOW_BIT,
            EGL_RED_SIZE,        8,
            EGL_GREEN_SIZE,      8,
            EGL_BLUE_SIZE,       8,
            EGL_ALPHA_SIZE,      0,
            EGL_RENDERABLE_TYPE, EGL_OPENGL_ES2_BIT,
            EGL_NONE
        };
        if (!eglChooseConfig(gWebEGLDpy, cfgAttrs2, &gWebEGLCfg, 1, &numCfg) || numCfg < 1) {
            puntaLog(@"PuntaWeb", @"EGL init failed: no matching 24-bit config");
            goto fail;
        }
    }

    static const EGLint ctxAttrs[] = {
        EGL_CONTEXT_CLIENT_VERSION, 2,
        EGL_NONE
    };
    gWebEGLCtx = eglCreateContext(gWebEGLDpy, gWebEGLCfg, EGL_NO_CONTEXT, ctxAttrs);
    if (gWebEGLCtx == EGL_NO_CONTEXT) {
        puntaLog(@"PuntaWeb", @"EGL init failed: eglCreateContext err=0x%x", (unsigned)eglGetError());
        goto fail;
    }

    /* Gerçek donanım GPU ve temel GL kaynaklarını doğrula:
     * makeCurrent veya shader/program hazırlığı başarısızsa ya da llvmpipe/swrast dönerse
     * WPE EGL başlatılmadan güvenli wl_shm yoluna düş. */
    {
        EGLSurface probeSurf = EGL_NO_SURFACE;
        BOOL madeCurrent = eglMakeCurrent(gWebEGLDpy, EGL_NO_SURFACE, EGL_NO_SURFACE, gWebEGLCtx);
        if (!madeCurrent) {
            static const EGLint pbAttrs[] = { EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE };
            probeSurf = eglCreatePbufferSurface(gWebEGLDpy, gWebEGLCfg, pbAttrs);
            if (probeSurf != EGL_NO_SURFACE) {
                madeCurrent = eglMakeCurrent(gWebEGLDpy, probeSurf, probeSurf, gWebEGLCtx);
            }
        }
        if (!madeCurrent) {
            puntaLog(@"PuntaWeb", @"EGL init failed: unable to make probe context current (err=0x%x)", (unsigned)eglGetError());
            if (probeSurf != EGL_NO_SURFACE) eglDestroySurface(gWebEGLDpy, probeSurf);
            goto fail;
        }
        const char *rend = (const char *)glGetString(GL_RENDERER);
        const char *vend = (const char *)glGetString(GL_VENDOR);
        const char *exts = (const char *)glGetString(GL_EXTENSIONS);
        puntaLog(@"PuntaWeb", @"EGL %d.%d — Vendor: %s | Renderer: %s",
                 maj, min, vend ? vend : "?", rend ? rend : "?");
        if (!rend || rend[0] == '\0' ||
            strstr(rend, "llvmpipe") || strstr(rend, "softpipe") || strstr(rend, "swrast")) {
            puntaLog(@"PuntaWeb", @"Software or unknown GL renderer (%s); falling back to wl_shm", rend ? rend : "null");
            eglMakeCurrent(gWebEGLDpy, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
            if (probeSurf != EGL_NO_SURFACE) eglDestroySurface(gWebEGLDpy, probeSurf);
            goto fail;
        }
        if (exts && strstr(exts, "GL_OES_EGL_image_external") != NULL) {
            gWebUseExternalOES = YES;
        }
        if (!puntaWebInitGLResources()) {
            puntaLog(@"PuntaWeb", @"EGL init failed: GL shader/texture resources failed to compile");
            eglMakeCurrent(gWebEGLDpy, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
            if (probeSurf != EGL_NO_SURFACE) eglDestroySurface(gWebEGLDpy, probeSurf);
            goto fail;
        }
        eglMakeCurrent(gWebEGLDpy, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        if (probeSurf != EGL_NO_SURFACE) eglDestroySurface(gWebEGLDpy, probeSurf);
    }

    gGLImageTargetTex2D = (PFNGLEGLIMAGETARGETTEXTURE2DOESPROC)eglGetProcAddress("glEGLImageTargetTexture2DOES");
    if (!gGLImageTargetTex2D) {
        puntaLog(@"PuntaWeb", @"EGL init failed: glEGLImageTargetTexture2DOES unavailable");
        goto fail;
    }

    if (!wpe_fdo_initialize_for_egl_display(gWebEGLDpy)) {
        puntaLog(@"PuntaWeb", @"EGL init failed: wpe_fdo_initialize_for_egl_display returned false");
        goto fail;
    }
    gWebUseEGL = YES;
    return YES;

fail:
    if (gWebEGLDpy != EGL_NO_DISPLAY) {
        if (gWebEGLCtx != EGL_NO_CONTEXT) {
            if (gWebEGLProg != 0 || gWebEGLTex != 0) {
                gWebEGLProg = 0;
                gWebEGLTex = 0;
            }
            eglDestroyContext(gWebEGLDpy, gWebEGLCtx);
        }
        eglTerminate(gWebEGLDpy);
    }
    gWebEGLDpy = EGL_NO_DISPLAY;
    gWebEGLCtx = EGL_NO_CONTEXT;
    if (gWebXDpy) { XCloseDisplay(gWebXDpy); gWebXDpy = NULL; }
    gWebUseEGL = NO;
    gWebUseExternalOES = NO;
    gWebEGLVisible = NO;
    return NO;
}

static void puntaWebSetEGLWindowVisible(BOOL visible)
{
    if (!gWebXDpy || gWebEGLWin == None) {
        gWebEGLVisible = NO;
        return;
    }
    if (visible && !gWebEGLVisible) {
        XMapWindow(gWebXDpy, gWebEGLWin);
        XFlush(gWebXDpy);
        gWebEGLVisible = YES;
    } else if (!visible && gWebEGLVisible) {
        XUnmapWindow(gWebXDpy, gWebEGLWin);
        XFlush(gWebXDpy);
        gWebEGLVisible = NO;
    }
}

static void puntaWebDestroyEGLSurface(void)
{
    if (gWebEGLDpy != EGL_NO_DISPLAY && gWebEGLSurf != EGL_NO_SURFACE) {
        eglMakeCurrent(gWebEGLDpy, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
        eglDestroySurface(gWebEGLDpy, gWebEGLSurf);
        gWebEGLSurf = EGL_NO_SURFACE;
    }
    if (gWebXDpy && gWebEGLWin != None) {
        XDestroyWindow(gWebXDpy, gWebEGLWin);
        gWebEGLWin = None;
    }
    if (gWebXDpy && gWebEGLCmap != None) {
        XFreeColormap(gWebXDpy, gWebEGLCmap);
        gWebEGLCmap = None;
    }
    if (gWebXDpy) XFlush(gWebXDpy);
    gWebEGLParent = None;
    gWebEGLVisible = NO;
    gWebEGLW = 0;
    gWebEGLH = 0;
}

static void puntaWebSyncEGLSurface(NSWindow *nsWin, int x, int y, int w, int h)
{
    if (!gWebUseEGL || !gWebXDpy || !nsWin || w < 32 || h < 32) return;
    Window parent = puntaWebResolveX11Window(gWebXDpy, nsWin);
    if (parent == None) return;

    if (gWebEGLWin == None || gWebEGLParent != parent || !puntaWebIsValidX11Window(gWebXDpy, gWebEGLWin)) {
        puntaWebDestroyEGLSurface();

        /* EGLConfig ile birebir eşleşen X11 Visual + Depth + Colormap ile alt pencere oluştur */
        EGLint vid = 0;
        Visual *vis = CopyFromParent;
        int depth = CopyFromParent;
        unsigned long mask = CWBackPixmap | CWBorderPixel | CWBitGravity;
        XSetWindowAttributes swa;
        memset(&swa, 0, sizeof(swa));
        swa.background_pixmap = None;
        swa.border_pixel = 0;
        swa.bit_gravity = NorthWestGravity;

        XVisualInfo *vi = NULL;
        if (eglGetConfigAttrib(gWebEGLDpy, gWebEGLCfg, EGL_NATIVE_VISUAL_ID, &vid) && vid != 0) {
            XVisualInfo tmpl;
            memset(&tmpl, 0, sizeof(tmpl));
            tmpl.visualid = (VisualID)vid;
            int nvis = 0;
            vi = XGetVisualInfo(gWebXDpy, VisualIDMask, &tmpl, &nvis);
            if (vi && nvis > 0) {
                vis = vi->visual;
                depth = vi->depth;
                gWebEGLCmap = XCreateColormap(gWebXDpy, parent, vis, AllocNone);
                if (gWebEGLCmap != None) {
                    swa.colormap = gWebEGLCmap;
                    mask |= CWColormap;
                }
            }
        }

        gWebX11ErrFlag = 0;
        XErrorHandler prev = XSetErrorHandler(puntaWebX11ErrHandler);
        gWebEGLWin = XCreateWindow(gWebXDpy, parent, x, y, (unsigned int)w, (unsigned int)h,
                                   0, depth, InputOutput, vis, mask, &swa);
        XSync(gWebXDpy, False);
        XSetErrorHandler(prev);
        if (vi) XFree(vi);

        if (gWebEGLWin == None || gWebX11ErrFlag != 0) {
            puntaLog(@"PuntaWeb", @"EGL XCreateWindow failed (errFlag=%d)", gWebX11ErrFlag);
            puntaWebDestroyEGLSurface();
            return;
        }
        /* Boş girdi maskesi: tüm fare/klavye/sağ-tık olayları doğrudan GNUstep PuntaWebView'a geçer */
        XShapeCombineRectangles(gWebXDpy, gWebEGLWin, ShapeInput, 0, 0, NULL, 0, ShapeSet, Unsorted);
        XFlush(gWebXDpy);
        gWebEGLParent = parent;
        gWebEGLVisible = NO;
        gWebEGLSurf = eglCreateWindowSurface(gWebEGLDpy, gWebEGLCfg, (EGLNativeWindowType)gWebEGLWin, NULL);
        if (gWebEGLSurf == EGL_NO_SURFACE) {
            puntaLog(@"PuntaWeb", @"eglCreateWindowSurface failed err=0x%x", (unsigned)eglGetError());
            puntaWebDestroyEGLSurface();
            return;
        }
        if (!eglMakeCurrent(gWebEGLDpy, gWebEGLSurf, gWebEGLSurf, gWebEGLCtx) || !puntaWebInitGLResources()) {
            puntaLog(@"PuntaWeb", @"EGL surface context/resources init failed err=0x%x", (unsigned)eglGetError());
            puntaWebDestroyEGLSurface();
            return;
        }
        eglSwapInterval(gWebEGLDpy, 0);
        gWebEGLX = x; gWebEGLY = y; gWebEGLW = w; gWebEGLH = h;
    } else {
        if (gWebEGLSurf != EGL_NO_SURFACE && (gWebEGLProg == 0 || gWebEGLTex == 0)) {
            if (!eglMakeCurrent(gWebEGLDpy, gWebEGLSurf, gWebEGLSurf, gWebEGLCtx) || !puntaWebInitGLResources()) {
                puntaLog(@"PuntaWeb", @"EGL GL resource recovery failed; destroying surface");
                puntaWebDestroyEGLSurface();
                return;
            }
        }
        if (x != gWebEGLX || y != gWebEGLY || w != gWebEGLW || h != gWebEGLH) {
            XMoveResizeWindow(gWebXDpy, gWebEGLWin, x, y, (unsigned int)w, (unsigned int)h);
            XFlush(gWebXDpy);
            gWebEGLX = x; gWebEGLY = y; gWebEGLW = w; gWebEGLH = h;
        }
    }
}

static BOOL puntaWebRenderEGLImage(struct wpe_fdo_egl_exported_image *img)
{
    if (!gWebUseEGL || !img || gWebEGLSurf == EGL_NO_SURFACE || gWebEGLProg == 0 || !gGLImageTargetTex2D) return NO;
    EGLImageKHR eglImg = wpe_fdo_egl_exported_image_get_egl_image(img);
    if (!eglImg) return NO;
    if (!eglMakeCurrent(gWebEGLDpy, gWebEGLSurf, gWebEGLSurf, gWebEGLCtx)) {
        puntaLog(@"PuntaWeb", @"EGL render makeCurrent failed err=0x%x; hiding surface", (unsigned)eglGetError());
        puntaWebDestroyEGLSurface();
        return NO;
    }
    puntaWebSetEGLWindowVisible(YES);

    static const GLfloat kVerts[8] = { -1.0f, -1.0f,  1.0f, -1.0f, -1.0f,  1.0f,  1.0f,  1.0f };
    static const GLfloat kUVs[8]   = {  0.0f,  1.0f,  1.0f,  1.0f,  0.0f,  0.0f,  1.0f,  0.0f };
    GLenum texTarget = gWebUseExternalOES ? GL_TEXTURE_EXTERNAL_OES : GL_TEXTURE_2D;

    while (glGetError() != GL_NO_ERROR) {}
    uint32_t iw = wpe_fdo_egl_exported_image_get_width(img);
    uint32_t ih = wpe_fdo_egl_exported_image_get_height(img);
    int drawW = (iw > 0) ? (int)iw : gWebEGLW;
    int drawH = (ih > 0) ? (int)ih : gWebEGLH;
    if (drawW != gWebEGLW || drawH != gWebEGLH) {
        glViewport(0, 0, gWebEGLW, gWebEGLH);
        glClearColor(1.0f, 1.0f, 1.0f, 1.0f);
        glClear(GL_COLOR_BUFFER_BIT);
    }
    glViewport(0, gWebEGLH - drawH, drawW, drawH);
    glUseProgram(gWebEGLProg);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(texTarget, gWebEGLTex);
    gGLImageTargetTex2D(texTarget, eglImg);
    GLenum texErr = glGetError();
    if (texErr != GL_NO_ERROR) {
        glBindTexture(texTarget, 0);
        puntaLog(@"PuntaWeb", @"glEGLImageTargetTexture2DOES failed glErr=0x%x; resetting EGL surface", (unsigned)texErr);
        puntaWebDestroyEGLSurface();
        return NO;
    }
    glUniform1i(gWebEGLUnifTex, 0);
    glEnableVertexAttribArray((GLuint)gWebEGLAttrPos);
    glVertexAttribPointer((GLuint)gWebEGLAttrPos, 2, GL_FLOAT, GL_FALSE, 0, kVerts);
    glEnableVertexAttribArray((GLuint)gWebEGLAttrUV);
    glVertexAttribPointer((GLuint)gWebEGLAttrUV, 2, GL_FLOAT, GL_FALSE, 0, kUVs);
    glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
    GLenum drawErr = glGetError();
    glBindTexture(texTarget, 0);
    if (drawErr != GL_NO_ERROR) {
        puntaLog(@"PuntaWeb", @"glDrawArrays failed glErr=0x%x; resetting EGL surface", (unsigned)drawErr);
        puntaWebDestroyEGLSurface();
        return NO;
    }
    if (!eglSwapBuffers(gWebEGLDpy, gWebEGLSurf)) {
        puntaLog(@"PuntaWeb", @"eglSwapBuffers failed err=0x%x; resetting EGL surface", (unsigned)eglGetError());
        puntaWebDestroyEGLSurface();
        return NO;
    }
    gWebEGLConsecErrors = 0;
    return YES;
}

#define TOOLBAR_HEIGHT  36.0
#define BMBAR_HEIGHT    24.0
#define TABBAR_HEIGHT   26.0
#define FINDBAR_HEIGHT  28.0
#define HEADER_HEIGHT   (TOOLBAR_HEIGHT + BMBAR_HEIGHT + TABBAR_HEIGHT)
#define HOME_URL        @"https://duckduckgo.com"

static NSString *puntaWebHomeURL(void)
{
    NSString *h = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWebHomePage"];
    return (h && [h length] > 0) ? h : HOME_URL;
}

static NSString *puntaWebDownloadDir(void)
{
    NSString *d = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWebDownloadDir"];
    if (!d || [d length] == 0) {
        d = [NSHomeDirectory() stringByAppendingPathComponent: @"Downloads"];
    }
    [[NSFileManager defaultManager] createDirectoryAtPath: d
                              withIntermediateDirectories: YES
                                               attributes: nil
                                                    error: NULL];
    return d;
}

static NSString *puntaWebPrefsDir(void)
{
    return puntaUserLibraryDir(@"Preferences");
}

static NSString *puntaWebStorageDir(void)
{
    return puntaUserLibraryDir(@"Preferences/PuntaWebData");
}

static NSString *puntaWebCacheDir(void)
{
    return puntaUserLibraryDir(@"Caches/PuntaWeb");
}

/* Paylaşılan kalıcı & gizli ağ oturumları */
static WebKitNetworkSession *gSharedNetSession    = NULL;
static WebKitNetworkSession *gEphemeralNetSession = NULL;
static NSMutableArray       *gDownloads           = nil;

/* ============================================================================
 * PuntaWebView: Her Sekmenin Kendi WPE WebKit SHM Görünümü
 * ============================================================================ */
@class PuntaWebView;

@protocol PuntaWebViewDelegate
- (void) webViewDidUpdate: (PuntaWebView *)wv;
- (void) webView: (PuntaWebView *)wv openNewTabWithURL: (NSString *)url;
- (void) webViewDownloadStatus: (NSString *)statusText;
- (void) webViewDownloadStarted;
- (void) webViewDownloadsUpdated;
- (void) webView: (PuntaWebView *)wv didUpdateFindMatches: (int)count;
- (void) webView: (PuntaWebView *)wv didReceiveConsoleLog: (NSString *)msg;
- (void) webView: (PuntaWebView *)wv didFinishSourceHTML: (NSString *)html action: (NSString *)act;
- (void) webViewShortcutAction: (NSString *)actName arg: (NSInteger)arg;
- (void) webViewDidEncounterPersistentEGLFailure;
- (void) webView: (PuntaWebView *)wv didChangeFullscreen: (BOOL)fs;
@end

typedef struct {
    PuntaWebView *view;
    struct wpe_view_backend_exportable_fdo *exportable;
    BOOL usesEGLExportable;
} PuntaWpeBridge;

static void punta_wpe_bridge_destroy(gpointer data)
{
    PuntaWpeBridge *br = (PuntaWpeBridge *)data;
    if (!br) return;
    br->view = nil;
    if (br->exportable) {
        wpe_view_backend_exportable_fdo_destroy(br->exportable);
        br->exportable = NULL;
    }
    free(br);
}

@interface PuntaWebView : NSView
{
    PuntaWpeBridge *wpeBridge;
    struct wpe_view_backend_exportable_fdo *exportable;
    struct wpe_view_backend *wpeBackend;
    WebKitWebView *webView;
    NSBitmapImageRep *frameRep;
    unsigned char *pixelBuf;
    struct wpe_fdo_egl_exported_image *curEGLImg;
    BOOL usesEGLExportable;
    BOOL lastFrameWasShm;
    int bufW;
    int bufH;
    int lastDispatchedW;
    int lastDispatchedH;
    int pendingSizeW;
    int pendingSizeH;
    NSTimeInterval lastSizeDispatchTime;
    BOOL tabActive;
    BOOL frameCompletePending;
    BOOL domFullscreenActive;
    BOOL cssFullscreenActive;
    BOOL pendingFullscreenEnter;
    uint64_t fullscreenGen;
    NSTimer *framePacingTimer;
    BOOL isShutDown;
    BOOL isSleeping;
    NSString *sleepingURI;
    NSTimeInterval lastActiveTime;
    NSTimeInterval lastFrameTime;
    id delegate;
    NSString *currentTitle;
    NSString *currentURI;
    double loadProgress;
    BOOL isPrivate;
    BOOL hasTLSError;
    int curCursorKind; /* 0:arrow, 1:hand, 2:ibeam */
    BOOL mouseInside;
    GCancellable *cursorCancellable;
    uint64_t cursorQuerySeq;
    BOOL btn1Down;
    NSString *hoverLinkURI;
    NSString *hoverImageURI;
    NSString *hoverMediaURI;
    NSString *ctxLinkURI;
    NSString *ctxImageURI;
    NSString *ctxMediaURI;
    NSTrackingRectTag trackTag;
    NSTimeInterval lastCursorCheck;
    NSTimeInterval lastDragSel;
    int dragStartX;
    int dragStartY;
    BOOL didDragSelect;
}
- (id) initWithFrame: (NSRect)frame ephemeral: (BOOL)priv;
- (void) setDelegate: (id)del;
- (void) setTabActive: (BOOL)active;
- (void) _dispatchFrameComplete;
- (void) flushPendingFrame;
- (void) suspendToSleep;
- (BOOL) isSleeping;
- (NSTimeInterval) lastActiveTime;
- (void) handleWebProcessTerminated: (WebKitWebProcessTerminationReason)reason;
- (void) shutdown;
- (BOOL) isPrivate;
- (BOOL) hasTLSError;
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
- (void) applySettingsToWebView;
- (void) zoomReset;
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
- (NSString *) currentTitle;
- (NSString *) currentURI;
- (double) loadProgress;
- (void) updateFrameFromShm: (struct wpe_fdo_shm_exported_buffer *)buffer;
- (void) updateFrameFromEGLImage: (struct wpe_fdo_egl_exported_image *)img;
- (void) redrawCurrentEGLImage;
- (void) notifyURIChanged;
- (void) notifyTitleChanged;
- (void) notifyProgressChanged;
- (void) _queueFullscreenChange: (BOOL)enable;
- (void) _invalidatePendingFullscreen;
- (void) _applyDeferredFullscreen: (NSDictionary *)info;
- (void) notifyFullscreenChanged: (BOOL)fs;
- (void) exitDOMFullscreen;
- (void) applyCSSFullscreen: (BOOL)fs;
- (void) requestNewTabWithURI: (const char *)uri;
- (void) updateCursorKind: (int)kind linkURI: (const char *)uri imageURI: (const char *)imgUri mediaURI: (const char *)medUri;
- (BOOL) isShutDown;
- (void) _showNativeContextMenuWithEvent: (NSEvent *)ev;
@end

/* WPE / WebKit C Geri Çağrıları */
static void on_export_fdo_egl_image(void *data, struct wpe_fdo_egl_exported_image *image)
{
    PuntaWpeBridge *br = (PuntaWpeBridge *)data;
    if (!br) return;
    if (!br->view) {
        if (br->exportable && image) {
            wpe_view_backend_exportable_fdo_egl_dispatch_release_exported_image(br->exportable, image);
        }
        return;
    }
    [br->view updateFrameFromEGLImage: image];
}

static void on_export_shm_buffer(void *data, struct wpe_fdo_shm_exported_buffer *buffer)
{
    PuntaWpeBridge *br = (PuntaWpeBridge *)data;
    if (!br) return;
    if (!br->view) {
        if (br->exportable && buffer) {
            if (br->usesEGLExportable) {
                wpe_view_backend_exportable_fdo_egl_dispatch_release_shm_exported_buffer(br->exportable, buffer);
            } else {
                wpe_view_backend_exportable_fdo_dispatch_release_shm_exported_buffer(br->exportable, buffer);
            }
        }
        return;
    }
    [br->view updateFrameFromShm: buffer];
}

static void on_uri_changed(GObject *obj, GParamSpec *pspec, gpointer user_data)
{
    (void)obj; (void)pspec;
    [(PuntaWebView *)user_data notifyURIChanged];
}

static void on_title_changed(GObject *obj, GParamSpec *pspec, gpointer user_data)
{
    (void)obj; (void)pspec;
    [(PuntaWebView *)user_data notifyTitleChanged];
}

static void on_progress_changed(GObject *obj, GParamSpec *pspec, gpointer user_data)
{
    (void)obj; (void)pspec;
    [(PuntaWebView *)user_data notifyProgressChanged];
}

static WebKitWebView *on_create_web_view(WebKitWebView *wv, WebKitNavigationAction *action, gpointer user_data)
{
    (void)wv;
    WebKitURIRequest *req = webkit_navigation_action_get_request(action);
    if (req) {
        const char *uri = webkit_uri_request_get_uri(req);
        if (uri) {
            [(PuntaWebView *)user_data requestNewTabWithURI: uri];
        }
    }
    return NULL;
}

static void on_mouse_target_changed(WebKitWebView *wv,
                                    WebKitHitTestResult *hit,
                                    guint modifiers,
                                    gpointer user_data)
{
    (void)wv; (void)modifiers;
    int kind = 0;
    const char *link = NULL;
    const char *img  = NULL;
    const char *med  = NULL;
    if (hit) {
        if (webkit_hit_test_result_context_is_link(hit)) {
            kind = 1;
            link = webkit_hit_test_result_get_link_uri(hit);
        } else if (webkit_hit_test_result_context_is_editable(hit) ||
                   webkit_hit_test_result_context_is_selection(hit)) {
            kind = 2;
        }
        if (webkit_hit_test_result_context_is_image(hit)) {
            img = webkit_hit_test_result_get_image_uri(hit);
        }
        if (webkit_hit_test_result_context_is_media(hit)) {
            med = webkit_hit_test_result_get_media_uri(hit);
        }
    }
    [(PuntaWebView *)user_data updateCursorKind: kind linkURI: link imageURI: img mediaURI: med];
}

/* İndirme Yöneticisi C Geri Çağrıları */
static id gDownloadDelegate = nil;
static id gWebMainController = nil;
static BOOL gForceAskSaveDestination = NO;

static NSMutableDictionary *findDownloadEntry(WebKitDownload *dl)
{
    if (!gDownloads) return nil;
    NSValue *ptrVal = [NSValue valueWithPointer: dl];
    NSUInteger i;
    for (i = 0; i < [gDownloads count]; i++) {
        NSMutableDictionary *d = [gDownloads objectAtIndex: i];
        if ([[d objectForKey: @"ptr"] isEqual: ptrVal]) return d;
    }
    return nil;
}

static gboolean on_decide_destination(WebKitDownload *download,
                                      const gchar *suggested_filename,
                                      gpointer user_data)
{
    (void)user_data;
    NSString *dlDir = puntaWebDownloadDir();
    NSString *fname = (suggested_filename && strlen(suggested_filename) > 0)
        ? [NSString stringWithUTF8String: suggested_filename]
        : @"download.bin";

    NSString *destPath = [dlDir stringByAppendingPathComponent: fname];
    BOOL askSave = gForceAskSaveDestination || [[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaWebAskDownload"];
    gForceAskSaveDestination = NO;
    if (askSave) {
        NSSavePanel *sp = [NSSavePanel savePanel];
        [sp setDirectory: dlDir];
        if ([sp runModalForDirectory: dlDir file: fname] == NSOKButton && [sp filename]) {
            destPath = [sp filename];
        } else {
            webkit_download_cancel(download);
            return TRUE;
        }
    }
    webkit_download_set_destination(download, [destPath UTF8String]);

    NSMutableDictionary *entry = findDownloadEntry(download);
    if (entry) {
        [entry setObject: [destPath lastPathComponent] forKey: @"filename"];
        [entry setObject: destPath forKey: @"path"];
        [entry setObject: @"Downloading" forKey: @"status"];
    }
    if (gDownloadDelegate) {
        NSString *msg = [NSString stringWithFormat: PUNTAL(@"DownloadingToFmt", @"Downloading: %@ -> %@"), [destPath lastPathComponent], dlDir];
        [gDownloadDelegate webViewDownloadStatus: msg];
        [gDownloadDelegate webViewDownloadsUpdated];
    }
    return TRUE;
}

static void on_download_progress(GObject *obj, GParamSpec *pspec, gpointer user_data)
{
    (void)pspec; (void)user_data;
    WebKitDownload *dl = WEBKIT_DOWNLOAD(obj);
    NSMutableDictionary *entry = findDownloadEntry(dl);
    if (entry) {
        double p = webkit_download_get_estimated_progress(dl);
        [entry setObject: [NSNumber numberWithDouble: p] forKey: @"progress"];
        if (gDownloadDelegate) [gDownloadDelegate webViewDownloadsUpdated];
    }
}

static void on_download_failed(WebKitDownload *download, GError *error, gpointer user_data)
{
    (void)user_data;
    NSMutableDictionary *entry = findDownloadEntry(download);
    if (entry) {
        NSString *curSt = [entry objectForKey: @"status"];
        if (![curSt isEqualToString: @"Paused"] && ![curSt isEqualToString: @"Cancelled"]) {
            NSString *err = (error && error->message) ? [NSString stringWithUTF8String: error->message] : @"Failed";
            [entry setObject: [NSString stringWithFormat: @"Failed: %@", err] forKey: @"status"];
        }
        if (gDownloadDelegate) [gDownloadDelegate webViewDownloadsUpdated];
    }
}

static void on_download_finished(WebKitDownload *download, gpointer user_data)
{
    (void)user_data;
    const gchar *dest = webkit_download_get_destination(download);
    NSString *fname = dest ? [[NSString stringWithUTF8String: dest] lastPathComponent] : @"dosya";
    NSMutableDictionary *entry = findDownloadEntry(download);
    if (entry) {
        NSString *curSt = [entry objectForKey: @"status"];
        if (![curSt hasPrefix: @"Failed"] && ![curSt isEqualToString: @"Paused"] && ![curSt isEqualToString: @"Cancelled"]) {
            [entry setObject: [NSNumber numberWithDouble: 1.0] forKey: @"progress"];
            [entry setObject: @"Completed" forKey: @"status"];
        }
    }
    if (gDownloadDelegate) {
        NSString *msg = [NSString stringWithFormat: PUNTAL(@"DownloadedToFmt", @"Downloaded: %@"), fname];
        [gDownloadDelegate webViewDownloadStatus: msg];
        [gDownloadDelegate webViewDownloadsUpdated];
    }
}

static void on_download_started(WebKitNetworkSession *session,
                                WebKitDownload *download,
                                gpointer user_data)
{
    (void)session; (void)user_data;
    if (!gDownloads) gDownloads = [[NSMutableArray alloc] init];
    WebKitURIRequest *req = webkit_download_get_request(download);
    const gchar *uriC = req ? webkit_uri_request_get_uri(req) : NULL;
    NSString *urlStr = uriC ? [NSString stringWithUTF8String: uriC] : @"";
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithObjectsAndKeys:
        [NSValue valueWithPointer: download], @"ptr",
        @"download", @"filename",
        @"", @"path",
        urlStr, @"url",
        [NSNumber numberWithDouble: 0.0], @"progress",
        @"Starting", @"status",
        nil];
    [gDownloads insertObject: entry atIndex: 0];
    g_object_ref(download);
    g_signal_connect(download, "decide-destination",          G_CALLBACK(on_decide_destination), NULL);
    g_signal_connect(download, "notify::estimated-progress",  G_CALLBACK(on_download_progress),  NULL);
    g_signal_connect(download, "failed",                      G_CALLBACK(on_download_failed),    NULL);
    g_signal_connect(download, "finished",                    G_CALLBACK(on_download_finished),  NULL);
    if (gDownloadDelegate) [gDownloadDelegate webViewDownloadStarted];
}

static gboolean on_script_dialog(WebKitWebView *wv,
                                 WebKitScriptDialog *dialog,
                                 gpointer user_data)
{
    (void)wv; (void)user_data;
    WebKitScriptDialogType dtype = webkit_script_dialog_get_dialog_type(dialog);
    const gchar *msgC = webkit_script_dialog_get_message(dialog);
    NSString *msg = msgC ? [NSString stringWithUTF8String: msgC] : @"";

    if (dtype == WEBKIT_SCRIPT_DIALOG_PROMPT) {
        const gchar *defC = webkit_script_dialog_prompt_get_default_text(dialog);
        NSTextField *tf = [[[NSTextField alloc] initWithFrame: NSMakeRect(0, 0, 280, 24)] autorelease];
        if (defC) [tf setStringValue: [NSString stringWithUTF8String: defC]];
        if (puntaRunModalAccessoryDialog(@"Web", msg, @"OK", @"Cancel", tf)) {
            webkit_script_dialog_prompt_set_text(dialog, [[tf stringValue] UTF8String]);
        }
        return TRUE;
    }

    NSAlert *al = [[[NSAlert alloc] init] autorelease];
    [al setMessageText: @"Web"];
    [al setInformativeText: msg];

    if (dtype == WEBKIT_SCRIPT_DIALOG_ALERT) {
        [al addButtonWithTitle: @"OK"];
        [al runModal];
    } else if (dtype == WEBKIT_SCRIPT_DIALOG_CONFIRM ||
               dtype == WEBKIT_SCRIPT_DIALOG_BEFORE_UNLOAD_CONFIRM) {
        [al addButtonWithTitle: @"OK"];
        [al addButtonWithTitle: @"Cancel"];
        NSInteger res = [al runModal];
        webkit_script_dialog_confirm_set_confirmed(dialog, (res == NSAlertFirstButtonReturn));
    }
    return TRUE;
}

static gboolean on_tls_error(WebKitWebView *wv,
                             const gchar *failing_uri,
                             GTlsCertificate *certificate,
                             GTlsCertificateFlags errors,
                             gpointer user_data)
{
    (void)errors;
    PuntaWebView *view = (PuntaWebView *)user_data;
    NSString *uriStr = failing_uri ? [NSString stringWithUTF8String: failing_uri] : @"";
    NSURL *u = [NSURL URLWithString: uriStr];
    NSString *host = [u host] ? [u host] : uriStr;

    NSAlert *al = [[[NSAlert alloc] init] autorelease];
    [al setMessageText: PUNTAL(@"Security Warning — Invalid Certificate", @"Security Warning — Invalid Certificate")];
    [al setInformativeText: [NSString stringWithFormat:
        @"The certificate for \"%@\" is not trusted or has expired.", host]];
    [al addButtonWithTitle: @"Go Back"];
    [al addButtonWithTitle: @"Continue Anyway"];
    if ([al runModal] == NSAlertSecondButtonReturn && certificate && host) {
        webkit_network_session_allow_tls_certificate_for_host(
            webkit_web_view_get_network_session(wv), certificate, [host UTF8String]);
        webkit_web_view_load_uri(wv, [uriStr UTF8String]);
        return TRUE;
    }
    (void)view;
    return TRUE;
}

static void on_find_counted(WebKitFindController *fc, guint match_count, gpointer user_data)
{
    (void)fc;
    PuntaWebView *view = (PuntaWebView *)user_data;
    if (view) [view notifyFindMatches: (int)match_count];
}

static void on_find_failed(WebKitFindController *fc, gpointer user_data)
{
    (void)fc;
    PuntaWebView *view = (PuntaWebView *)user_data;
    if (view) [view notifyFindMatches: 0];
}

static void puntaApplyCookiePolicy(WebKitNetworkSession *sess)
{
    if (!sess) return;
    WebKitCookieManager *cm = webkit_network_session_get_cookie_manager(sess);
    if (!cm) return;
    NSInteger pol = [[NSUserDefaults standardUserDefaults] integerForKey: @"PuntaWebCookiePolicy"];
    WebKitCookieAcceptPolicy wkPol = WEBKIT_COOKIE_POLICY_ACCEPT_ALWAYS;
    if (pol == 1) wkPol = WEBKIT_COOKIE_POLICY_ACCEPT_NO_THIRD_PARTY;
    else if (pol == 2) wkPol = WEBKIT_COOKIE_POLICY_ACCEPT_NEVER;
    webkit_cookie_manager_set_accept_policy(cm, wkPol);
}

static unsigned int puntaSystemRAMMB(void)
{
    static unsigned int cachedMB = 0;
    if (cachedMB == 0) {
        long pages = sysconf(_SC_PHYS_PAGES);
        long pageSz = sysconf(_SC_PAGE_SIZE);
        cachedMB = 2048;
        if (pages > 0 && pageSz > 0) {
            unsigned long long bytes = (unsigned long long)pages * (unsigned long long)pageSz;
            cachedMB = (unsigned int)(bytes / (1024ULL * 1024ULL));
            if (cachedMB < 128) cachedMB = 512;
        }
    }
    return cachedMB;
}

static WebKitUserContentManager *gSharedUserContentMgr = NULL;

static void on_fs_script_message(WebKitUserContentManager *mgr, JSCValue *val, gpointer user_data)
{
    (void)mgr; (void)user_data;
    if (!val || !jsc_value_is_string(val) || !gWebMainController) return;
    char *s = jsc_value_to_string(val);
    if (!s) return;
    BOOL enter = (strcmp(s, "enter") == 0);
    g_free(s);
    if ([gWebMainController respondsToSelector: @selector(handleCSSFullscreenMessage:)]) {
        [gWebMainController performSelector: @selector(handleCSSFullscreenMessage:)
                                 withObject: [NSNumber numberWithBool: enter]];
    }
}

static WebKitUserContentManager *getSharedUserContentManager(void)
{
    if (gSharedUserContentMgr == NULL) {
        gSharedUserContentMgr = webkit_user_content_manager_new();
        /* Scroll tabanlı tembel yükleme: ekran dışı görsel ve iframe'leri kaydırdıkça yükle (video/MSE'ye dokunma) */
        static const char *kLazyScript =
            "(function(){"
            "function applyLazy(el){"
            "  if(!el||el.nodeType!==1) return;"
            "  var t=el.tagName;"
            "  if(t==='IMG'){"
            "    if(!el.hasAttribute('loading')) el.setAttribute('loading','lazy');"
            "    if(!el.hasAttribute('decoding')) el.setAttribute('decoding','async');"
            "  } else if(t==='IFRAME'){"
            "    if(!el.hasAttribute('loading')) el.setAttribute('loading','lazy');"
            "  }"
            "}"
            "function scan(r){"
            "  if(!r||!r.querySelectorAll) return;"
            "  var l=r.querySelectorAll('img,iframe');"
            "  for(var i=0;i<l.length;i++) applyLazy(l[i]);"
            "}"
            "document.addEventListener('DOMContentLoaded',function(){scan(document);},{once:true});"
            "var obs=new MutationObserver(function(ms){"
            "  for(var i=0;i<ms.length;i++){"
            "    var a=ms[i].addedNodes;"
            "    for(var j=0;j<a.length;j++){"
            "      var n=a[j];"
            "      if(n&&n.nodeType===1){"
            "        var t=n.tagName;"
            "        if(t==='IMG'||t==='IFRAME') applyLazy(n);"
            "        else if(n.childElementCount>0&&t!=='SVG'&&t!=='PATH'&&t!=='SPAN'&&t!=='STYLE'&&t!=='SCRIPT') scan(n);"
            "      }"
            "    }"
            "  }"
            "});"
            "function start(){if(document.documentElement)obs.observe(document.documentElement,{childList:true,subtree:true});}"
            "if(document.documentElement) start();"
            "else document.addEventListener('readystatechange',start,{once:true});"
            "})();";
        WebKitUserScript *script = webkit_user_script_new(
            kLazyScript,
            WEBKIT_USER_CONTENT_INJECT_ALL_FRAMES,
            WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START,
            NULL, NULL);
        webkit_user_content_manager_add_script(gSharedUserContentMgr, script);
        webkit_user_script_unref(script);

        /* YouTube kodek ve kararlılık ayarı:
         * - Varsayılan: GStreamer 1.26 avdec_h264 (get_buffer/decode_slice_header) hatasından kaçınmak
         *   için H.264 zorlamasını kaldır, VP9'a izin ver (yalnızca yazılımsal ağır AV1'i engelle).
         * - Karşılaştırmalı A/B testi için PUNTA_WEB_FORCE_H264=1 ile H.264 zorlaması açılabilir. */
        const char *kYtCompatScript = g_strcmp0(g_getenv("PUNTA_WEB_FORCE_H264"), "1") == 0
            ? "(function(){"
              "if(!/(^|\\.)youtube\\.com$/i.test(location.hostname)) return;"
              "if(window.MediaSource && MediaSource.isTypeSupported){"
              "  var orig=MediaSource.isTypeSupported.bind(MediaSource);"
              "  MediaSource.isTypeSupported=function(t){"
              "    if(t && /(av01|vp0?9|vp8)/i.test(t)) return false;"
              "    return orig(t);"
              "  };"
              "}"
              "var st=document.createElement('style');"
              "st.textContent='#cinematics,#cinematics-container,.ytp-ambient-mode-canvas{display:none!important;}';"
              "document.addEventListener('DOMContentLoaded',function(){if(document.head)document.head.appendChild(st);},{once:true});"
              "})();"
            : "(function(){"
              "if(!/(^|\\.)youtube\\.com$/i.test(location.hostname)) return;"
              "if(window.MediaSource && MediaSource.isTypeSupported){"
              "  var orig=MediaSource.isTypeSupported.bind(MediaSource);"
              "  MediaSource.isTypeSupported=function(t){"
              "    if(t && /av01/i.test(t)) return false;"
              "    return orig(t);"
              "  };"
              "}"
              "var st=document.createElement('style');"
              "st.textContent='#cinematics,#cinematics-container,.ytp-ambient-mode-canvas{display:none!important;}';"
              "document.addEventListener('DOMContentLoaded',function(){if(document.head)document.head.appendChild(st);},{once:true});"
              "})();";
        WebKitUserScript *ytScript = webkit_user_script_new(
            kYtCompatScript,
            WEBKIT_USER_CONTENT_INJECT_TOP_FRAME,
            WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START,
            NULL, NULL);
        webkit_user_content_manager_add_script(gSharedUserContentMgr, ytScript);
        webkit_user_script_unref(ytScript);

        /* Kesintisiz Tam Ekran Köprüsü: WPE WebKit 2.48'in yerel WebFullScreenManager'ı
         * video katmanını söküp 15 sn beyaz ekranda takılabildiği için requestFullscreen()
         * çağrılarını CSS tam ekran + puntawm _NET_WM_STATE_FULLSCREEN ile sıfır kesintiyle yönet. */
        webkit_user_content_manager_register_script_message_handler(gSharedUserContentMgr, "puntaFullscreen", NULL);
        g_signal_connect(gSharedUserContentMgr, "script-message-received::puntaFullscreen",
                         G_CALLBACK(on_fs_script_message), NULL);
        static const char *kFullscreenBridgeScript =
            "(function(){"
            "if(window.__puntaFSBridge) return; window.__puntaFSBridge=true;"
            "var fsEl=null, ancs=[];"
            "function ensureStyle(){"
            "  if(document.getElementById('__punta_fs_css')) return;"
            "  var st=document.createElement('style'); st.id='__punta_fs_css';"
            "  st.textContent='html.punta-fs-on,html.punta-fs-on body{overflow:hidden!important;background:#000!important;}'"
            "    +'.punta-fs-anc{transform:none!important;filter:none!important;perspective:none!important;contain:none!important;z-index:auto!important;overflow:visible!important;}'"
            "    +'.punta-fs-el{position:fixed!important;top:0!important;left:0!important;right:0!important;bottom:0!important;width:100vw!important;height:100vh!important;max-width:none!important;max-height:none!important;margin:0!important;padding:0!important;z-index:2147483647!important;background:#000!important;}'"
            "    +'.punta-fs-el video{width:100%!important;height:100%!important;max-width:100vw!important;max-height:100vh!important;object-fit:contain!important;}';"
            "  (document.head||document.documentElement).appendChild(st);"
            "}"
            "function postFS(m){try{if(window.webkit&&window.webkit.messageHandlers&&window.webkit.messageHandlers.puntaFullscreen)window.webkit.messageHandlers.puntaFullscreen.postMessage(m);}catch(e){}}"
            "function fireEvents(target){"
            "  try{document.dispatchEvent(new Event('fullscreenchange',{bubbles:true}));}catch(e){}"
            "  try{document.dispatchEvent(new Event('webkitfullscreenchange',{bubbles:true}));}catch(e){}"
            "  if(target){try{target.dispatchEvent(new Event('fullscreenchange',{bubbles:true}));}catch(e){}}"
            "  setTimeout(function(){try{window.dispatchEvent(new Event('resize'));}catch(e){}},30);"
            "}"
            "function enterFS(el){"
            "  if(!el||el.nodeType!==1) return Promise.resolve();"
            "  if(fsEl===el) return Promise.resolve();"
            "  if(fsEl) exitFS(false);"
            "  ensureStyle();"
            "  fsEl=el; ancs=[];"
            "  var p=el.parentElement;"
            "  while(p&&p!==document.documentElement&&p!==document.body){p.classList.add('punta-fs-anc');ancs.push(p);p=p.parentElement;}"
            "  el.classList.add('punta-fs-el');"
            "  document.documentElement.classList.add('punta-fs-on');"
            "  postFS('enter');"
            "  fireEvents(el);"
            "  return Promise.resolve();"
            "}"
            "function exitFS(notifyNative){"
            "  if(!fsEl) return Promise.resolve();"
            "  var prev=fsEl; fsEl=null;"
            "  prev.classList.remove('punta-fs-el');"
            "  for(var i=0;i<ancs.length;i++) ancs[i].classList.remove('punta-fs-anc');"
            "  ancs=[];"
            "  document.documentElement.classList.remove('punta-fs-on');"
            "  if(notifyNative!==false) postFS('exit');"
            "  fireEvents(prev);"
            "  return Promise.resolve();"
            "}"
            "window.__puntaExitFS=function(){exitFS(false);};"
            "try{"
            "  Object.defineProperty(Document.prototype,'fullscreenElement',{configurable:true,get:function(){return fsEl;}});"
            "  Object.defineProperty(Document.prototype,'webkitFullscreenElement',{configurable:true,get:function(){return fsEl;}});"
            "  Object.defineProperty(Document.prototype,'webkitCurrentFullScreenElement',{configurable:true,get:function(){return fsEl;}});"
            "  Object.defineProperty(Document.prototype,'fullscreenEnabled',{configurable:true,get:function(){return true;}});"
            "  Object.defineProperty(Document.prototype,'webkitFullscreenEnabled',{configurable:true,get:function(){return true;}});"
            "  Object.defineProperty(Document.prototype,'webkitIsFullScreen',{configurable:true,get:function(){return !!fsEl;}});"
            "}catch(e){}"
            "Element.prototype.requestFullscreen=function(){return enterFS(this);};"
            "Element.prototype.webkitRequestFullscreen=function(){return enterFS(this);};"
            "Element.prototype.webkitRequestFullScreen=function(){return enterFS(this);};"
            "Document.prototype.exitFullscreen=function(){return exitFS(true);};"
            "Document.prototype.webkitExitFullscreen=function(){return exitFS(true);};"
            "Document.prototype.webkitCancelFullScreen=function(){return exitFS(true);};"
            "})();";
        WebKitUserScript *fsScript = webkit_user_script_new(
            kFullscreenBridgeScript,
            WEBKIT_USER_CONTENT_INJECT_TOP_FRAME,
            WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START,
            NULL, NULL);
        webkit_user_content_manager_add_script(gSharedUserContentMgr, fsScript);
        webkit_user_script_unref(fsScript);

        if (g_strcmp0(g_getenv("PUNTA_WEB_DIAGNOSTICS"), "1") == 0) {
            static const char *kMediaDiagnostics =
                "(function(){"
                "if(!/(^|\\.)youtube\\.com$/i.test(location.hostname)) return;"
                "var events=['playing','waiting','stalled','seeking','seeked','error','emptied','ended'];"
                "function report(e){"
                " var v=e.target;if(!(v instanceof HTMLMediaElement))return;"
                " var ranges=[];for(var i=0;i<v.buffered.length;i++)ranges.push([v.buffered.start(i),v.buffered.end(i)]);"
                " var q=v.getVideoPlaybackQuality?v.getVideoPlaybackQuality():null;"
                " console.log('[PuntaMedia] '+JSON.stringify({event:e.type,time:v.currentTime,"
                "  ready:v.readyState,network:v.networkState,buffered:ranges,"
                "  error:v.error?{code:v.error.code,message:v.error.message}:null,"
                "  frames:q?q.totalVideoFrames:null,dropped:q?q.droppedVideoFrames:null}));"
                "}"
                "events.forEach(function(name){document.addEventListener(name,report,true);});"
                "})();";
            WebKitUserScript *diagScript = webkit_user_script_new(
                kMediaDiagnostics,
                WEBKIT_USER_CONTENT_INJECT_TOP_FRAME,
                WEBKIT_USER_SCRIPT_INJECT_AT_DOCUMENT_START,
                NULL, NULL);
            webkit_user_content_manager_add_script(gSharedUserContentMgr, diagScript);
            webkit_user_script_unref(diagScript);
        }
    }
    return gSharedUserContentMgr;
}

static bool on_wpe_fullscreen(void *data, bool enable)
{
    PuntaWpeBridge *br = (PuntaWpeBridge *)data;
    if (!br || !br->view) return false;
    [br->view _queueFullscreenChange: enable ? YES : NO];
    return true;
}

static void on_web_process_terminated(WebKitWebView *wv, WebKitWebProcessTerminationReason reason, gpointer data)
{
    PuntaWebView *view = (PuntaWebView *)data;
    if (view) [view handleWebProcessTerminated: reason];
}

static WebKitWebContext *gSharedWebContext = NULL;

static WebKitWebContext *getSharedWebContext(void)
{
    if (gSharedWebContext == NULL) {
        unsigned int totalMB = puntaSystemRAMMB();
        BOOL lowRAM = (totalMB <= 1024);
        unsigned int limitMB = 1024;
        if (totalMB >= 8192) {
            limitMB = 2048;
        } else if (totalMB >= 4096) {
            limitMB = 1536;
        } else if (lowRAM) {
            limitMB = 512;
        }

        WebKitMemoryPressureSettings *mps = webkit_memory_pressure_settings_new();
        webkit_memory_pressure_settings_set_memory_limit(mps, limitMB);
        /* Varsayılan strict eşiği 0.50 olduğundan önce onu yükselt; 1080p tam ekran
         * YouTube + VA-API tamponları (900-1200 MB) gereksiz yere strict baskıya girmesin. */
        webkit_memory_pressure_settings_set_strict_threshold(mps, lowRAM ? 0.80 : 0.90);
        webkit_memory_pressure_settings_set_conservative_threshold(mps, lowRAM ? 0.55 : 0.70);
        webkit_memory_pressure_settings_set_kill_threshold(mps, 0.0);
        webkit_memory_pressure_settings_set_poll_interval(mps, lowRAM ? 8.0 : 12.0);

        webkit_network_session_set_memory_pressure_settings(mps);
        gSharedWebContext = WEBKIT_WEB_CONTEXT(g_object_new(
            WEBKIT_TYPE_WEB_CONTEXT,
            "memory-pressure-settings", mps,
            NULL));
        webkit_memory_pressure_settings_free(mps);

        /* Disk HTTP önbelleğini koru, bellek içi gereksiz sayfa şişmesini sınırla */
        webkit_web_context_set_cache_model(gSharedWebContext, WEBKIT_CACHE_MODEL_DOCUMENT_BROWSER);
    }
    return gSharedWebContext;
}

static WebKitNetworkSession *getSharedNetworkSession(void)
{
    if (gSharedNetSession == NULL) {
        getSharedWebContext();
        NSString *dataDir  = puntaWebStorageDir();
        NSString *cacheDir = puntaWebCacheDir();

        gSharedNetSession = webkit_network_session_new([dataDir UTF8String], [cacheDir UTF8String]);
        g_signal_connect(gSharedNetSession, "download-started", G_CALLBACK(on_download_started), NULL);
        puntaApplyCookiePolicy(gSharedNetSession);
    }
    return gSharedNetSession;
}

static WebKitNetworkSession *getEphemeralNetworkSession(void)
{
    if (gEphemeralNetSession == NULL) {
        gEphemeralNetSession = webkit_network_session_new_ephemeral();
        g_signal_connect(gEphemeralNetSession, "download-started", G_CALLBACK(on_download_started), NULL);
    }
    return gEphemeralNetSession;
}

@implementation PuntaWebView

- (id) initWithFrame: (NSRect)frame
{
    return [self initWithFrame: frame ephemeral: NO];
}

- (void) _createWebEngineWithWidth: (int)w height: (int)h
{
    if (w < 200) w = 820;
    if (h < 150) h = 500;

    wpeBridge = (PuntaWpeBridge *)calloc(1, sizeof(PuntaWpeBridge));
    wpeBridge->view = self;
    usesEGLExportable = gWebUseEGL;
    lastFrameWasShm = !gWebUseEGL;
    wpeBridge->usesEGLExportable = usesEGLExportable;
    if (usesEGLExportable) {
        static struct wpe_view_backend_exportable_fdo_egl_client eglClient = {
            .export_egl_image     = NULL,
            .export_fdo_egl_image = on_export_fdo_egl_image,
            .export_shm_buffer    = on_export_shm_buffer,
        };
        exportable = wpe_view_backend_exportable_fdo_egl_create(&eglClient, wpeBridge, w, h);
    } else {
        static struct wpe_view_backend_exportable_fdo_client client = {
            .export_buffer_resource = NULL,
            .export_dmabuf_resource = NULL,
            .export_shm_buffer      = on_export_shm_buffer,
        };
        exportable = wpe_view_backend_exportable_fdo_create(&client, wpeBridge, w, h);
    }
    wpeBridge->exportable = exportable;
    wpeBackend = wpe_view_backend_exportable_fdo_get_view_backend(exportable);

    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    BOOL enJS   = ![ud boolForKey: @"PuntaWebDisableJS"];
    BOOL enStor = ![ud boolForKey: @"PuntaWebDisableStorage"];
    BOOL diagnostics = g_strcmp0(g_getenv("PUNTA_WEB_DIAGNOSTICS"), "1") == 0;
    const char *userAgent = g_getenv("PUNTA_WEB_USER_AGENT");
    if (userAgent == NULL)
        userAgent = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Safari/605.1.15 PuntaWeb/1.0";
    WebKitSettings *settings = webkit_settings_new_with_settings(
        "enable-javascript", enJS,
        "enable-mediasource", YES,
        "enable-media", YES,
        "enable-media-stream", YES,
        "enable-webaudio", YES,
        "enable-webgl", gWebUseEGL ? YES : NO,
        "enable-smooth-scrolling", gWebUseEGL ? YES : NO,
        "enable-html5-local-storage", enStor,
        "enable-html5-database", enStor,
        "enable-fullscreen", TRUE,
        "enable-developer-extras", NO,
        "enable-write-console-messages-to-stdout", diagnostics,
        "user-agent", userAgent,
        NULL);

    /* Transfer ownership of wpeBridge/exportable to WebKitWebViewBackend so WPE destroys it
     * safely only after all pending IPC / SHM buffer callbacks finish. */
    wpe_view_backend_set_fullscreen_handler(wpeBackend, on_wpe_fullscreen, wpeBridge);
    WebKitWebViewBackend *wkBackend = webkit_web_view_backend_new(wpeBackend, punta_wpe_bridge_destroy, wpeBridge);
    WebKitNetworkSession *sess = isPrivate ? getEphemeralNetworkSession() : getSharedNetworkSession();
    WebKitWebContext *ctx = getSharedWebContext();
    WebKitUserContentManager *ucm = getSharedUserContentManager();
    webView = WEBKIT_WEB_VIEW(g_object_new(WEBKIT_TYPE_WEB_VIEW,
                                           "backend", wkBackend,
                                           "web-context", ctx,
                                           "network-session", sess,
                                           "user-content-manager", ucm,
                                           "settings", settings,
                                           NULL));
    g_object_unref(settings);

    g_signal_connect(webView, "notify::uri",                     G_CALLBACK(on_uri_changed),            self);
    g_signal_connect(webView, "notify::title",                   G_CALLBACK(on_title_changed),          self);
    g_signal_connect(webView, "notify::estimated-load-progress", G_CALLBACK(on_progress_changed),       self);
    g_signal_connect(webView, "create",                          G_CALLBACK(on_create_web_view),        self);
    g_signal_connect(webView, "mouse-target-changed",            G_CALLBACK(on_mouse_target_changed),   self);
    g_signal_connect(webView, "script-dialog",                   G_CALLBACK(on_script_dialog),          self);
    g_signal_connect(webView, "load-failed-with-tls-errors",     G_CALLBACK(on_tls_error),              self);
    g_signal_connect(webView, "web-process-terminated",          G_CALLBACK(on_web_process_terminated), self);

    WebKitFindController *fc = webkit_web_view_get_find_controller(webView);
    if (fc) {
        g_signal_connect(fc, "counted-matches",     G_CALLBACK(on_find_counted), self);
        g_signal_connect(fc, "failed-to-find-text", G_CALLBACK(on_find_failed),  self);
    }

    isShutDown = NO;
    isSleeping = NO;
    frameCompletePending = NO;
    domFullscreenActive = NO;
    cssFullscreenActive = NO;
    lastFrameTime = 0.0;
    lastDispatchedW = w;
    lastDispatchedH = h;
    if (tabActive) {
        wpe_view_backend_add_activity_state(wpeBackend,
            wpe_view_activity_state_visible | wpe_view_activity_state_focused | wpe_view_activity_state_in_window);
    } else {
        wpe_view_backend_add_activity_state(wpeBackend, wpe_view_activity_state_in_window);
    }
}

- (id) initWithFrame: (NSRect)frame ephemeral: (BOOL)priv
{
    self = [super initWithFrame: frame];
    if (self) {
        isPrivate = priv;
        ASSIGN(currentTitle, (priv ? @"Private Tab" : @"Yeni Sekme"));
        ASSIGN(currentURI, @"");
        loadProgress = 0.0;
        tabActive = YES;
        lastActiveTime = [NSDate timeIntervalSinceReferenceDate];
        [self _createWebEngineWithWidth: (int)frame.size.width height: (int)frame.size.height];
    }
    return self;
}

- (void) _cancelFramePacingTimer
{
    if (framePacingTimer) {
        [framePacingTimer invalidate];
        framePacingTimer = nil;
    }
}

- (void) _onFramePacingTimer: (NSTimer *)t
{
    (void)t;
    framePacingTimer = nil;
    if (frameCompletePending) {
        [self _dispatchFrameComplete];
    }
}

- (void) _scheduleFrameCompleteAfter: (NSTimeInterval)delay
{
    frameCompletePending = YES;
    if (framePacingTimer) return;
    if (delay < 0.001) delay = 0.001;
    framePacingTimer = [NSTimer scheduledTimerWithTimeInterval: delay
                                                        target: self
                                                      selector: @selector(_onFramePacingTimer:)
                                                      userInfo: nil
                                                       repeats: NO];
    [[NSRunLoop currentRunLoop] addTimer: framePacingTimer forMode: NSEventTrackingRunLoopMode];
}

- (void) _dispatchFrameComplete
{
    [self _cancelFramePacingTimer];
    if (isShutDown || isSleeping || !exportable) {
        frameCompletePending = NO;
        return;
    }
    if (!tabActive) {
        /* Sekme arka plandayken bekleyen kare onayını koru; sekme tekrar etkinleşince gönderilecek */
        return;
    }
    frameCompletePending = NO;
    lastFrameTime = [NSDate timeIntervalSinceReferenceDate];
    wpe_view_backend_exportable_fdo_dispatch_frame_complete(exportable);
}

- (BOOL) isSleeping { return isSleeping; }
- (NSTimeInterval) lastActiveTime { return lastActiveTime; }

- (void) suspendToSleep
{
    if (isShutDown || isSleeping || tabActive) return;
    if (!currentURI || [currentURI length] == 0) return;
    ASSIGN(sleepingURI, currentURI);
    [self shutdown];
    isShutDown = NO;
    isSleeping = YES;
}

- (void) handleWebProcessTerminated: (WebKitWebProcessTerminationReason)reason
{
    if (isShutDown) return;
    NSString *logTarget = @"[private]";
    if (!isPrivate && currentURI && [currentURI length] > 0) {
        NSString *host = [[NSURL URLWithString: currentURI] host];
        logTarget = (host && [host length] > 0) ? host : @"[local]";
    }
    puntaLog(@"PuntaWeb", @"WebProcess terminated: reason=%d host=%@", (int)reason, logTarget);
    [self _invalidatePendingFullscreen];
    if (domFullscreenActive) {
        [self notifyFullscreenChanged: NO];
    }
    if (cssFullscreenActive) {
        [self applyCSSFullscreen: NO];
    }
    if (reason == WEBKIT_WEB_PROCESS_EXCEEDED_MEMORY_LIMIT) {
        ASSIGN(currentTitle, @"Low Memory — Click Reload");
        if (delegate) [delegate webViewDidUpdate: self];
    } else if (reason == WEBKIT_WEB_PROCESS_CRASHED) {
        ASSIGN(currentTitle, @"Page Crashed — Click Reload");
        if (delegate) [delegate webViewDidUpdate: self];
        if (access("/usr/local/bin/punta-web-diag", X_OK) == 0) {
            @try {
                [NSTask launchedTaskWithLaunchPath: @"/usr/local/bin/punta-web-diag"
                                         arguments: [NSArray array]];
            } @catch (NSException *ex) { (void)ex; }
        }
    }
}

- (void) setTabActive: (BOOL)active
{
    if (isShutDown) return;
    tabActive = active;
    if (active) {
        lastActiveTime = [NSDate timeIntervalSinceReferenceDate];
        if (isSleeping) {
            NSRect b = [self bounds];
            [self _createWebEngineWithWidth: (int)b.size.width height: (int)b.size.height];
            if (sleepingURI && [sleepingURI length] > 0) {
                [self loadURLString: sleepingURI];
            }
            return;
        }
    } else {
        lastActiveTime = [NSDate timeIntervalSinceReferenceDate];
    }
    if (wpeBackend) {
        if (active) {
            wpe_view_backend_add_activity_state(wpeBackend,
                wpe_view_activity_state_visible | wpe_view_activity_state_focused | wpe_view_activity_state_in_window);
            if (frameCompletePending) {
                [self _dispatchFrameComplete];
            }
        } else {
            [self _invalidatePendingFullscreen];
            [self _cancelFramePacingTimer];
            wpe_view_backend_remove_activity_state(wpeBackend,
                wpe_view_activity_state_visible | wpe_view_activity_state_focused);
        }
    }
}

- (void) _cancelPendingCursorQuery
{
    cursorQuerySeq++;
    if (cursorCancellable) {
        g_cancellable_cancel(cursorCancellable);
        g_object_unref(cursorCancellable);
        cursorCancellable = NULL;
    }
}

- (void) shutdown
{
    if (isShutDown) return;
    isShutDown = YES;
    tabActive = NO;
    mouseInside = NO;
    frameCompletePending = NO;
    [self _cancelPendingCursorQuery];
    [NSObject cancelPreviousPerformRequestsWithTarget: self];
    /* Detach self from export bridge FIRST so late GLib frames cannot touch a freed view. */
    [self _invalidatePendingFullscreen];
    [self _cancelFramePacingTimer];
    frameCompletePending = NO;
    domFullscreenActive = NO;
    cssFullscreenActive = NO;
    if (curEGLImg && exportable) {
        wpe_view_backend_exportable_fdo_egl_dispatch_release_exported_image(exportable, curEGLImg);
        curEGLImg = NULL;
    }
    if (wpeBridge) {
        wpeBridge->view = nil;
    }
    if (webView) {
        WebKitFindController *fc = webkit_web_view_get_find_controller(webView);
        if (fc) g_signal_handlers_disconnect_by_data(fc, self);
        g_signal_handlers_disconnect_by_data(webView, self);
        webkit_web_view_stop_loading(webView);
        webkit_web_view_terminate_web_process(webView);
        g_object_unref(webView);
        webView = NULL;
        /* Owned by WebKitWebViewBackend via punta_wpe_bridge_destroy */
        exportable = NULL;
        wpeBackend = NULL;
        wpeBridge = NULL;
    } else if (wpeBridge) {
        punta_wpe_bridge_destroy(wpeBridge);
        wpeBridge = NULL;
        exportable = NULL;
        wpeBackend = NULL;
    }
    RELEASE(frameRep);
    frameRep = nil;
    if (pixelBuf) {
        free(pixelBuf);
        pixelBuf = NULL;
    }
    bufW = 0;
    bufH = 0;
}

- (void) dealloc
{
    [self shutdown];
    RELEASE(sleepingURI);
    RELEASE(currentTitle);
    RELEASE(currentURI);
    RELEASE(hoverLinkURI);
    RELEASE(hoverImageURI);
    RELEASE(hoverMediaURI);
    RELEASE(ctxLinkURI);
    RELEASE(ctxImageURI);
    RELEASE(ctxMediaURI);
    [super dealloc];
}

- (void) setDelegate: (id)del { delegate = del; }
- (NSString *) currentTitle   { return currentTitle; }
- (NSString *) currentURI     { return currentURI; }
- (double) loadProgress       { return loadProgress; }

static NSTimeInterval puntaWebMinFrameInterval(void)
{
    static NSTimeInterval cached = 0.0;
    if (cached <= 0.0) {
        const char *fpsEnv = getenv("PUNTA_WEB_FPS");
        int fps = fpsEnv ? atoi(fpsEnv) : 30;
        if (fps < 15) fps = 15;
        if (fps > 60) fps = 60;
        cached = 1.0 / (double)fps;
    }
    return cached;
}

- (void) _requestWpeSizeW: (int)w H: (int)h
{
    if (!wpeBackend || w <= 50 || h <= 50) return;
    if (w == lastDispatchedW && h == lastDispatchedH) {
        pendingSizeW = 0;
        pendingSizeH = 0;
        return;
    }
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if ((now - lastSizeDispatchTime) >= 0.06) {
        lastDispatchedW = w;
        lastDispatchedH = h;
        pendingSizeW = 0;
        pendingSizeH = 0;
        lastSizeDispatchTime = now;
        wpe_view_backend_dispatch_set_size(wpeBackend, (uint32_t)w, (uint32_t)h);
    } else {
        pendingSizeW = w;
        pendingSizeH = h;
    }
}

- (void) flushPendingFrame
{
    if (isShutDown || isSleeping || !tabActive) return;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (wpeBackend && pendingSizeW > 50 && pendingSizeH > 50 &&
        (pendingSizeW != lastDispatchedW || pendingSizeH != lastDispatchedH) &&
        (now - lastSizeDispatchTime) >= 0.05) {
        lastDispatchedW = pendingSizeW;
        lastDispatchedH = pendingSizeH;
        pendingSizeW = 0;
        pendingSizeH = 0;
        lastSizeDispatchTime = now;
        wpe_view_backend_dispatch_set_size(wpeBackend, (uint32_t)lastDispatchedW, (uint32_t)lastDispatchedH);
    }
    if (!frameCompletePending || !exportable) return;
    NSTimeInterval minFrame = gWebUseEGL ? (1.0 / 60.0) : puntaWebMinFrameInterval();
    if ((now - lastFrameTime) >= minFrame) {
        [self _dispatchFrameComplete];
    }
}

- (void) updateFrameFromEGLImage: (struct wpe_fdo_egl_exported_image *)img
{
    if (isShutDown || !exportable) {
        if (exportable && img) {
            wpe_view_backend_exportable_fdo_egl_dispatch_release_exported_image(exportable, img);
        }
        return;
    }
    if (!tabActive) {
        if (img) {
            wpe_view_backend_exportable_fdo_egl_dispatch_release_exported_image(exportable, img);
        }
        frameCompletePending = YES;
        return;
    }
    struct wpe_fdo_egl_exported_image *prev = curEGLImg;
    curEGLImg = img;
    lastFrameWasShm = NO;
    if (gWebUseEGL && gWebEGLSurf == EGL_NO_SURFACE && [self window]) {
        NSRect b = [self bounds];
        NSView *cv = [[self window] contentView];
        NSRect inCv = [self convertRect: b toView: cv];
        int ey = (int)([cv bounds].size.height - NSMaxY(inCv));
        if (ey < 0) ey = (int)HEADER_HEIGHT;
        puntaWebSyncEGLSurface([self window], (int)inCv.origin.x, ey, (int)b.size.width, (int)b.size.height);
    }
    if (curEGLImg) {
        if (!puntaWebRenderEGLImage(curEGLImg)) {
            gWebEGLConsecErrors++;
            puntaWebSetEGLWindowVisible(NO);
            if (gWebEGLConsecErrors >= 5 && !gWebEGLRestarting) {
                puntaLog(@"PuntaWeb", @"Persistent EGL render failure (%d consecutive); restarting in software mode", gWebEGLConsecErrors);
                if (delegate && [delegate respondsToSelector: @selector(webViewDidEncounterPersistentEGLFailure)]) {
                    [delegate webViewDidEncounterPersistentEGLFailure];
                }
            }
        }
    }
    if (prev && prev != curEGLImg) {
        wpe_view_backend_exportable_fdo_egl_dispatch_release_exported_image(exportable, prev);
    }
    NSTimeInterval minFrame = 1.0 / 60.0;
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSTimeInterval elapsed = now - lastFrameTime;
    if (elapsed >= minFrame) {
        [self _cancelFramePacingTimer];
        lastFrameTime = now;
        frameCompletePending = NO;
        wpe_view_backend_exportable_fdo_dispatch_frame_complete(exportable);
    } else {
        [self _scheduleFrameCompleteAfter: (minFrame - elapsed)];
    }
}

- (void) redrawCurrentEGLImage
{
    if (!gWebUseEGL || !tabActive || isShutDown) return;
    if (!lastFrameWasShm && curEGLImg) {
        if (gWebEGLSurf == EGL_NO_SURFACE && [self window]) {
            NSRect b = [self bounds];
            NSView *cv = [[self window] contentView];
            NSRect inCv = [self convertRect: b toView: cv];
            int ey = (int)([cv bounds].size.height - NSMaxY(inCv));
            if (ey < 0) ey = (int)HEADER_HEIGHT;
            puntaWebSyncEGLSurface([self window], (int)inCv.origin.x, ey, (int)b.size.width, (int)b.size.height);
        }
        if (!puntaWebRenderEGLImage(curEGLImg)) {
            puntaWebSetEGLWindowVisible(NO);
            [self setNeedsDisplay: YES];
        }
    } else {
        /* Yeni/uykudan uyanan veya SHM karesi gösteren sekmede eski sekmenin EGL görüntüsünü gizle */
        puntaWebSetEGLWindowVisible(NO);
        [self setNeedsDisplay: YES];
    }
}

- (void) updateFrameFromShm: (struct wpe_fdo_shm_exported_buffer *)buffer
{
    if (isShutDown || !exportable) return;

    if (!tabActive) {
        if (usesEGLExportable) {
            wpe_view_backend_exportable_fdo_egl_dispatch_release_shm_exported_buffer(exportable, buffer);
        } else {
            wpe_view_backend_exportable_fdo_dispatch_release_shm_exported_buffer(exportable, buffer);
        }
        frameCompletePending = YES;
        return;
    }

    if (curEGLImg) {
        wpe_view_backend_exportable_fdo_egl_dispatch_release_exported_image(exportable, curEGLImg);
        curEGLImg = NULL;
    }
    lastFrameWasShm = YES;
    if (gWebUseEGL) {
        puntaWebSetEGLWindowVisible(NO);
    }

    struct wl_shm_buffer *shm = wpe_fdo_shm_exported_buffer_get_shm_buffer(buffer);
    if (shm) {
        wl_shm_buffer_begin_access(shm);

        int w      = wl_shm_buffer_get_width(shm);
        int h      = wl_shm_buffer_get_height(shm);
        int stride = wl_shm_buffer_get_stride(shm);
        const unsigned char *src = (const unsigned char *)wl_shm_buffer_get_data(shm);

        if (w > 0 && h > 0 && stride >= w * 4 && src != NULL) {
            BOOL ready = YES;
            if (w != bufW || h != bufH || pixelBuf == NULL || frameRep == nil) {
                unsigned char *newBuf = (unsigned char *)malloc((size_t)w * (size_t)h * 4);
                NSBitmapImageRep *newRep = nil;
                if (newBuf != NULL) {
                    newRep = [[NSBitmapImageRep alloc]
                        initWithBitmapDataPlanes: &newBuf
                                      pixelsWide: w
                                      pixelsHigh: h
                                   bitsPerSample: 8
                                 samplesPerPixel: 4
                                        hasAlpha: YES
                                        isPlanar: NO
                                  colorSpaceName: NSCalibratedRGBColorSpace
                                     bytesPerRow: w * 4
                                    bitsPerPixel: 32];
                }
                if (newBuf != NULL && newRep != nil) {
                    RELEASE(frameRep);
                    if (pixelBuf) free(pixelBuf);
                    pixelBuf = newBuf;
                    frameRep = newRep;
                    bufW = w;
                    bufH = h;
                } else {
                    if (newBuf) free(newBuf);
                    RELEASE(newRep);
                    ready = NO;
                }
            }

            if (ready && pixelBuf != NULL) {
                int x, y;
                for (y = 0; y < h; y++) {
                    const uint32_t * __restrict__ srow = (const uint32_t *)(src + (y * stride));
                    uint32_t * __restrict__ drow = (uint32_t *)(pixelBuf + (y * w * 4));
                    for (x = 0; x < w; x++) {
                        uint32_t px = srow[x];
                        drow[x] = ((px & 0x000000FFU) << 16) |
                                  (px & 0x0000FF00U) |
                                  ((px & 0x00FF0000U) >> 16) |
                                  0xFF000000U;
                    }
                }
            }
        }

        wl_shm_buffer_end_access(shm);
    }

    if (usesEGLExportable) {
        wpe_view_backend_exportable_fdo_egl_dispatch_release_shm_exported_buffer(exportable, buffer);
    } else {
        wpe_view_backend_exportable_fdo_dispatch_release_shm_exported_buffer(exportable, buffer);
    }
    [self setNeedsDisplay: YES];

    /* wl_shm yazılım bileştirmesini varsayılan 30 FPS'te tut (PUNTA_WEB_FPS ile ayarlanabilir) */
    NSTimeInterval minFrame = puntaWebMinFrameInterval();
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if ((now - lastFrameTime) >= minFrame) {
        lastFrameTime = now;
        frameCompletePending = NO;
        wpe_view_backend_exportable_fdo_dispatch_frame_complete(exportable);
    } else {
        frameCompletePending = YES;
    }
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];
    int cw = (int)b.size.width;
    int ch = (int)b.size.height;
    [self _requestWpeSizeW: cw H: ch];

    if (gWebUseEGL && !lastFrameWasShm && curEGLImg) {
        if (puntaWebRenderEGLImage(curEGLImg)) return;
        puntaWebSetEGLWindowVisible(NO);
    }
    if (frameRep != nil) {
        if (bufW < cw || bufH < ch) {
            [[NSColor whiteColor] set];
            NSRectFill(b);
        }
        NSRect dst = NSMakeRect(0.0, b.size.height - (CGFloat)bufH, (CGFloat)bufW, (CGFloat)bufH);
        [frameRep drawInRect: dst];
    } else {
        [[NSColor whiteColor] set];
        NSRectFill(b);
    }
}

- (void) setFrameSize: (NSSize)newSize
{
    [super setFrameSize: newSize];
    [self _requestWpeSizeW: (int)newSize.width H: (int)newSize.height];
}

- (BOOL) isPrivate   { return isPrivate; }
- (BOOL) hasTLSError { return hasTLSError; }
- (BOOL) isMuted     { return webView ? (BOOL)webkit_web_view_get_is_muted(webView) : NO; }
- (void) setMuted: (BOOL)m { if (webView) webkit_web_view_set_is_muted(webView, m); if (delegate) [delegate webViewDidUpdate: self]; }
- (void) toggleMute  { [self setMuted: ![self isMuted]]; }

- (void) downloadURI: (NSString *)uri
{
    if (!webView || !uri || [uri length] == 0) return;
    webkit_web_view_download_uri(webView, [uri UTF8String]);
}

- (void) loadURLString: (NSString *)urlStr
{
    if (!urlStr || [urlStr length] == 0) return;
    NSString *trimmed = [urlStr stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![trimmed hasPrefix: @"http://"] &&
        ![trimmed hasPrefix: @"https://"] &&
        ![trimmed hasPrefix: @"file://"]) {
        if ([trimmed hasPrefix: @"/"]) {
            trimmed = [@"file://" stringByAppendingString: trimmed];
        } else if ([trimmed rangeOfString: @"."].location != NSNotFound &&
                   [trimmed rangeOfString: @" "].location == NSNotFound) {
            trimmed = [@"https://" stringByAppendingString: trimmed];
        } else {
            NSString *q = [trimmed stringByReplacingOccurrencesOfString: @" " withString: @"+"];
            NSString *eng = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWebSearchEngine"];
            if ([eng isEqualToString: @"Google"]) {
                trimmed = [NSString stringWithFormat: @"https://www.google.com/search?q=%@", q];
            } else if ([eng isEqualToString: @"Wikipedia"]) {
                trimmed = [NSString stringWithFormat: @"https://tr.wikipedia.org/w/index.php?search=%@", q];
            } else if ([eng isEqualToString: @"Bing"]) {
                trimmed = [NSString stringWithFormat: @"https://www.bing.com/search?q=%@", q];
            } else {
                trimmed = [NSString stringWithFormat: @"https://duckduckgo.com/?q=%@", q];
            }
        }
    }
    webkit_web_view_load_uri(webView, [trimmed UTF8String]);
}

- (void) goBack      { if (webView) webkit_web_view_go_back(webView); }
- (void) goForward   { if (webView) webkit_web_view_go_forward(webView); }
- (void) reload      { if (webView) webkit_web_view_reload(webView); }
- (void) stopLoading { if (webView) webkit_web_view_stop_loading(webView); }

- (void) zoomIn
{
    if (!webView) return;
    gdouble z = webkit_web_view_get_zoom_level(webView);
    if (z < 3.0) webkit_web_view_set_zoom_level(webView, z + 0.15);
}

- (void) zoomOut
{
    if (!webView) return;
    gdouble z = webkit_web_view_get_zoom_level(webView);
    if (z > 0.4) webkit_web_view_set_zoom_level(webView, z - 0.15);
}

- (void) applySettingsToWebView
{
    if (!webView) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    WebKitSettings *s = webkit_web_view_get_settings(webView);
    if (s) {
        webkit_settings_set_enable_javascript(s, ![ud boolForKey: @"PuntaWebDisableJS"]);
        BOOL enStor = ![ud boolForKey: @"PuntaWebDisableStorage"];
        webkit_settings_set_enable_html5_local_storage(s, enStor);
        webkit_settings_set_enable_html5_database(s, enStor);
    }
    puntaApplyCookiePolicy(webkit_web_view_get_network_session(webView));
}

- (void) zoomReset
{
    if (webView) webkit_web_view_set_zoom_level(webView, 1.0);
}

- (void) findText: (NSString *)q
{
    if (!webView) return;
    WebKitFindController *fc = webkit_web_view_get_find_controller(webView);
    if (!fc) return;
    if (!q || [q length] == 0) {
        webkit_find_controller_search_finish(fc);
        [self notifyFindMatches: 0];
        return;
    }
    webkit_find_controller_search(fc, [q UTF8String],
        WEBKIT_FIND_OPTIONS_CASE_INSENSITIVE | WEBKIT_FIND_OPTIONS_WRAP_AROUND, 500);
}

- (void) findNext
{
    WebKitFindController *fc = webView ? webkit_web_view_get_find_controller(webView) : NULL;
    if (fc) webkit_find_controller_search_next(fc);
}

- (void) findPrevious
{
    WebKitFindController *fc = webView ? webkit_web_view_get_find_controller(webView) : NULL;
    if (fc) webkit_find_controller_search_previous(fc);
}

- (void) findFinish
{
    WebKitFindController *fc = webView ? webkit_web_view_get_find_controller(webView) : NULL;
    if (fc) webkit_find_controller_search_finish(fc);
}

- (void) notifyFindMatches: (int)count
{
    if (delegate) [delegate webView: self didUpdateFindMatches: count];
}

static void on_js_source_done(GObject *src, GAsyncResult *res, gpointer user_data)
{
    NSArray *ctx = (NSArray *)user_data;
    PuntaWebView *view = [ctx objectAtIndex: 0];
    NSString *act    = [ctx objectAtIndex: 1];
    GError *err = NULL;
    JSCValue *val = webkit_web_view_evaluate_javascript_finish(WEBKIT_WEB_VIEW(src), res, &err);
    NSString *html = @"";
    if (val) {
        char *s = jsc_value_to_string(val);
        if (s) {
            html = [NSString stringWithUTF8String: s];
            g_free(s);
        }
        g_object_unref(val);
    }
    if (err) g_error_free(err);
    if (view && !view->isShutDown && view->delegate) {
        [view->delegate webView: view didFinishSourceHTML: html action: act];
    }
    [ctx release];
}

- (void) requestPageSourceForAction: (NSString *)act
{
    if (!webView) return;
    NSArray *ctx = [[NSArray alloc] initWithObjects: self, (act ? act : @"source"), nil];
    webkit_web_view_evaluate_javascript(webView,
        "document.documentElement ? document.documentElement.outerHTML : ''",
        -1, NULL, NULL, NULL, on_js_source_done, ctx);
}

static void on_js_eval_done(GObject *src, GAsyncResult *res, gpointer user_data)
{
    PuntaWebView *view = (PuntaWebView *)user_data;
    GError *err = NULL;
    JSCValue *val = webkit_web_view_evaluate_javascript_finish(WEBKIT_WEB_VIEW(src), res, &err);
    NSString *outStr = @"undefined";
    if (err) {
        outStr = [NSString stringWithFormat: @"Error: %s", err->message ? err->message : "JS Error"];
        g_error_free(err);
    } else if (val) {
        char *s = jsc_value_to_string(val);
        if (s) {
            outStr = [NSString stringWithUTF8String: s];
            g_free(s);
        }
        g_object_unref(val);
    }
    if (view && !view->isShutDown && view->delegate) {
        [view->delegate webView: view didReceiveConsoleLog: outStr];
    }
    [view release];
}

- (void) evalJavaScript: (NSString *)js
{
    if (!webView || !js || [js length] == 0) return;
    [self retain];
    webkit_web_view_evaluate_javascript(webView, [js UTF8String], -1, NULL, NULL, NULL, on_js_eval_done, self);
}

static void on_js_copy_done(GObject *src, GAsyncResult *res, gpointer user_data)
{
    GError *err = NULL;
    JSCValue *val = webkit_web_view_evaluate_javascript_finish(WEBKIT_WEB_VIEW(src), res, &err);
    if (val) {
        if (jsc_value_is_string(val)) {
            char *s = jsc_value_to_string(val);
            if (s && s[0] != '\0') {
                NSString *ns = [NSString stringWithUTF8String: s];
                if (ns) {
                    NSPasteboard *pb = [NSPasteboard generalPasteboard];
                    [pb declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
                    [pb setString: ns forType: NSStringPboardType];
                }
            }
            g_free(s);
        }
        g_object_unref(val);
    }
    if (err) g_error_free(err);
}

- (void) execEditCommand: (const char *)cmd
{
    if (webView && cmd) {
        webkit_web_view_execute_editing_command(webView, cmd);
    }
}

- (void) copyToPasteboard
{
    if (!webView) return;
    const char *js =
        "(function(){var e=document.activeElement;"
        "if(e&&(e.tagName==='INPUT'||e.tagName==='TEXTAREA')&&typeof e.selectionStart==='number'&&e.selectionEnd>e.selectionStart)"
        "{return e.value.substring(e.selectionStart,e.selectionEnd);}"
        "return window.getSelection().toString();})()";
    webkit_web_view_evaluate_javascript(webView, js, -1, NULL, NULL, NULL, on_js_copy_done, NULL);
    webkit_web_view_execute_editing_command(webView, "Copy");
}

- (void) cutToPasteboard
{
    if (!webView) return;
    [self copyToPasteboard];
    webkit_web_view_execute_editing_command(webView, "Cut");
}

- (void) pasteFromPasteboard
{
    if (!webView) return;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    NSString *str = [pb stringForType: NSStringPboardType];
    if (!str || [str length] == 0) return;

    NSMutableString *esc = [NSMutableString stringWithCapacity: [str length] + 16];
    NSUInteger i;
    for (i = 0; i < [str length]; i++) {
        unichar ch = [str characterAtIndex: i];
        if (ch == '\\') [esc appendString: @"\\\\"];
        else if (ch == '"') [esc appendString: @"\\\""];
        else if (ch == '\n') [esc appendString: @"\\n"];
        else if (ch == '\r') [esc appendString: @"\\r"];
        else if (ch == '\t') [esc appendString: @"\\t"];
        else [esc appendFormat: @"%C", ch];
    }
    NSString *js = [NSString stringWithFormat: @"document.execCommand('insertText', false, \"%@\");", esc];
    webkit_web_view_evaluate_javascript(webView, [js UTF8String], -1, NULL, NULL, NULL, NULL, NULL);
}

- (void) notifyURIChanged
{
    const char *uri = webkit_web_view_get_uri(webView);
    if (uri) {
        ASSIGN(currentURI, [NSString stringWithUTF8String: uri]);
        if (delegate) [delegate webViewDidUpdate: self];
    }
}

- (void) notifyTitleChanged
{
    const char *title = webkit_web_view_get_title(webView);
    if (title && strlen(title) > 0) {
        ASSIGN(currentTitle, [NSString stringWithUTF8String: title]);
        if (delegate) [delegate webViewDidUpdate: self];
    }
}

- (void) notifyProgressChanged
{
    loadProgress = webkit_web_view_get_estimated_load_progress(webView);
    if (delegate) [delegate webViewDidUpdate: self];
}

- (void) _invalidatePendingFullscreen
{
    fullscreenGen++;
    pendingFullscreenEnter = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget: self];
}

- (void) _queueFullscreenChange: (BOOL)enable
{
    if (isShutDown) return;
    if (enable && !tabActive) return;
    fullscreenGen++;
    pendingFullscreenEnter = enable;
    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithBool: enable], @"enable",
        [NSNumber numberWithUnsignedLongLong: fullscreenGen], @"gen",
        nil];
    /* WebKit/WPE geri çağrısı içinden re-entrant çağrı yapmamak için tek sıradan ertele. */
    [self performSelector: @selector(_applyDeferredFullscreen:)
               withObject: info
               afterDelay: 0.0];
}

- (void) _applyDeferredFullscreen: (NSDictionary *)info
{
    if (isShutDown || !info) return;
    uint64_t gen = [[info objectForKey: @"gen"] unsignedLongLongValue];
    if (gen != fullscreenGen) return;
    pendingFullscreenEnter = NO;
    [self notifyFullscreenChanged: [[info objectForKey: @"enable"] boolValue]];
}

- (void) notifyFullscreenChanged: (BOOL)fs
{
    if (fs && !tabActive) return;
    if (domFullscreenActive == fs) return;
    domFullscreenActive = fs;
    if (delegate && [delegate respondsToSelector: @selector(webView:didChangeFullscreen:)]) {
        [delegate webView: self didChangeFullscreen: fs];
    }
    if (wpeBackend && !isShutDown) {
        if (fs) {
            wpe_view_backend_dispatch_did_enter_fullscreen(wpeBackend);
        } else {
            wpe_view_backend_dispatch_did_exit_fullscreen(wpeBackend);
        }
    }
}

- (void) applyCSSFullscreen: (BOOL)fs
{
    if (fs && !tabActive) return;
    if (cssFullscreenActive == fs) return;
    cssFullscreenActive = fs;
    if (delegate && [delegate respondsToSelector: @selector(webView:didChangeFullscreen:)]) {
        [delegate webView: self didChangeFullscreen: fs];
    }
}

- (void) exitDOMFullscreen
{
    [self _invalidatePendingFullscreen];
    if (cssFullscreenActive) {
        cssFullscreenActive = NO;
        if (webView && !isShutDown) {
            webkit_web_view_evaluate_javascript(webView, "if(window.__puntaExitFS)window.__puntaExitFS();", -1, NULL, NULL, NULL, NULL, NULL);
        }
    }
    if (!domFullscreenActive) return;
    domFullscreenActive = NO;
    if (wpeBackend && !isShutDown) {
        wpe_view_backend_dispatch_request_exit_fullscreen(wpeBackend);
        wpe_view_backend_dispatch_did_exit_fullscreen(wpeBackend);
    }
}

- (void) requestNewTabWithURI: (const char *)uri
{
    if (uri && delegate) {
        [delegate webView: self openNewTabWithURL: [NSString stringWithUTF8String: uri]];
    }
}

/* ============================================================================
 * Fare, Tekerlek ve Türkçe/Unicode Klavye Olayları
 * ============================================================================ */
- (BOOL) acceptsFirstResponder { return YES; }

- (int) curCursorKind { return curCursorKind; }
- (BOOL) isMouseInside { return mouseInside; }
- (uint64_t) cursorQuerySeq { return cursorQuerySeq; }

- (NSCursor *) cursorForKind: (int)kind
{
    if (kind == 1) return [NSCursor pointingHandCursor];
    if (kind == 2) return [NSCursor IBeamCursor];
    return [NSCursor arrowCursor];
}

- (void) updateCursorKind: (int)kind linkURI: (const char *)uri imageURI: (const char *)imgUri mediaURI: (const char *)medUri
{
    if (uri && uri[0] != '\0') {
        ASSIGN(hoverLinkURI, [NSString stringWithUTF8String: uri]);
    } else {
        RELEASE(hoverLinkURI);
        hoverLinkURI = nil;
    }
    if (imgUri && imgUri[0] != '\0') {
        ASSIGN(hoverImageURI, [NSString stringWithUTF8String: imgUri]);
    } else {
        RELEASE(hoverImageURI);
        hoverImageURI = nil;
    }
    if (medUri && medUri[0] != '\0') {
        ASSIGN(hoverMediaURI, [NSString stringWithUTF8String: medUri]);
    } else {
        RELEASE(hoverMediaURI);
        hoverMediaURI = nil;
    }
    if (curCursorKind == kind) return;
    curCursorKind = kind;
    [[self cursorForKind: curCursorKind] set];
    [[self window] invalidateCursorRectsForView: self];
}

- (void) resetCursorRects
{
    [self addCursorRect: [self bounds] cursor: [self cursorForKind: curCursorKind]];
    if (trackTag) [self removeTrackingRect: trackTag];
    trackTag = [self addTrackingRect: [self bounds] owner: self userData: NULL assumeInside: NO];
}

- (void) _dispatchPointer: (enum wpe_input_pointer_event_type)type button: (uint32_t)btn state: (uint32_t)state event: (NSEvent *)ev
{
    if (!wpeBackend) return;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    struct wpe_input_pointer_event pev;
    memset(&pev, 0, sizeof(pev));
    pev.type      = type;
    pev.time      = (uint32_t)(g_get_monotonic_time() / 1000);
    pev.x         = (int)pt.x;
    pev.y         = (int)([self bounds].size.height - pt.y);
    pev.button    = btn;
    pev.state     = state;
    pev.modifiers = btn1Down ? wpe_input_pointer_modifier_button1 : 0;
    wpe_view_backend_dispatch_pointer_event(wpeBackend, &pev);
}

- (void) mouseDown: (NSEvent *)ev
{
    [[self window] makeFirstResponder: self];
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    dragStartX = (int)pt.x;
    dragStartY = (int)([self bounds].size.height - pt.y);
    didDragSelect = NO;
    [self _dispatchPointer: wpe_input_pointer_event_type_button button: 1 state: 1 event: ev];
    btn1Down = YES;
}

- (void) _updateSelectionToX: (int)wx y: (int)wy
{
    if (!webView) return;
    NSString *js = [NSString stringWithFormat:
        @"(function(x1,y1,x2,y2){"
        "var r1=document.caretRangeFromPoint(x1,y1),r2=document.caretRangeFromPoint(x2,y2);"
        "if(!r1||!r2)return;"
        "var s=window.getSelection();s.removeAllRanges();"
        "var r=document.createRange();"
        "if(r1.compareBoundaryPoints(Range.START_TO_START,r2)<=0){"
        "r.setStart(r1.startContainer,r1.startOffset);r.setEnd(r2.startContainer,r2.startOffset);"
        "}else{"
        "r.setStart(r2.startContainer,r2.startOffset);r.setEnd(r1.startContainer,r1.startOffset);"
        "}s.addRange(r);})(%d,%d,%d,%d);", dragStartX, dragStartY, wx, wy];
    webkit_web_view_evaluate_javascript(webView, [js UTF8String], -1, NULL, NULL, NULL, NULL, NULL);
}

- (void) mouseUp: (NSEvent *)ev
{
    btn1Down = NO;
    if (didDragSelect) {
        NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
        [self _updateSelectionToX: (int)pt.x y: (int)([self bounds].size.height - pt.y)];
    }
    [self _dispatchPointer: wpe_input_pointer_event_type_button button: 1 state: 0 event: ev];
}

- (void) _copyStringToPasteboard: (NSString *)s
{
    if (!s || [s length] == 0) return;
    NSPasteboard *pb = [NSPasteboard generalPasteboard];
    [pb declareTypes: [NSArray arrayWithObject: NSStringPboardType] owner: nil];
    [pb setString: s forType: NSStringPboardType];
}

- (void) _saveURIAs: (NSString *)uri
{
    if (!webView || !uri || [uri length] == 0) return;
    gForceAskSaveDestination = YES;
    webkit_web_view_download_uri(webView, [uri UTF8String]);
}

- (void) onCtxOpenLinkNewTab: (id)sender
{
    if (ctxLinkURI && delegate) [delegate webView: self openNewTabWithURL: ctxLinkURI];
}

- (void) onCtxCopyLink: (id)sender
{
    [self _copyStringToPasteboard: ctxLinkURI];
}

- (void) onCtxSaveLinkAs: (id)sender
{
    [self _saveURIAs: ctxLinkURI];
}

- (void) onCtxOpenImageNewTab: (id)sender
{
    if (ctxImageURI && delegate) [delegate webView: self openNewTabWithURL: ctxImageURI];
}

- (void) onCtxSaveImageAs: (id)sender
{
    [self _saveURIAs: ctxImageURI];
}

- (void) onCtxCopyImageAddr: (id)sender
{
    [self _copyStringToPasteboard: ctxImageURI];
}

- (void) onCtxOpenMediaNewTab: (id)sender
{
    if (ctxMediaURI && delegate) [delegate webView: self openNewTabWithURL: ctxMediaURI];
}

- (void) onCtxSaveMediaAs: (id)sender
{
    [self _saveURIAs: ctxMediaURI];
}

- (void) onCtxCopyMediaAddr: (id)sender
{
    [self _copyStringToPasteboard: ctxMediaURI];
}

- (void) onCtxSavePageAs: (id)sender
{
    [self requestPageSourceForAction: @"save"];
}

- (void) onCtxViewSource: (id)sender
{
    [self requestPageSourceForAction: @"view"];
}

- (void) onCtxCopy: (id)sender      { [self copyToPasteboard]; }
- (void) onCtxPaste: (id)sender     { [self pasteFromPasteboard]; }
- (void) onCtxSelectAll: (id)sender { [self execEditCommand: "SelectAll"]; }
- (void) onCtxBack: (id)sender      { [self goBack]; }
- (void) onCtxForward: (id)sender   { [self goForward]; }
- (void) onCtxReload: (id)sender    { [self reload]; }

- (void) _showNativeContextMenuWithEvent: (NSEvent *)ev
{
    NSMenu *m = [[[NSMenu alloc] initWithTitle: @"Context"] autorelease];
    BOOL addedSection = NO;

    if (ctxLinkURI && [ctxLinkURI length] > 0) {
        [[m addItemWithTitle: PUNTAL(@"Open Link in New Tab", @"Open Link in New Tab") action: @selector(onCtxOpenLinkNewTab:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Copy Link Address", @"Copy Link Address") action: @selector(onCtxCopyLink:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Save Link As...", @"Save Link As...") action: @selector(onCtxSaveLinkAs:) keyEquivalent: @""] setTarget: self];
        addedSection = YES;
    }
    if (ctxImageURI && [ctxImageURI length] > 0) {
        if (addedSection) [m addItem: [NSMenuItem separatorItem]];
        [[m addItemWithTitle: PUNTAL(@"Open Image in New Tab", @"Open Image in New Tab") action: @selector(onCtxOpenImageNewTab:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Save Image As...", @"Save Image As...") action: @selector(onCtxSaveImageAs:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Copy Image Address", @"Copy Image Address") action: @selector(onCtxCopyImageAddr:) keyEquivalent: @""] setTarget: self];
        addedSection = YES;
    }
    if (ctxMediaURI && [ctxMediaURI length] > 0) {
        if (addedSection) [m addItem: [NSMenuItem separatorItem]];
        [[m addItemWithTitle: PUNTAL(@"Open Media in New Tab", @"Open Media in New Tab") action: @selector(onCtxOpenMediaNewTab:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Save Media As...", @"Save Media As...") action: @selector(onCtxSaveMediaAs:) keyEquivalent: @""] setTarget: self];
        [[m addItemWithTitle: PUNTAL(@"Copy Media Address", @"Copy Media Address") action: @selector(onCtxCopyMediaAddr:) keyEquivalent: @""] setTarget: self];
        addedSection = YES;
    }
    if (addedSection) [m addItem: [NSMenuItem separatorItem]];

    [[m addItemWithTitle: PUNTAL(@"Back", @"Back") action: @selector(onCtxBack:) keyEquivalent: @""] setTarget: self];
    [[m addItemWithTitle: PUNTAL(@"Forward", @"Forward") action: @selector(onCtxForward:) keyEquivalent: @""] setTarget: self];
    [[m addItemWithTitle: PUNTAL(@"Reload", @"Reload") action: @selector(onCtxReload:) keyEquivalent: @""] setTarget: self];
    [m addItem: [NSMenuItem separatorItem]];
    [[m addItemWithTitle: PUNTAL(@"Copy", @"Copy") action: @selector(onCtxCopy:) keyEquivalent: @""] setTarget: self];
    [[m addItemWithTitle: PUNTAL(@"Paste", @"Paste") action: @selector(onCtxPaste:) keyEquivalent: @""] setTarget: self];
    [[m addItemWithTitle: PUNTAL(@"Select All", @"Select All") action: @selector(onCtxSelectAll:) keyEquivalent: @""] setTarget: self];
    [m addItem: [NSMenuItem separatorItem]];
    [[m addItemWithTitle: PUNTAL(@"Save Page As...", @"Save Page As...") action: @selector(onCtxSavePageAs:) keyEquivalent: @""] setTarget: self];
    [[m addItemWithTitle: PUNTAL(@"View Page Source", @"View Page Source") action: @selector(onCtxViewSource:) keyEquivalent: @""] setTarget: self];
    [NSMenu popUpContextMenu: m withEvent: ev forView: self];
}

typedef struct {
    PuntaWebView *view;
    NSEvent *event;
} PuntaCtxReq;

static void on_js_contextmenu_done(GObject *src, GAsyncResult *res, gpointer user_data)
{
    PuntaCtxReq *req = (PuntaCtxReq *)user_data;
    GError *err = NULL;
    JSCValue *val = webkit_web_view_evaluate_javascript_finish(WEBKIT_WEB_VIEW(src), res, &err);
    BOOL handledByPage = NO;
    if (val) {
        if (jsc_value_is_string(val)) {
            char *s = jsc_value_to_string(val);
            if (s) {
                if (strcmp(s, "handled") == 0) handledByPage = YES;
                g_free(s);
            }
        }
        g_object_unref(val);
    }
    if (err) g_error_free(err);

    if (req) {
        if (!handledByPage && req->view && ![req->view isShutDown] && req->event) {
            [req->view _showNativeContextMenuWithEvent: req->event];
        }
        RELEASE(req->event);
        RELEASE(req->view);
        free(req);
    }
}

- (BOOL) isShutDown { return isShutDown; }

- (void) rightMouseDown: (NSEvent *)ev
{
    [[self window] makeFirstResponder: self];
    ASSIGN(ctxLinkURI, hoverLinkURI);
    ASSIGN(ctxImageURI, hoverImageURI);
    ASSIGN(ctxMediaURI, hoverMediaURI);

    if (!webView || isShutDown || ([ev modifierFlags] & NSShiftKeyMask)) {
        [self _showNativeContextMenuWithEvent: ev];
        return;
    }

    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    int wx = (int)pt.x;
    int wy = (int)([self bounds].size.height - pt.y);
    PuntaCtxReq *req = (PuntaCtxReq *)malloc(sizeof(PuntaCtxReq));
    if (!req) {
        [self _showNativeContextMenuWithEvent: ev];
        return;
    }
    req->view = RETAIN(self);
    req->event = RETAIN(ev);
    /* Önce standart DOM contextmenu olayını sayfaya gönder: YouTube gibi siteler
     * preventDefault() çağırırsa kendi menülerini açar ('handled'); aksi halde
     * yerel Punta sağ tık menüsü açılır ('native'). Shift+sağ tık doğrudan yerel menüyü açar. */
    NSString *js = [NSString stringWithFormat:
        @"(function(x,y){var el=document.elementFromPoint(x,y);if(!el)return 'native';"
        "var ev=new MouseEvent('contextmenu',{bubbles:true,cancelable:true,view:window,"
        "button:2,buttons:2,clientX:x,clientY:y});"
        "return el.dispatchEvent(ev)?'native':'handled';})(%d,%d)", wx, wy];
    webkit_web_view_evaluate_javascript(webView, [js UTF8String], -1, NULL, NULL, NULL, on_js_contextmenu_done, req);
}

- (void) rightMouseUp: (NSEvent *)ev
{
    (void)ev;
}

- (void) mouseEntered: (NSEvent *)ev
{
    (void)ev;
    mouseInside = YES;
}

- (void) mouseExited: (NSEvent *)ev
{
    (void)ev;
    mouseInside = NO;
    [self _cancelPendingCursorQuery];
    if (curCursorKind != 0) {
        curCursorKind = 0;
        [[NSCursor arrowCursor] set];
        [[self window] invalidateCursorRectsForView: self];
    }
}

typedef struct {
    PuntaWebView *view;
    uint64_t seq;
} PuntaCursorReq;

static void on_js_cursor_done(GObject *src, GAsyncResult *res, gpointer user_data)
{
    PuntaCursorReq *req = (PuntaCursorReq *)user_data;
    GError *err = NULL;
    JSCValue *val = webkit_web_view_evaluate_javascript_finish(WEBKIT_WEB_VIEW(src), res, &err);
    BOOL cancelled = (err && g_error_matches(err, G_IO_ERROR, G_IO_ERROR_CANCELLED));
    if (val) {
        if (!cancelled && req && req->view && jsc_value_is_string(val)) {
            PuntaWebView *view = req->view;
            if ([view isMouseInside] && [view cursorQuerySeq] == req->seq) {
                char *s = jsc_value_to_string(val);
                if (s) {
                    if (strcmp(s, "text") == 0) {
                        if ([view curCursorKind] != 1)
                            [view updateCursorKind: 2 linkURI: NULL imageURI: NULL mediaURI: NULL];
                    } else if (strcmp(s, "arrow") == 0) {
                        if ([view curCursorKind] == 2)
                            [view updateCursorKind: 0 linkURI: NULL imageURI: NULL mediaURI: NULL];
                    }
                    g_free(s);
                }
            }
        }
        g_object_unref(val);
    }
    if (err) g_error_free(err);
    free(req);
}

- (void) mouseMoved: (NSEvent *)ev
{
    mouseInside = YES;
    [self _dispatchPointer: wpe_input_pointer_event_type_motion button: 0 state: 0 event: ev];
    [[self cursorForKind: curCursorKind] set];
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (!btn1Down && webView && curCursorKind != 1 && (now - lastCursorCheck) > 0.12) {
        lastCursorCheck = now;
        [self _cancelPendingCursorQuery];
        cursorCancellable = g_cancellable_new();
        PuntaCursorReq *req = (PuntaCursorReq *)malloc(sizeof(PuntaCursorReq));
        if (req) {
            req->view = self;
            req->seq = cursorQuerySeq;
            NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
            int wx = (int)pt.x;
            int wy = (int)([self bounds].size.height - pt.y);
            NSString *js = [NSString stringWithFormat:
                @"(function(x,y){var r=document.caretRangeFromPoint(x,y);"
                "if(r&&r.startContainer&&r.startContainer.nodeType===3&&r.startContainer.nodeValue.trim().length>0){"
                "var b=r.getBoundingClientRect();if(x>=b.left-4&&x<=b.right+4&&y>=b.top-4&&y<=b.bottom+4)return 'text';}"
                "return 'arrow';})(%d,%d)", wx, wy];
            webkit_web_view_evaluate_javascript(webView, [js UTF8String], -1, NULL, NULL, cursorCancellable, on_js_cursor_done, req);
        }
    }
}

- (void) mouseDragged: (NSEvent *)ev
{
    [self _dispatchPointer: wpe_input_pointer_event_type_motion button: 0 state: 0 event: ev];
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    int wx = (int)pt.x;
    int wy = (int)([self bounds].size.height - pt.y);
    if (abs(wx - dragStartX) > 4 || abs(wy - dragStartY) > 4) {
        didDragSelect = YES;
        NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
        if ((now - lastDragSel) > 0.04) {
            lastDragSel = now;
            [self _updateSelectionToX: wx y: wy];
        }
    }
    {
        int dpump = 8;
        while (dpump-- > 0 && g_main_context_iteration(NULL, FALSE)) {}
    }
}

- (void) scrollWheel: (NSEvent *)ev
{
    if (!wpeBackend) return;
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    struct wpe_input_axis_event aev;
    memset(&aev, 0, sizeof(aev));
    aev.type  = wpe_input_axis_event_type_motion;
    aev.time  = (uint32_t)([ev timestamp] * 1000.0);
    aev.x     = (int)pt.x;
    aev.y     = (int)([self bounds].size.height - pt.y);
    aev.axis  = 0;
    aev.value = (int32_t)([ev deltaY] * 25.0);
    wpe_view_backend_dispatch_axis_event(wpeBackend, &aev);
}

- (void) keyDown: (NSEvent *)ev
{
    if (!wpeBackend) return;
    NSUInteger mFlags = [ev modifierFlags];
    if (mFlags & (NSCommandKeyMask | NSControlKeyMask)) {
        NSString *ign = [[ev charactersIgnoringModifiers] lowercaseString];
        BOOL shift = ((mFlags & NSShiftKeyMask) != 0);
        if ([ign isEqualToString: @"c"]) { [self copyToPasteboard]; return; }
        if ([ign isEqualToString: @"x"]) { [self cutToPasteboard]; return; }
        if ([ign isEqualToString: @"v"]) { [self pasteFromPasteboard]; return; }
        if ([ign isEqualToString: @"a"]) { [self execEditCommand: "SelectAll"]; return; }
        if ([ign isEqualToString: @"f"] && delegate) { [delegate webViewShortcutAction: @"find" arg: 0]; return; }
        if ([ign isEqualToString: @"h"] && delegate) { [delegate webViewShortcutAction: @"history" arg: 0]; return; }
        if ([ign isEqualToString: @"j"] && delegate) { [delegate webViewShortcutAction: @"downloads" arg: 0]; return; }
        if ([ign isEqualToString: @"u"] && delegate) { [delegate webViewShortcutAction: @"source" arg: 0]; return; }
        if ([ign isEqualToString: @"s"] && delegate) { [delegate webViewShortcutAction: @"save" arg: 0]; return; }
        if ([ign isEqualToString: @"p"] && delegate) { [delegate webViewShortcutAction: @"print" arg: 0]; return; }
        if ([ign isEqualToString: @"t"] && shift && delegate) { [delegate webViewShortcutAction: @"reopenTab" arg: 0]; return; }
        if ([ign isEqualToString: @"i"] && shift && delegate) { [delegate webViewShortcutAction: @"console" arg: 0]; return; }
        if ([ign isEqualToString: @"n"] && shift && delegate) { [delegate webViewShortcutAction: @"privateTab" arg: 0]; return; }
        if ([ign isEqualToString: @"\t"] && delegate) { [delegate webViewShortcutAction: (shift ? @"prevTab" : @"nextTab") arg: 0]; return; }
        if ([ign length] == 1) {
            unichar uc = [ign characterAtIndex: 0];
            if (uc >= '1' && uc <= '9' && delegate) {
                [delegate webViewShortcutAction: @"selectTab" arg: (NSInteger)(uc - '1')];
                return;
            }
        }
    }
    NSString *chars = [ev characters];
    if (!chars || [chars length] == 0) return;

    unichar ch = [chars characterAtIndex: 0];
    if (ch == NSF5FunctionKey && delegate) { [delegate webViewShortcutAction: @"reload" arg: 0]; return; }
    if (ch == 0x1b && (domFullscreenActive || cssFullscreenActive || pendingFullscreenEnter)) {
        /* ESC her koşulda (sıradaki giriş isteği dahil) tam ekrandan güvenli çıkış/iptal sağlar */
        if (pendingFullscreenEnter) {
            [self _invalidatePendingFullscreen];
        }
        if ((domFullscreenActive || cssFullscreenActive) && delegate) {
            [delegate webViewShortcutAction: @"exitFullscreen" arg: 0];
        }
    }
    uint32_t keyval = ch;

    if (ch == '\r' || ch == '\n')              keyval = 0xff0d;
    else if (ch == 0x7f || ch == 0x08)         keyval = 0xff08;
    else if (ch == '\t')                       keyval = 0xff09;
    else if (ch == 0x1b)                       keyval = 0xff1b;
    else if (ch == NSDeleteFunctionKey)        keyval = 0xffff;
    else if (ch == NSLeftArrowFunctionKey)     keyval = 0xff51;
    else if (ch == NSUpArrowFunctionKey)       keyval = 0xff52;
    else if (ch == NSRightArrowFunctionKey)    keyval = 0xff53;
    else if (ch == NSDownArrowFunctionKey)     keyval = 0xff54;
    else if (ch == NSHomeFunctionKey)          keyval = 0xff50;
    else if (ch == NSEndFunctionKey)           keyval = 0xff57;
    else if (ch == NSPageUpFunctionKey)        keyval = 0xff55;
    else if (ch == NSPageDownFunctionKey)      keyval = 0xff56;
    else if (ch >= 0x100)                      keyval = 0x01000000 | (uint32_t)ch;

    uint32_t mods = 0;
    NSUInteger flags = [ev modifierFlags];
    if (flags & NSControlKeyMask)   mods |= wpe_input_keyboard_modifier_control;
    if (flags & NSShiftKeyMask)     mods |= wpe_input_keyboard_modifier_shift;
    if (flags & NSAlternateKeyMask) mods |= wpe_input_keyboard_modifier_alt;

    struct wpe_input_keyboard_event kev;
    memset(&kev, 0, sizeof(kev));
    kev.time      = (uint32_t)([ev timestamp] * 1000.0);
    kev.key_code  = keyval;
    kev.hardware_key_code = [ev keyCode];
    kev.pressed   = true;
    kev.modifiers = mods;
    wpe_view_backend_dispatch_keyboard_event(wpeBackend, &kev);

    kev.pressed   = false;
    wpe_view_backend_dispatch_keyboard_event(wpeBackend, &kev);
    {
        int kpump = 24;
        while (kpump-- > 0 && g_main_context_iteration(NULL, FALSE)) {}
    }
}

@end

/* ============================================================================
 * PuntaTabBarView: Modernize System 7 Sekme Şeridi + İlerleme Çubuğu
 * ============================================================================ */
@protocol PuntaTabBarDelegate
- (void) tabBarDidSelectIndex: (NSUInteger)index;
- (void) tabBarDidCloseIndex: (NSUInteger)index;
- (void) tabBarDidRequestNewTab;
@end

@interface PuntaTabBarView : NSView
{
    NSArray    *tabs;
    NSUInteger  activeIndex;
    double      progress;
    id          delegate;
}
- (void) setDelegate: (id)del;
- (void) setTabs: (NSArray *)list activeIndex: (NSUInteger)idx progress: (double)prog;
@end

@implementation PuntaTabBarView

- (void) setDelegate: (id)del { delegate = del; }

- (void) setTabs: (NSArray *)list activeIndex: (NSUInteger)idx progress: (double)prog
{
    ASSIGN(tabs, list);
    activeIndex = idx;
    progress = prog;
    [self setNeedsDisplay: YES];
}

- (void) dealloc
{
    RELEASE(tabs);
    [super dealloc];
}

- (CGFloat) _tabWidth
{
    NSUInteger count = [tabs count];
    if (count == 0) return 140.0;
    CGFloat avail = [self bounds].size.width - 34.0;
    CGFloat w = avail / (CGFloat)count;
    if (w > 180.0) w = 180.0;
    if (w < 80.0)  w = 80.0;
    return w;
}

- (void) drawRect: (NSRect)dirtyRect
{
    NSRect b = [self bounds];

    /* Sekme barı arka planı (Flat-Platinum) */
    [puntaColorTabBarBg() setFill];
    NSRectFill(b);

    /* Alt ince ayırıcı */
    [puntaColorHairline() setFill];
    NSRectFill(NSMakeRect(0.0, 0.0, b.size.width, 1.0));

    CGFloat tw = [self _tabWidth];
    NSUInteger i, count = [tabs count];

    NSDictionary *activeAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont boldSystemFontOfSize: 11.0], NSFontAttributeName,
        puntaColorTextPrimary(), NSForegroundColorAttributeName,
        nil];
    NSDictionary *idleAttrs = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.0], NSFontAttributeName,
        puntaColorTextSecondary(), NSForegroundColorAttributeName,
        nil];

    for (i = 0; i < count; i++) {
        PuntaWebView *wv = [tabs objectAtIndex: i];
        CGFloat x = 4.0 + (i * (tw + 2.0));
        NSRect tr = NSMakeRect(x, 1.0, tw, b.size.height - 3.0);

        if (i == activeIndex) {
            [puntaColorSurfaceBg() setFill];
            NSRectFill(NSMakeRect(tr.origin.x, 0.0, tr.size.width, tr.size.height + 1.0));
            [puntaColorBorder() setFill];
            NSRectFill(NSMakeRect(tr.origin.x, 0.0, 1.0, tr.size.height + 1.0));
            NSRectFill(NSMakeRect(NSMaxX(tr) - 1.0, 0.0, 1.0, tr.size.height + 1.0));
            [puntaAccentColor(1.0) setFill];
            NSRectFill(NSMakeRect(tr.origin.x, NSMaxY(tr) - 1.0, tr.size.width, 2.0));
        } else {
            [puntaColorTabInactiveBg() setFill];
            NSRectFill(tr);
            [puntaColorHairline() set];
            NSFrameRectWithWidth(tr, 1.0);
        }

        /* Sekme başlığı */
        NSString *t = [wv currentTitle];
        if (!t || [t length] == 0) t = PUNTAL(@"New Tab", @"New Tab");
        NSString *prefix = @"";
        if ([wv isPrivate]) prefix = @"[P] ";
        if ([wv isMuted])   prefix = [prefix stringByAppendingString: @"[M] "];
        NSString *fullT = [prefix stringByAppendingString: t];
        if ([fullT length] > 18) {
            fullT = [[fullT substringToIndex: 16] stringByAppendingString: @".."];
        }
        NSDictionary *attrs = (i == activeIndex) ? activeAttrs : idleAttrs;
        [fullT drawAtPoint: NSMakePoint(x + 8.0, 6.0) withAttributes: attrs];

        /* Kapatma '×' simgesi */
        [@"×" drawAtPoint: NSMakePoint(x + tw - 14.0, 6.0) withAttributes: idleAttrs];
    }

    /* Yeni Sekme '+' Butonu */
    CGFloat plusX = 4.0 + (count * (tw + 2.0)) + 2.0;
    NSRect plusRect = NSMakeRect(plusX, 3.0, 22.0, b.size.height - 6.0);
    [puntaColorTabInactiveBg() setFill];
    NSRectFill(plusRect);
    [puntaColorHairline() set];
    NSFrameRectWithWidth(plusRect, 1.0);
    [@"+" drawAtPoint: NSMakePoint(plusX + 7.0, 5.0) withAttributes: activeAttrs];

    /* İnce Canlı Vurgu Renkli Sayfa Yükleme İlerleme Çubuğu */
    if (progress > 0.01 && progress < 0.99) {
        [puntaAccentColor(1.0) setFill];
        NSRectFill(NSMakeRect(0.0, 0.0, b.size.width * (CGFloat)progress, 2.5));
    }
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    CGFloat tw = [self _tabWidth];
    NSUInteger i, count = [tabs count];

    /* '+' Butonu kontrolü */
    CGFloat plusX = 4.0 + (count * (tw + 2.0)) + 2.0;
    if (pt.x >= plusX && pt.x <= plusX + 24.0) {
        if (delegate) [delegate tabBarDidRequestNewTab];
        return;
    }

    for (i = 0; i < count; i++) {
        CGFloat x = 4.0 + (i * (tw + 2.0));
        if (pt.x >= x && pt.x <= x + tw) {
            if (pt.x >= x + tw - 18.0 && count > 1) {
                if (delegate) [delegate tabBarDidCloseIndex: i];
            } else {
                if (delegate) [delegate tabBarDidSelectIndex: i];
            }
            return;
        }
    }
}

@end

/* ============================================================================
 * Simgesel Araç Çubuğu Düğmesi (PuntaWebToolBtn) & İndirme Açılır Paneli
 * ============================================================================ */
typedef enum {
    PuntaWebBtnBack = 0,
    PuntaWebBtnForward,
    PuntaWebBtnReload,
    PuntaWebBtnStop,
    PuntaWebBtnHome,
    PuntaWebBtnSecHTTPS,
    PuntaWebBtnSecHTTP,
    PuntaWebBtnSecLocal,
    PuntaWebBtnStarEmpty,
    PuntaWebBtnStarFilled,
    PuntaWebBtnGo,
    PuntaWebBtnSound,
    PuntaWebBtnMuted,
    PuntaWebBtnDownloads
} PuntaWebBtnKind;

static NSColor *puntaWebAccentColor(void)
{
    NSString *hex = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaDesktopColor"];
    if (!hex || ![hex hasPrefix: @"#"] || [hex length] != 7) {
        return [NSColor colorWithCalibratedRed: 0.22 green: 0.44 blue: 0.74 alpha: 1.0];
    }
    unsigned int ri = 0, gi = 0, bi = 0;
    sscanf([hex UTF8String] + 1, "%02x%02x%02x", &ri, &gi, &bi);
    CGFloat r = ri / 255.0, g = gi / 255.0, b = bi / 255.0;
    CGFloat lum = 0.299 * r + 0.587 * g + 0.114 * b;
    if (lum > 0.62) { CGFloat k = 0.58 / lum; r *= k; g *= k; b *= k; }
    else if (lum < 0.15) { r += 0.12; g += 0.12; b += 0.15; }
    return [NSColor colorWithCalibratedRed: r green: g blue: b alpha: 1.0];
}

@interface PuntaWebToolBtn : NSView
{
    PuntaWebBtnKind kind;
    BOOL          pressed;
    double        dlProgress;
    NSInteger     dlActiveCount;
    id            target;
    SEL           action;
}
- (id) initWithFrame: (NSRect)f kind: (PuntaWebBtnKind)k target: (id)t action: (SEL)s;
- (void) setKind: (PuntaWebBtnKind)k;
- (void) setDownloadProgress: (double)prog activeCount: (NSInteger)cnt;
@end

@implementation PuntaWebToolBtn

- (id) initWithFrame: (NSRect)f kind: (PuntaWebBtnKind)k target: (id)t action: (SEL)s
{
    self = [super initWithFrame: f];
    if (self) {
        kind = k;
        target = t;
        action = s;
        dlProgress = 0.0;
        dlActiveCount = 0;
    }
    return self;
}

- (void) setKind: (PuntaWebBtnKind)k { kind = k; [self setNeedsDisplay: YES]; }

- (void) setDownloadProgress: (double)prog activeCount: (NSInteger)cnt
{
    dlProgress = prog;
    dlActiveCount = cnt;
    [self setNeedsDisplay: YES];
}

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    NSRect pill = NSInsetRect(b, 0.5, 0.5);
    if (pressed) {
        NSBezierPath *bg = _puntaRoundRect(pill, PUNTA_RADIUS_CONTROL);
        [puntaColorControlPressedBg() setFill];
        [bg fill];
        [puntaColorBorder() setStroke];
        [bg setLineWidth: 1.0];
        [bg stroke];
    }

    CGFloat cx = NSMidX(b), cy = NSMidY(b);
    NSColor *fg = puntaColorTextPrimary();
    NSString *lucideName = nil;
    if (kind == PuntaWebBtnBack)         lucideName = @"back";
    else if (kind == PuntaWebBtnForward) lucideName = @"forward";
    else if (kind == PuntaWebBtnReload)  lucideName = @"reload";
    else if (kind == PuntaWebBtnStop)    lucideName = @"stop";
    else if (kind == PuntaWebBtnHome)    lucideName = @"home";
    else if (kind == PuntaWebBtnStarEmpty) lucideName = @"star";
    else if (kind == PuntaWebBtnDownloads && dlActiveCount <= 0) lucideName = @"downloads";

    if (lucideName) {
        NSFont *lf = puntaLucideFont(15.0);
        NSString *g = lf ? puntaLucideGlyph(lucideName) : nil;
        if (g) {
            NSDictionary *ga = [NSDictionary dictionaryWithObjectsAndKeys:
                lf, NSFontAttributeName, fg, NSForegroundColorAttributeName, nil];
            NSSize gsz = [g sizeWithAttributes: ga];
            [g drawAtPoint: NSMakePoint(floor((b.size.width - gsz.width) * 0.5),
                                        floor((b.size.height - gsz.height) * 0.5))
            withAttributes: ga];
            return;
        }
    }

    [fg setStroke];
    [fg setFill];

    if (kind == PuntaWebBtnBack) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p setLineWidth: 1.8]; [p setLineCapStyle: NSRoundLineCapStyle]; [p setLineJoinStyle: NSRoundLineJoinStyle];
        [p moveToPoint: NSMakePoint(cx + 3.0, cy + 5.0)];
        [p lineToPoint: NSMakePoint(cx - 3.0, cy)];
        [p lineToPoint: NSMakePoint(cx + 3.0, cy - 5.0)];
        [p stroke];
    } else if (kind == PuntaWebBtnForward) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p setLineWidth: 1.8]; [p setLineCapStyle: NSRoundLineCapStyle]; [p setLineJoinStyle: NSRoundLineJoinStyle];
        [p moveToPoint: NSMakePoint(cx - 3.0, cy + 5.0)];
        [p lineToPoint: NSMakePoint(cx + 3.0, cy)];
        [p lineToPoint: NSMakePoint(cx - 3.0, cy - 5.0)];
        [p stroke];
    } else if (kind == PuntaWebBtnReload) {
        NSBezierPath *arc = [NSBezierPath bezierPath];
        [arc setLineWidth: 1.6]; [arc setLineCapStyle: NSRoundLineCapStyle];
        [arc appendBezierPathWithArcWithCenter: NSMakePoint(cx, cy) radius: 5.2 startAngle: 55.0 endAngle: 335.0 clockwise: NO];
        [arc stroke];
        NSBezierPath *ah = [NSBezierPath bezierPath];
        [ah moveToPoint: NSMakePoint(cx + 2.0, cy + 6.5)];
        [ah lineToPoint: NSMakePoint(cx + 6.2, cy + 5.0)];
        [ah lineToPoint: NSMakePoint(cx + 3.2, cy + 1.8)];
        [ah closePath];
        [ah fill];
    } else if (kind == PuntaWebBtnStop) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p setLineWidth: 1.7]; [p setLineCapStyle: NSRoundLineCapStyle];
        [p moveToPoint: NSMakePoint(cx - 4.5, cy - 4.5)];
        [p lineToPoint: NSMakePoint(cx + 4.5, cy + 4.5)];
        [p moveToPoint: NSMakePoint(cx + 4.5, cy - 4.5)];
        [p lineToPoint: NSMakePoint(cx - 4.5, cy + 4.5)];
        [p stroke];
    } else if (kind == PuntaWebBtnHome) {
        NSBezierPath *roof = [NSBezierPath bezierPath];
        [roof setLineWidth: 1.5]; [roof setLineCapStyle: NSRoundLineCapStyle]; [roof setLineJoinStyle: NSRoundLineJoinStyle];
        [roof moveToPoint: NSMakePoint(cx - 6.5, cy + 0.5)];
        [roof lineToPoint: NSMakePoint(cx, cy + 6.0)];
        [roof lineToPoint: NSMakePoint(cx + 6.5, cy + 0.5)];
        [roof stroke];
        NSBezierPath *body = [NSBezierPath bezierPath];
        [body setLineWidth: 1.4]; [body setLineJoinStyle: NSRoundLineJoinStyle];
        [body moveToPoint: NSMakePoint(cx - 4.5, cy + 1.5)];
        [body lineToPoint: NSMakePoint(cx - 4.5, cy - 5.5)];
        [body lineToPoint: NSMakePoint(cx + 4.5, cy - 5.5)];
        [body lineToPoint: NSMakePoint(cx + 4.5, cy + 1.5)];
        [body stroke];
        NSRectFill(NSMakeRect(cx - 1.5, cy - 5.5, 3.0, 4.0));
    } else if (kind == PuntaWebBtnSecHTTPS || kind == PuntaWebBtnSecHTTP || kind == PuntaWebBtnSecLocal) {
        if (kind == PuntaWebBtnSecHTTPS) {
            [[NSColor colorWithCalibratedRed: 0.14 green: 0.56 blue: 0.28 alpha: 1.0] setFill];
            [[NSColor colorWithCalibratedRed: 0.14 green: 0.56 blue: 0.28 alpha: 1.0] setStroke];
            NSBezierPath *sh = [NSBezierPath bezierPath];
            [sh setLineWidth: 1.6];
            [sh appendBezierPathWithArcWithCenter: NSMakePoint(cx, cy + 2.0) radius: 3.2 startAngle: 0 endAngle: 180 clockwise: NO];
            [sh stroke];
            [[NSBezierPath bezierPathWithRoundedRect: NSMakeRect(cx - 5.0, cy - 5.5, 10.0, 7.5) xRadius: 1.5 yRadius: 1.5] fill];
        } else if (kind == PuntaWebBtnSecHTTP) {
            [[NSColor colorWithCalibratedRed: 0.78 green: 0.44 blue: 0.10 alpha: 1.0] setStroke];
            [[NSColor colorWithCalibratedRed: 0.78 green: 0.44 blue: 0.10 alpha: 1.0] setFill];
            NSBezierPath *tri = [NSBezierPath bezierPath];
            [tri setLineWidth: 1.5]; [tri setLineJoinStyle: NSRoundLineJoinStyle];
            [tri moveToPoint: NSMakePoint(cx, cy + 6.0)];
            [tri lineToPoint: NSMakePoint(cx - 6.0, cy - 5.0)];
            [tri lineToPoint: NSMakePoint(cx + 6.0, cy - 5.0)];
            [tri closePath];
            [tri stroke];
            NSRectFill(NSMakeRect(cx - 0.8, cy - 1.2, 1.6, 4.2));
            NSRectFill(NSMakeRect(cx - 0.8, cy - 3.6, 1.6, 1.6));
        } else {
            [[NSColor colorWithCalibratedWhite: 0.42 alpha: 1.0] setStroke];
            [[NSColor colorWithCalibratedWhite: 0.42 alpha: 1.0] setFill];
            NSBezierPath *cir = [NSBezierPath bezierPathWithOvalInRect: NSMakeRect(cx - 5.5, cy - 5.5, 11.0, 11.0)];
            [cir setLineWidth: 1.4];
            [cir stroke];
            NSRectFill(NSMakeRect(cx - 0.8, cy + 1.8, 1.6, 1.6));
            NSRectFill(NSMakeRect(cx - 0.8, cy - 3.6, 1.6, 4.2));
        }
    } else if (kind == PuntaWebBtnStarEmpty || kind == PuntaWebBtnStarFilled) {
        NSBezierPath *st = [NSBezierPath bezierPath];
        int i;
        for (i = 0; i < 10; i++) {
            double ang = (90.0 + i * 36.0) * 3.14159265 / 180.0;
            double rad = (i % 2 == 0) ? 6.2 : 2.7;
            NSPoint pt = NSMakePoint(cx + cos(ang) * rad, cy + sin(ang) * rad);
            if (i == 0) [st moveToPoint: pt];
            else [st lineToPoint: pt];
        }
        [st closePath];
        if (kind == PuntaWebBtnStarFilled) {
            [puntaWebAccentColor() setFill];
            [st fill];
        } else {
            [st setLineWidth: 1.3];
            [st stroke];
        }
    } else if (kind == PuntaWebBtnGo) {
        NSBezierPath *p = [NSBezierPath bezierPath];
        [p setLineWidth: 1.8]; [p setLineCapStyle: NSRoundLineCapStyle]; [p setLineJoinStyle: NSRoundLineJoinStyle];
        [p moveToPoint: NSMakePoint(cx - 5.0, cy)];
        [p lineToPoint: NSMakePoint(cx + 4.5, cy)];
        [p moveToPoint: NSMakePoint(cx + 0.5, cy + 4.2)];
        [p lineToPoint: NSMakePoint(cx + 5.0, cy)];
        [p lineToPoint: NSMakePoint(cx + 0.5, cy - 4.2)];
        [p stroke];
    } else if (kind == PuntaWebBtnSound || kind == PuntaWebBtnMuted) {
        NSBezierPath *sp = [NSBezierPath bezierPath];
        [sp moveToPoint: NSMakePoint(cx - 6.0, cy - 2.2)];
        [sp lineToPoint: NSMakePoint(cx - 3.0, cy - 2.2)];
        [sp lineToPoint: NSMakePoint(cx + 0.5, cy - 5.2)];
        [sp lineToPoint: NSMakePoint(cx + 0.5, cy + 5.2)];
        [sp lineToPoint: NSMakePoint(cx - 3.0, cy + 2.2)];
        [sp lineToPoint: NSMakePoint(cx - 6.0, cy + 2.2)];
        [sp closePath];
        [sp fill];
        if (kind == PuntaWebBtnSound) {
            NSBezierPath *w1 = [NSBezierPath bezierPath];
            [w1 setLineWidth: 1.3];
            [w1 appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1.0, cy) radius: 3.4 startAngle: -45 endAngle: 45];
            [w1 stroke];
            NSBezierPath *w2 = [NSBezierPath bezierPath];
            [w2 setLineWidth: 1.3];
            [w2 appendBezierPathWithArcWithCenter: NSMakePoint(cx + 1.0, cy) radius: 6.0 startAngle: -45 endAngle: 45];
            [w2 stroke];
        } else {
            [[NSColor colorWithCalibratedRed: 0.78 green: 0.18 blue: 0.18 alpha: 1.0] setStroke];
            NSBezierPath *x = [NSBezierPath bezierPath];
            [x setLineWidth: 1.6];
            [x moveToPoint: NSMakePoint(cx + 2.5, cy - 2.8)];
            [x lineToPoint: NSMakePoint(cx + 7.0, cy + 2.8)];
            [x moveToPoint: NSMakePoint(cx + 7.0, cy - 2.8)];
            [x lineToPoint: NSMakePoint(cx + 2.5, cy + 2.8)];
            [x stroke];
        }
    } else if (kind == PuntaWebBtnDownloads) {
        NSColor *ic = (dlActiveCount > 0) ? puntaWebAccentColor() : fg;
        [ic setStroke];
        [ic setFill];
        NSBezierPath *arr = [NSBezierPath bezierPath];
        [arr setLineWidth: 1.7]; [arr setLineCapStyle: NSRoundLineCapStyle]; [arr setLineJoinStyle: NSRoundLineJoinStyle];
        [arr moveToPoint: NSMakePoint(cx, cy + 5.8)];
        [arr lineToPoint: NSMakePoint(cx, cy - 2.2)];
        [arr moveToPoint: NSMakePoint(cx - 3.6, cy + 1.2)];
        [arr lineToPoint: NSMakePoint(cx, cy - 2.6)];
        [arr lineToPoint: NSMakePoint(cx + 3.6, cy + 1.2)];
        [arr stroke];
        NSBezierPath *tray = [NSBezierPath bezierPath];
        [tray setLineWidth: 1.5]; [tray setLineCapStyle: NSRoundLineCapStyle];
        [tray moveToPoint: NSMakePoint(cx - 5.5, cy - 3.2)];
        [tray lineToPoint: NSMakePoint(cx - 5.5, cy - 5.4)];
        [tray lineToPoint: NSMakePoint(cx + 5.5, cy - 5.4)];
        [tray lineToPoint: NSMakePoint(cx + 5.5, cy - 3.2)];
        [tray stroke];

        if (dlActiveCount > 0) {
            CGFloat pw = (b.size.width - 6.0) * MAX(0.08, MIN(1.0, dlProgress));
            [puntaWebAccentColor() setFill];
            NSRectFill(NSMakeRect(3.0, 2.0, pw, 2.5));
        }
    }
}

- (void) mouseDown: (NSEvent *)ev { pressed = YES; [self setNeedsDisplay: YES]; }
- (void) mouseUp: (NSEvent *)ev
{
    BOOL inside = NSPointInRect([self convertPoint: [ev locationInWindow] fromView: nil], [self bounds]);
    pressed = NO;
    [self setNeedsDisplay: YES];
    if (inside && target && action && [target respondsToSelector: action]) {
        [target performSelector: action withObject: self];
    }
}
@end

@interface PuntaWebPopoverWindow : NSWindow
@end

@implementation PuntaWebPopoverWindow
- (BOOL) canBecomeKeyWindow  { return YES; }
- (BOOL) canBecomeMainWindow { return NO; }
@end

@interface PuntaWebDownloadsPopoverView : NSView
{
    id delegate;
}
- (void) setDelegate: (id)d;
@end

@implementation PuntaWebDownloadsPopoverView
- (BOOL) isFlipped { return YES; }
- (BOOL) acceptsFirstMouse: (NSEvent *)ev { return YES; }
- (BOOL) acceptsFirstResponder { return YES; }
- (void) setDelegate: (id)d { delegate = d; }

- (void) drawRect: (NSRect)dirty
{
    NSRect b = [self bounds];
    [[NSColor whiteColor] setFill];
    NSRectFill(b);
    [[NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0] setStroke];
    NSFrameRect(b);

    /* Başlık */
    [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(1, 1, b.size.width - 2, 28));
    [[NSColor colorWithCalibratedWhite: 0.82 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(1, 29, b.size.width - 2, 1));
    NSDictionary *hdrA = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont boldSystemFontOfSize: 11.5], NSFontAttributeName,
        [NSColor colorWithCalibratedWhite: 0.15 alpha: 1.0], NSForegroundColorAttributeName, nil];
    [PUNTAL(@"Downloads", @"Downloads") drawAtPoint: NSMakePoint(12, 7) withAttributes: hdrA];

    NSUInteger cnt = gDownloads ? MIN((NSUInteger)5, [gDownloads count]) : 0;
    if (cnt == 0) {
        NSDictionary *ea = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 11.5], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.48 alpha: 1.0], NSForegroundColorAttributeName, nil];
        [PUNTAL(@"NoDownloadsMsg", @"No downloads") drawAtPoint: NSMakePoint(14, 48) withAttributes: ea];
    } else {
        NSDictionary *fnA = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont boldSystemFontOfSize: 11.5], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.12 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSDictionary *stA = [NSDictionary dictionaryWithObjectsAndKeys:
            [NSFont systemFontOfSize: 10.0], NSFontAttributeName,
            [NSColor colorWithCalibratedWhite: 0.42 alpha: 1.0], NSForegroundColorAttributeName, nil];
        NSColor *acc = puntaWebAccentColor();
        NSUInteger i;
        for (i = 0; i < cnt; i++) {
            NSDictionary *d = [gDownloads objectAtIndex: i];
            CGFloat ry = 32.0 + (CGFloat)i * 54.0;
            if (i > 0) {
                [[NSColor colorWithCalibratedWhite: 0.90 alpha: 1.0] setFill];
                NSRectFill(NSMakeRect(10, ry, b.size.width - 20, 1));
            }
            NSString *fn = [d objectForKey: @"filename"] ?: @"download";
            NSString *st = [d objectForKey: @"status"] ?: @"";
            double prog  = [[d objectForKey: @"progress"] doubleValue];
            BOOL isActive = ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"]);
            BOOL isPaused = [st isEqualToString: @"Paused"];

            NSString *dispFn = puntaTruncateMiddle(fn, b.size.width - 108.0, fnA);
            [dispFn drawAtPoint: NSMakePoint(12, ry + 6) withAttributes: fnA];

            NSString *stDisp = st;
            if (isActive) stDisp = [NSString stringWithFormat: PUNTAL(@"DownloadingPctFmt", @"Downloading — %d%%"), (int)(prog * 100.0)];
            else if (isPaused) stDisp = [NSString stringWithFormat: PUNTAL(@"PausedPctFmt", @"Paused — %d%%"), (int)(prog * 100.0)];
            else if ([st isEqualToString: @"Completed"]) stDisp = PUNTAL(@"Completed", @"Completed");
            else if ([st isEqualToString: @"Cancelled"]) stDisp = PUNTAL(@"Cancelled", @"Cancelled");
            stDisp = puntaTruncateMiddle(stDisp, b.size.width - 108.0, stA);
            [stDisp drawAtPoint: NSMakePoint(12, ry + 23) withAttributes: stA];

            if (isActive || isPaused) {
                NSRect tr = NSMakeRect(12, ry + 41, b.size.width - 108.0, 4.5);
                [[NSColor colorWithCalibratedWhite: 0.86 alpha: 1.0] setFill];
                NSRectFill(tr);
                [(isPaused ? [NSColor colorWithCalibratedWhite: 0.55 alpha: 1.0] : acc) setFill];
                NSRectFill(NSMakeRect(tr.origin.x, tr.origin.y, tr.size.width * MAX(0.0, MIN(1.0, prog)), tr.size.height));
            }

            /* Sağdaki satır içi simge düğmeleri: [Duraklat/Devam] [İptal] veya [Klasör] */
            CGFloat btnY = ry + 14.0;
            if (isActive || isPaused) {
                /* Pause / Resume düğmesi (w - 86, 24x24) */
                NSRect pb = NSMakeRect(b.size.width - 86.0, btnY, 24.0, 24.0);
                [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
                [[NSBezierPath bezierPathWithRoundedRect: pb xRadius: 4 yRadius: 4] fill];
                [[NSColor colorWithCalibratedWhite: 0.78 alpha: 1.0] setStroke];
                [[NSBezierPath bezierPathWithRoundedRect: pb xRadius: 4 yRadius: 4] stroke];
                [[NSColor colorWithCalibratedWhite: 0.22 alpha: 1.0] setFill];
                if (isPaused) {
                    NSBezierPath *tri = [NSBezierPath bezierPath];
                    [tri moveToPoint: NSMakePoint(NSMidX(pb) - 3.5, NSMidY(pb) - 4.5)];
                    [tri lineToPoint: NSMakePoint(NSMidX(pb) + 4.5, NSMidY(pb))];
                    [tri lineToPoint: NSMakePoint(NSMidX(pb) - 3.5, NSMidY(pb) + 4.5)];
                    [tri closePath];
                    [tri fill];
                } else {
                    NSRectFill(NSMakeRect(NSMidX(pb) - 3.8, NSMidY(pb) - 4.5, 2.5, 9.0));
                    NSRectFill(NSMakeRect(NSMidX(pb) + 1.3, NSMidY(pb) - 4.5, 2.5, 9.0));
                }

                /* Cancel düğmesi (w - 58, 24x24) */
                NSRect cb = NSMakeRect(b.size.width - 58.0, btnY, 24.0, 24.0);
                [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
                [[NSBezierPath bezierPathWithRoundedRect: cb xRadius: 4 yRadius: 4] fill];
                [[NSColor colorWithCalibratedWhite: 0.78 alpha: 1.0] setStroke];
                [[NSBezierPath bezierPathWithRoundedRect: cb xRadius: 4 yRadius: 4] stroke];
                [[NSColor colorWithCalibratedRed: 0.76 green: 0.20 blue: 0.20 alpha: 1.0] setStroke];
                NSBezierPath *xp = [NSBezierPath bezierPath];
                [xp setLineWidth: 1.6];
                [xp moveToPoint: NSMakePoint(NSMidX(cb) - 4, NSMidY(cb) - 4)];
                [xp lineToPoint: NSMakePoint(NSMidX(cb) + 4, NSMidY(cb) + 4)];
                [xp moveToPoint: NSMakePoint(NSMidX(cb) + 4, NSMidY(cb) - 4)];
                [xp lineToPoint: NSMakePoint(NSMidX(cb) - 4, NSMidY(cb) + 4)];
                [xp stroke];
            }

            /* Klasör simgesi (w - 30, 24x24) — her satırda doğrudan klasöre git */
            NSRect fb = NSMakeRect(b.size.width - 30.0, btnY, 24.0, 24.0);
            [[NSColor colorWithCalibratedWhite: 0.94 alpha: 1.0] setFill];
            [[NSBezierPath bezierPathWithRoundedRect: fb xRadius: 4 yRadius: 4] fill];
            [[NSColor colorWithCalibratedWhite: 0.78 alpha: 1.0] setStroke];
            [[NSBezierPath bezierPathWithRoundedRect: fb xRadius: 4 yRadius: 4] stroke];
            [[NSColor colorWithCalibratedWhite: 0.24 alpha: 1.0] setStroke];
            NSBezierPath *fld = [NSBezierPath bezierPath];
            [fld setLineWidth: 1.3];
            CGFloat fx = NSMidX(fb), fy = NSMidY(fb);
            [fld moveToPoint: NSMakePoint(fx - 5.5, fy + 4.0)];
            [fld lineToPoint: NSMakePoint(fx + 5.5, fy + 4.0)];
            [fld lineToPoint: NSMakePoint(fx + 5.5, fy - 2.5)];
            [fld lineToPoint: NSMakePoint(fx - 0.5, fy - 2.5)];
            [fld lineToPoint: NSMakePoint(fx - 2.2, fy - 4.2)];
            [fld lineToPoint: NSMakePoint(fx - 5.5, fy - 4.2)];
            [fld closePath];
            [fld stroke];
        }
    }

    /* Alt Çubuk: Klasörü Aç | Tüm İndirmeler... */
    CGFloat fy = b.size.height - 34.0;
    [[NSColor colorWithCalibratedWhite: 0.95 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(1, fy, b.size.width - 2, 33));
    [[NSColor colorWithCalibratedWhite: 0.84 alpha: 1.0] setFill];
    NSRectFill(NSMakeRect(1, fy, b.size.width - 2, 1));
    NSDictionary *footA = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSFont systemFontOfSize: 11.0], NSFontAttributeName,
        puntaWebAccentColor(), NSForegroundColorAttributeName, nil];
    [PUNTAL(@"Open Folder", @"Open Folder") drawAtPoint: NSMakePoint(12, fy + 9) withAttributes: footA];
    [PUNTAL(@"AllDownloadsLink", @"All Downloads...") drawAtPoint: NSMakePoint(b.size.width - 118, fy + 9) withAttributes: footA];
}

- (void) mouseDown: (NSEvent *)ev
{
    NSPoint pt = [self convertPoint: [ev locationInWindow] fromView: nil];
    NSRect b = [self bounds];
    CGFloat fy = b.size.height - 34.0;
    if (pt.y >= fy) {
        if (pt.x < b.size.width * 0.5) {
            if (delegate && [delegate respondsToSelector: @selector(popoverOpenDownloadsFolder)]) {
                [delegate performSelector: @selector(popoverOpenDownloadsFolder)];
            }
        } else {
            if (delegate && [delegate respondsToSelector: @selector(popoverShowAllDownloads)]) {
                [delegate performSelector: @selector(popoverShowAllDownloads)];
            }
        }
        return;
    }
    NSUInteger cnt = gDownloads ? MIN((NSUInteger)5, [gDownloads count]) : 0;
    if (pt.y >= 32.0 && cnt > 0) {
        NSInteger row = (NSInteger)((pt.y - 32.0) / 54.0);
        if (row >= 0 && (NSUInteger)row < cnt) {
            NSDictionary *d = [gDownloads objectAtIndex: (NSUInteger)row];
            NSString *st = [d objectForKey: @"status"] ?: @"";
            BOOL isActive = ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"]);
            BOOL isPaused = [st isEqualToString: @"Paused"];
            if (pt.x >= b.size.width - 32.0) {
                if (delegate && [delegate respondsToSelector: @selector(popoverRevealDownloadAtIndex:)]) {
                    [delegate performSelector: @selector(popoverRevealDownloadAtIndex:) withObject: [NSNumber numberWithInteger: row]];
                }
            } else if ((isActive || isPaused) && pt.x >= b.size.width - 60.0 && pt.x < b.size.width - 32.0) {
                if (delegate && [delegate respondsToSelector: @selector(popoverCancelDownloadAtIndex:)]) {
                    [delegate performSelector: @selector(popoverCancelDownloadAtIndex:) withObject: [NSNumber numberWithInteger: row]];
                }
            } else if ((isActive || isPaused) && pt.x >= b.size.width - 88.0 && pt.x < b.size.width - 60.0) {
                if (delegate && [delegate respondsToSelector: @selector(popoverPauseResumeDownloadAtIndex:)]) {
                    [delegate performSelector: @selector(popoverPauseResumeDownloadAtIndex:) withObject: [NSNumber numberWithInteger: row]];
                }
            }
        }
    }
}
@end

/* ============================================================================
 * Ana Tarayıcı Denetleyicisi (Sekmeler + Yer İmleri + Geçmiş + İndirmeler + Bul + Gizlilik)
 * ============================================================================ */
@interface PuntaWebController : NSObject <PuntaWebViewDelegate, PuntaTabBarDelegate, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate>
{
    NSWindow       *win;
    NSTextField    *urlField;
    PuntaWebToolBtn  *secBtn;
    PuntaWebToolBtn  *muteBtn;
    PuntaWebToolBtn  *bookmarkBtn;
    PuntaWebToolBtn  *dlBtn;
    NSWindow       *dlPopoverWin;
    PuntaWebDownloadsPopoverView *dlPopoverView;
    NSView         *bmBarView;
    PuntaTabBarView  *tabBar;
    NSView         *findBar;
    NSTextField    *findField;
    NSTextField    *findMatchLabel;
    BOOL            findBarVisible;
    NSView         *webContainer;
    NSMutableArray *tabs;
    NSUInteger      activeTabIndex;
    NSMutableArray *closedTabURLs;

    NSMutableArray *bookmarks;
    NSMenu         *bookmarksMenu;
    NSMutableArray *historyList;
    NSMenu         *historyMenu;
    NSMenu         *searchEngineMenu;
    NSString       *lastRecordedURL;

    /* Açılır URL Önerileri */
    NSWindow       *suggestWin;
    NSTableView    *suggestTable;
    NSMutableArray *suggestItems;

    /* Yardımcı Pencereler: Geçmiş, İndirmeler, Yer İmleri, JS Konsol */
    NSWindow       *historyWin;
    NSTableView    *historyTable;
    NSTextField    *historyFilterField;
    NSMutableArray *filteredHistory;

    NSWindow       *downloadsWin;
    NSTableView    *downloadsTable;

    NSWindow       *bmWin;
    NSTableView    *bmTable;

    NSWindow       *consoleWin;
    NSTextView     *consoleText;
    NSTextField    *consoleInput;

    NSWindow       *settingsWin;
    NSTextField    *setHomeField;
    NSPopUpButton  *setEnginePopup;
    NSTextField    *setDlField;
    NSButton       *setAskDlCheck;
    NSPopUpButton  *setCookiePopup;
    NSButton       *setJSCheck;
    NSButton       *setStorageCheck;
    NSButton       *setHistCheck;
    NSTimer        *glibPumpTimer;
    BOOL            isHTML5Fullscreen;
    PuntaWebView   *fullscreenTab;
}
- (void) ensureMainWindow;
- (void) actionNewWindow: (id)sender;
- (void) _layoutWebContainer;
- (void) _exitHTML5FullscreenNotifyDOM: (BOOL)notifyDOM;
- (void) handleCSSFullscreenMessage: (NSNumber *)num;
@end

@implementation PuntaWebController

- (NSString *) bookmarksFilePath
{
    return [puntaWebPrefsDir() stringByAppendingPathComponent: @"PuntaWebBookmarks.plist"];
}

- (NSString *) historyFilePath
{
    return [puntaWebPrefsDir() stringByAppendingPathComponent: @"PuntaWebHistory.plist"];
}

- (void) loadBookmarks
{
    NSArray *saved = [NSArray arrayWithContentsOfFile: [self bookmarksFilePath]];
    if (saved && [saved count] > 0) {
        bookmarks = [[NSMutableArray alloc] initWithArray: saved];
    } else {
        bookmarks = [[NSMutableArray alloc] initWithObjects:
            [NSDictionary dictionaryWithObjectsAndKeys: @"DuckDuckGo", @"title", @"https://duckduckgo.com", @"url", nil],
            [NSDictionary dictionaryWithObjectsAndKeys: @"YouTube",    @"title", @"https://www.youtube.com", @"url", nil],
            [NSDictionary dictionaryWithObjectsAndKeys: @"Wikipedia",  @"title", @"https://tr.wikipedia.org", @"url", nil],
            [NSDictionary dictionaryWithObjectsAndKeys: @"Google",     @"title", @"https://www.google.com", @"url", nil],
            nil];
        [bookmarks writeToFile: [self bookmarksFilePath] atomically: YES];
    }
}

- (void) loadHistory
{
    NSArray *saved = [NSArray arrayWithContentsOfFile: [self historyFilePath]];
    historyList = saved ? [[NSMutableArray alloc] initWithArray: saved] : [[NSMutableArray alloc] init];
    filteredHistory = [[NSMutableArray alloc] initWithArray: historyList];
}

- (void) recordHistoryURL: (NSString *)url title: (NSString *)title
{
    if ([[NSUserDefaults standardUserDefaults] boolForKey: @"PuntaWebDisableHistory"]) return;
    if (!url || [url length] == 0) return;
    if ([url isEqualToString: @"about:blank"]) return;
    if (lastRecordedURL && [lastRecordedURL isEqualToString: url]) return;
    ASSIGN(lastRecordedURL, url);

    NSDateFormatter *df = [[[NSDateFormatter alloc] init] autorelease];
    [df setDateFormat: @"yyyy-MM-dd HH:mm"];
    NSString *ts = [df stringFromDate: [NSDate date]];
    NSDictionary *entry = [NSDictionary dictionaryWithObjectsAndKeys:
        (title && [title length] > 0 ? title : url), @"title",
        url, @"url",
        (ts ? ts : @""), @"date",
        nil];
    [historyList insertObject: entry atIndex: 0];
    if ([historyList count] > 400) [historyList removeLastObject];
    [historyList writeToFile: [self historyFilePath] atomically: YES];
    [self rebuildHistoryMenu];
    if (historyWin && [historyWin isVisible]) [self refreshHistoryFilter];
}

- (void) rebuildBookmarksBar
{
    if (!bmBarView) return;
    NSArray *subs = [[bmBarView subviews] copy];
    NSUInteger si;
    for (si = 0; si < [subs count]; si++) {
        [[subs objectAtIndex: si] removeFromSuperview];
    }
    [subs release];

    CGFloat bx = 8.0;
    CGFloat maxW = [bmBarView bounds].size.width - 12.0;
    NSUInteger i;
    for (i = 0; i < [bookmarks count]; i++) {
        NSDictionary *bm = [bookmarks objectAtIndex: i];
        NSString *t = [bm objectForKey: @"title"];
        if ([t length] > 18) t = [[t substringToIndex: 16] stringByAppendingString: @".."];
        CGFloat bw = 20.0 + [t sizeWithAttributes: [NSDictionary dictionaryWithObject: [NSFont systemFontOfSize: 10.5] forKey: NSFontAttributeName]].width;
        if (bw < 52.0) bw = 52.0;
        if (bx + bw > maxW) break;
        NSButton *btn = [[[NSButton alloc] initWithFrame: NSMakeRect(bx, 2.0, bw, 20.0)] autorelease];
        [btn setTitle: t];
        [btn setFont: [NSFont systemFontOfSize: 10.5]];
        [btn setTag: (NSInteger)i];
        [btn setTarget: self];
        [btn setAction: @selector(actionOpenBookmarkBar:)];
        [bmBarView addSubview: btn];
        bx += bw + 4.0;
    }
    [bmBarView setNeedsDisplay: YES];
}

- (void) rebuildBookmarksMenu
{
    if (!bookmarksMenu) return;
    while ([bookmarksMenu numberOfItems] > 3) {
        [bookmarksMenu removeItemAtIndex: 3];
    }

    NSUInteger i;
    for (i = 0; i < [bookmarks count]; i++) {
        NSDictionary *bm = [bookmarks objectAtIndex: i];
        NSString *t = [bm objectForKey: @"title"];
        NSString *u = [bm objectForKey: @"url"];
        NSMenuItem *it = [bookmarksMenu addItemWithTitle: (t ? t : u)
                                                  action: @selector(actionOpenBookmark:)
                                           keyEquivalent: @""];
        [it setTarget: self];
        [it setRepresentedObject: u];
    }
    [self rebuildBookmarksBar];
}

- (void) rebuildHistoryMenu
{
    if (!historyMenu) return;
    while ([historyMenu numberOfItems] > 7) {
        [historyMenu removeItemAtIndex: 7];
    }
    NSUInteger maxRecent = MIN((NSUInteger)10, [historyList count]);
    NSUInteger i;
    for (i = 0; i < maxRecent; i++) {
        NSDictionary *h = [historyList objectAtIndex: i];
        NSString *t = [h objectForKey: @"title"];
        if ([t length] > 38) t = [[t substringToIndex: 35] stringByAppendingString: @"..."];
        NSMenuItem *it = [historyMenu addItemWithTitle: t action: @selector(actionOpenBookmark:) keyEquivalent: @""];
        [it setTarget: self];
        [it setRepresentedObject: [h objectForKey: @"url"]];
    }
}

- (void) rebuildSearchEngineMenu
{
    if (!searchEngineMenu) return;
    NSString *cur = [[NSUserDefaults standardUserDefaults] stringForKey: @"PuntaWebSearchEngine"];
    if (!cur || [cur length] == 0) cur = @"DuckDuckGo";
    NSInteger i;
    for (i = 0; i < [searchEngineMenu numberOfItems]; i++) {
        NSMenuItem *it = [searchEngineMenu itemAtIndex: i];
        [it setState: ([[it title] isEqualToString: cur] ? NSOnState : NSOffState)];
    }
}

- (BOOL) isURIBookmarked: (NSString *)uri
{
    if (!uri || [uri length] == 0) return NO;
    NSUInteger i;
    for (i = 0; i < [bookmarks count]; i++) {
        if ([[[bookmarks objectAtIndex: i] objectForKey: @"url"] isEqualToString: uri]) {
            return YES;
        }
    }
    return NO;
}

- (void) setupMenu
{
    NSMenu *mainMenu = [[[NSMenu alloc] initWithTitle: @"Web"] autorelease];

    /* Web */
    NSMenuItem *appItem = [mainMenu addItemWithTitle: @"Web" action: NULL keyEquivalent: @""];
    NSMenu *appMenu = [[[NSMenu alloc] initWithTitle: @"Web"] autorelease];
    NSMenuItem *infoItem = [appMenu addItemWithTitle: @"Info" action: NULL keyEquivalent: @""];
    NSMenu *infoMenu = [[[NSMenu alloc] initWithTitle: @"Info"] autorelease];
    [infoMenu addItemWithTitle: PUNTAL(@"Info Panel...", @"Info Panel...") action: @selector(actionAbout:) keyEquivalent: @""];
    [appMenu setSubmenu: infoMenu forItem: infoItem];

    NSMenuItem *engItem = [appMenu addItemWithTitle: PUNTAL(@"Search Engine", @"Search Engine") action: NULL keyEquivalent: @""];
    searchEngineMenu = [[NSMenu alloc] initWithTitle: PUNTAL(@"Search Engine", @"Search Engine")];
    NSArray *engines = [NSArray arrayWithObjects: @"DuckDuckGo", @"Google", @"Wikipedia", @"Bing", nil];
    NSUInteger ei;
    for (ei = 0; ei < [engines count]; ei++) {
        NSMenuItem *mit = [searchEngineMenu addItemWithTitle: [engines objectAtIndex: ei]
                                                      action: @selector(actionSetSearchEngine:)
                                               keyEquivalent: @""];
        [mit setTarget: self];
    }
    [self rebuildSearchEngineMenu];
    [appMenu setSubmenu: searchEngineMenu forItem: engItem];
    [appMenu addItemWithTitle: PUNTAL(@"Settings...", @"Settings...") action: @selector(actionShowSettings:) keyEquivalent: @","];
    [appMenu addItem: [NSMenuItem separatorItem]];
    [appMenu addItemWithTitle: [NSString stringWithFormat: PUNTAL(@"QuitAppFmt", @"Quit %@"), @"Web"] action: @selector(terminate:) keyEquivalent: @"q"];
    [mainMenu setSubmenu: appMenu forItem: appItem];

    /* File */
    NSMenuItem *fileItem = [mainMenu addItemWithTitle: PUNTAL(@"File", @"File") action: NULL keyEquivalent: @""];
    NSMenu *fileMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"File", @"File")] autorelease];
    [fileMenu addItemWithTitle: PUNTAL(@"New Window", @"New Window")       action: @selector(actionNewWindow:)     keyEquivalent: @"n"];
    [fileMenu addItemWithTitle: PUNTAL(@"New Tab", @"New Tab")          action: @selector(actionNewTab:)        keyEquivalent: @"t"];
    [fileMenu addItemWithTitle: PUNTAL(@"New Private Tab", @"New Private Tab")  action: @selector(actionNewPrivateTab:) keyEquivalent: @"N"];
    [fileMenu addItemWithTitle: PUNTAL(@"Close Tab", @"Close Tab")        action: @selector(actionCloseTab:)      keyEquivalent: @"w"];
    [fileMenu addItem: [NSMenuItem separatorItem]];
    [fileMenu addItemWithTitle: PUNTAL(@"Open Location...", @"Open Location...") action: @selector(actionFocusURL:)      keyEquivalent: @"l"];
    [fileMenu addItemWithTitle: PUNTAL(@"Save Page As...", @"Save Page As...")  action: @selector(actionSavePage:)      keyEquivalent: @"s"];
    [fileMenu addItemWithTitle: PUNTAL(@"Print...", @"Print...")         action: @selector(actionPrintPage:)     keyEquivalent: @"p"];
    [mainMenu setSubmenu: fileMenu forItem: fileItem];

    /* Edit */
    NSMenuItem *editItem = [mainMenu addItemWithTitle: PUNTAL(@"Edit", @"Edit") action: NULL keyEquivalent: @""];
    NSMenu *editMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"Edit", @"Edit")] autorelease];
    [editMenu addItemWithTitle: PUNTAL(@"Cut", @"Cut")             action: @selector(actionCut:)       keyEquivalent: @"x"];
    [editMenu addItemWithTitle: PUNTAL(@"Copy", @"Copy")            action: @selector(actionCopy:)      keyEquivalent: @"c"];
    [editMenu addItemWithTitle: PUNTAL(@"Paste", @"Paste")           action: @selector(actionPaste:)     keyEquivalent: @"v"];
    [editMenu addItem: [NSMenuItem separatorItem]];
    [editMenu addItemWithTitle: PUNTAL(@"Select All", @"Select All")      action: @selector(actionSelectAll:) keyEquivalent: @"a"];
    [editMenu addItem: [NSMenuItem separatorItem]];
    [editMenu addItemWithTitle: PUNTAL(@"Find in Page...", @"Find in Page...") action: @selector(actionShowFind:)  keyEquivalent: @"f"];
    [mainMenu setSubmenu: editMenu forItem: editItem];

    /* View */
    NSMenuItem *viewItem = [mainMenu addItemWithTitle: PUNTAL(@"View", @"View") action: NULL keyEquivalent: @""];
    NSMenu *viewMenu = [[[NSMenu alloc] initWithTitle: PUNTAL(@"View", @"View")] autorelease];
    [viewMenu addItemWithTitle: PUNTAL(@"Reload Page", @"Reload Page")              action: @selector(actionReload:)        keyEquivalent: @"r"];
    [viewMenu addItemWithTitle: PUNTAL(@"Stop Loading", @"Stop Loading")             action: @selector(actionStop:)          keyEquivalent: @"."];
    [viewMenu addItemWithTitle: PUNTAL(@"Mute / Unmute Tab", @"Mute / Unmute Tab")        action: @selector(actionToggleMute:)    keyEquivalent: @"m"];
    [viewMenu addItem: [NSMenuItem separatorItem]];
    [viewMenu addItemWithTitle: PUNTAL(@"Zoom In", @"Zoom In")                  action: @selector(actionZoomIn:)        keyEquivalent: @"+"];
    [viewMenu addItemWithTitle: PUNTAL(@"Zoom Out", @"Zoom Out")                 action: @selector(actionZoomOut:)       keyEquivalent: @"-"];
    [viewMenu addItemWithTitle: PUNTAL(@"Actual Size", @"Actual Size")              action: @selector(actionZoomReset:)     keyEquivalent: @"0"];
    [viewMenu addItem: [NSMenuItem separatorItem]];
    [[viewMenu addItemWithTitle: PUNTAL(@"Downloads...", @"Downloads...")             action: @selector(actionShowDownloads:) keyEquivalent: @"j"] setTarget: self];
    [[viewMenu addItemWithTitle: PUNTAL(@"View Page Source", @"View Page Source")         action: @selector(actionViewSource:)    keyEquivalent: @"u"] setTarget: self];
    [[viewMenu addItemWithTitle: PUNTAL(@"Developer JS Console...", @"Developer JS Console...")  action: @selector(actionShowConsole:)   keyEquivalent: @"I"] setTarget: self];
    [mainMenu setSubmenu: viewMenu forItem: viewItem];

    /* History */
    NSMenuItem *histItem = [mainMenu addItemWithTitle: PUNTAL(@"History", @"History") action: NULL keyEquivalent: @""];
    historyMenu = [[NSMenu alloc] initWithTitle: PUNTAL(@"History", @"History")];
    [historyMenu addItemWithTitle: PUNTAL(@"Back", @"Back")                    action: @selector(actionBack:)            keyEquivalent: @"["];
    [historyMenu addItemWithTitle: PUNTAL(@"Forward", @"Forward")                 action: @selector(actionForward:)         keyEquivalent: @"]"];
    [historyMenu addItemWithTitle: PUNTAL(@"Home", @"Home")                    action: @selector(actionHome:)            keyEquivalent: @"H"];
    [historyMenu addItemWithTitle: PUNTAL(@"Reopen Closed Tab", @"Reopen Closed Tab")       action: @selector(actionReopenClosedTab:) keyEquivalent: @"T"];
    [historyMenu addItem: [NSMenuItem separatorItem]];
    [[historyMenu addItemWithTitle: PUNTAL(@"Show Full History...", @"Show Full History...")    action: @selector(actionShowHistory:)     keyEquivalent: @"h"] setTarget: self];
    [[historyMenu addItemWithTitle: PUNTAL(@"Clear Browsing Data...", @"Clear Browsing Data...")  action: @selector(actionClearBrowsingData:) keyEquivalent: @""] setTarget: self];
    [self rebuildHistoryMenu];
    [mainMenu setSubmenu: historyMenu forItem: histItem];

    /* Bookmarks */
    NSMenuItem *bmItem = [mainMenu addItemWithTitle: PUNTAL(@"Bookmarks", @"Bookmarks") action: NULL keyEquivalent: @""];
    bookmarksMenu = [[NSMenu alloc] initWithTitle: PUNTAL(@"Bookmarks", @"Bookmarks")];
    [[bookmarksMenu addItemWithTitle: PUNTAL(@"Bookmark This Page", @"Bookmark This Page") action: @selector(actionToggleBookmark:)  keyEquivalent: @"d"] setTarget: self];
    [[bookmarksMenu addItemWithTitle: PUNTAL(@"Manage Bookmarks...", @"Manage Bookmarks...")  action: @selector(actionManageBookmarks:) keyEquivalent: @""] setTarget: self];
    [bookmarksMenu addItem: [NSMenuItem separatorItem]];
    [self rebuildBookmarksMenu];
    [mainMenu setSubmenu: bookmarksMenu forItem: bmItem];

    [NSApp setMainMenu: mainMenu];
}

- (PuntaWebView *) activeWebView
{
    if ([tabs count] == 0) return nil;
    if (activeTabIndex >= [tabs count]) activeTabIndex = [tabs count] - 1;
    return [tabs objectAtIndex: activeTabIndex];
}

- (void) syncUIWithActiveTab
{
    PuntaWebView *wv = [self activeWebView];
    if (!wv) return;

    NSString *uri = [wv currentURI];
    NSString *title = [wv currentTitle];
    if (uri && [uri length] > 0) {
        [urlField setStringValue: uri];
    }
    if (secBtn) {
        if ([uri hasPrefix: @"https://"]) {
            [secBtn setKind: PuntaWebBtnSecHTTPS];
            [secBtn setToolTip: PUNTAL(@"Secure HTTPS connection", @"Secure HTTPS connection")];
        } else if ([uri hasPrefix: @"http://"]) {
            [secBtn setKind: PuntaWebBtnSecHTTP];
            [secBtn setToolTip: PUNTAL(@"Not secure (unencrypted HTTP)", @"Not secure (unencrypted HTTP)")];
        } else {
            [secBtn setKind: PuntaWebBtnSecLocal];
            [secBtn setToolTip: PUNTAL(@"Local / internal page", @"Local / internal page")];
        }
    }
    if (muteBtn) {
        [muteBtn setKind: ([wv isMuted] ? PuntaWebBtnMuted : PuntaWebBtnSound)];
        [muteBtn setToolTip: ([wv isMuted] ? @"Unmute Tab" : @"Mute Tab")];
    }
    [win setTitle: [NSString stringWithFormat: @"%@%@ — Web",
        ([wv isPrivate] ? @"[Private] " : @""),
        (title ? title : @"Web")]];
    [bookmarkBtn setKind: ([self isURIBookmarked: uri] ? PuntaWebBtnStarFilled : PuntaWebBtnStarEmpty)];
    [tabBar setTabs: tabs activeIndex: activeTabIndex progress: [wv loadProgress]];
}

- (void) selectTabAtIndex: (NSUInteger)idx
{
    if (idx >= [tabs count]) return;
    if (isHTML5Fullscreen && fullscreenTab && [tabs objectAtIndex: idx] != fullscreenTab) {
        [self _exitHTML5FullscreenNotifyDOM: YES];
    }
    activeTabIndex = idx;

    NSUInteger i;
    for (i = 0; i < [tabs count]; i++) {
        PuntaWebView *wv = [tabs objectAtIndex: i];
        BOOL isAct = (i == activeTabIndex);
        [wv setHidden: !isAct];
        [wv setTabActive: isAct];
        if (isAct) {
            [wv setFrame: [webContainer bounds]];
            [win makeFirstResponder: wv];
            [wv redrawCurrentEGLImage];
        }
    }
    [self syncUIWithActiveTab];
}

- (void) addNewTabWithURL: (NSString *)url ephemeral: (BOOL)priv
{
    PuntaWebView *wv = [[[PuntaWebView alloc] initWithFrame: [webContainer bounds] ephemeral: priv] autorelease];
    [wv setDelegate: self];
    [wv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
    [webContainer addSubview: wv];
    [tabs addObject: wv];

    [self selectTabAtIndex: [tabs count] - 1];
    [wv loadURLString: (url ? url : HOME_URL)];
}

- (void) addNewTabWithURL: (NSString *)url
{
    [self addNewTabWithURL: url ephemeral: NO];
}

- (void) closeTabAtIndex: (NSUInteger)idx
{
    if ([tabs count] <= 1 || idx >= [tabs count]) return;
    PuntaWebView *wv = [[[tabs objectAtIndex: idx] retain] autorelease];
    NSString *u = [wv currentURI];
    if (![wv isPrivate] && u && [u length] > 0) {
        [closedTabURLs addObject: u];
        if ([closedTabURLs count] > 20) [closedTabURLs removeObjectAtIndex: 0];
    }
    if (isHTML5Fullscreen && wv == fullscreenTab) {
        [self _exitHTML5FullscreenNotifyDOM: YES];
    }
    if ([win firstResponder] == wv) {
        [win makeFirstResponder: nil];
    }
    [wv setDelegate: nil];
    [wv findFinish];
    [wv removeFromSuperview];
    [wv shutdown];
    [tabs removeObjectAtIndex: idx];

    if (idx < activeTabIndex && activeTabIndex > 0) {
        activeTabIndex--;
    } else if (activeTabIndex >= [tabs count]) {
        activeTabIndex = [tabs count] - 1;
    }
    [self selectTabAtIndex: activeTabIndex];
}

- (void) _exitHTML5FullscreenNotifyDOM: (BOOL)notifyDOM
{
    if (!isHTML5Fullscreen) return;
    PuntaWebView *prevFsTab = fullscreenTab;
    isHTML5Fullscreen = NO;
    fullscreenTab = nil;
    if (notifyDOM && prevFsTab) {
        [prevFsTab exitDOMFullscreen];
    }
    if (!win) return;
    NSArray *subs = [[win contentView] subviews];
    NSUInteger si;
    for (si = 0; si < [subs count]; si++) {
        NSView *sv = [subs objectAtIndex: si];
        if (sv == webContainer) continue;
        if (sv == findBar) {
            [sv setHidden: !findBarVisible];
        } else {
            [sv setHidden: NO];
        }
    }
    puntaWebSetWindowFullscreen(win, NO);
    [self _layoutWebContainer];
}

- (void) handleCSSFullscreenMessage: (NSNumber *)num
{
    PuntaWebView *wv = [self activeWebView];
    if (wv) {
        [wv applyCSSFullscreen: [num boolValue]];
    }
}

- (void) webView: (PuntaWebView *)wv didChangeFullscreen: (BOOL)fs
{
    if (!win) return;
    if (fs) {
        if (wv != [self activeWebView]) return;
        fullscreenTab = wv;
        if (isHTML5Fullscreen) return;
        isHTML5Fullscreen = YES;
        NSArray *subs = [[win contentView] subviews];
        NSUInteger si;
        for (si = 0; si < [subs count]; si++) {
            NSView *sv = [subs objectAtIndex: si];
            if (sv == webContainer) continue;
            [sv setHidden: YES];
        }
        puntaWebSetWindowFullscreen(win, YES);
        [self _layoutWebContainer];
    } else {
        if (!isHTML5Fullscreen) return;
        if (fullscreenTab && wv != fullscreenTab) return;
        [self _exitHTML5FullscreenNotifyDOM: NO];
    }
}

- (void) _layoutWebContainer
{
    NSRect b = [[win contentView] bounds];
    if (isHTML5Fullscreen) {
        [findBar setHidden: YES];
        [webContainer setFrame: b];
        [[self activeWebView] setFrame: [webContainer bounds]];
        if (gWebUseEGL && win) {
            puntaWebSyncEGLSurface(win, 0, 0, (int)b.size.width, (int)b.size.height);
            [[self activeWebView] redrawCurrentEGLImage];
        }
        return;
    }
    CGFloat topY = b.size.height - HEADER_HEIGHT;
    if (findBarVisible) {
        [findBar setFrame: NSMakeRect(0.0, topY - FINDBAR_HEIGHT, b.size.width, FINDBAR_HEIGHT)];
        [findBar setHidden: NO];
        [webContainer setFrame: NSMakeRect(0.0, 0.0, b.size.width, topY - FINDBAR_HEIGHT)];
    } else {
        [findBar setHidden: YES];
        [webContainer setFrame: NSMakeRect(0.0, 0.0, b.size.width, topY)];
    }
    [[self activeWebView] setFrame: [webContainer bounds]];
    if (gWebUseEGL && win) {
        int ex = 0;
        int ey = (int)(HEADER_HEIGHT + (findBarVisible ? FINDBAR_HEIGHT : 0.0));
        int ew = (int)[webContainer bounds].size.width;
        int eh = (int)[webContainer bounds].size.height;
        puntaWebSyncEGLSurface(win, ex, ey, ew, eh);
        [[self activeWebView] redrawCurrentEGLImage];
    }
}

- (void) _pumpSharedGLib: (NSTimer *)t
{
    NSTimeInterval start = [NSDate timeIntervalSinceReferenceDate];
    int limit = 256;
    while (limit-- > 0 && g_main_context_iteration(NULL, FALSE)) {
        if (([NSDate timeIntervalSinceReferenceDate] - start) > 0.010) break;
    }
    PuntaWebView *awv = [self activeWebView];
    if (awv) [awv flushPendingFrame];
}

- (void) _sleepIdleTabs: (NSTimer *)t
{
    if ([tabs count] <= 1) return;
    unsigned int ramMB = puntaSystemRAMMB();
    BOOL lowRAM = (ramMB <= 1024);
    NSTimeInterval idleLimit = lowRAM ? 25.0 : 180.0;
    NSUInteger keepWarm = lowRAM ? 1 : 3;
    if (!lowRAM && [tabs count] <= keepWarm) return;

    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    NSUInteger i;
    for (i = 0; i < [tabs count]; i++) {
        if (i == activeTabIndex) continue;
        PuntaWebView *wv = [tabs objectAtIndex: i];
        if (![wv isSleeping] && (now - [wv lastActiveTime]) >= idleLimit) {
            [wv suspendToSleep];
        }
    }
}

- (void) applicationDidFinishLaunching: (NSNotification *)notif
{
    tabs = [[NSMutableArray alloc] init];
    closedTabURLs = [[NSMutableArray alloc] init];
    suggestItems = [[NSMutableArray alloc] init];
    gDownloadDelegate = self;
    gWebMainController = self;

    glibPumpTimer = [NSTimer scheduledTimerWithTimeInterval: 0.016
                                                     target: self
                                                   selector: @selector(_pumpSharedGLib:)
                                                   userInfo: nil
                                                    repeats: YES];
    [[NSRunLoop currentRunLoop] addTimer: glibPumpTimer forMode: NSEventTrackingRunLoopMode];

    [NSTimer scheduledTimerWithTimeInterval: 15.0
                                     target: self
                                   selector: @selector(_sleepIdleTabs:)
                                   userInfo: nil
                                    repeats: YES];

    [self loadBookmarks];
    [self loadHistory];
    [self setupMenu];
    [self ensureMainWindow];
}

- (void) ensureMainWindow
{
    if (win) {
        [NSApp activateIgnoringOtherApps: YES];
        [win makeKeyAndOrderFront: nil];
        return;
    }

    NSRect sr = puntaLiveScreenFrame();
    CGFloat w = 920.0, h = 640.0;
    if (w > sr.size.width - 20.0) w = sr.size.width - 20.0;
    if (h > sr.size.height - 60.0) h = sr.size.height - 60.0;
    win = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(floor(NSMidX(sr) - w * 0.5), floor(NSMidY(sr) - h * 0.5), w, h)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask |
                             NSMiniaturizableWindowMask | NSResizableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
    [win setTitle: @"Web"];
    [win setMinSize: NSMakeSize(560.0, 360.0)];
    [win setAcceptsMouseMovedEvents: YES];
    [win setReleasedWhenClosed: YES];
    [win setDelegate: (id)self];

    NSView *cv = [win contentView];
    CGFloat ty = h - TOOLBAR_HEIGHT + 5.0;

    /* Simgesel Araç Çubuğu Butonları */
    PuntaWebToolBtn *backBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(8.0, ty, 26.0, 26.0)
                                                              kind: PuntaWebBtnBack target: self action: @selector(actionBack:)] autorelease];
    [backBtn setToolTip: PUNTAL(@"Back", @"Back")];
    [backBtn setAutoresizingMask: NSViewMinYMargin];

    PuntaWebToolBtn *fwdBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(36.0, ty, 26.0, 26.0)
                                                             kind: PuntaWebBtnForward target: self action: @selector(actionForward:)] autorelease];
    [fwdBtn setToolTip: PUNTAL(@"Forward", @"Forward")];
    [fwdBtn setAutoresizingMask: NSViewMinYMargin];

    PuntaWebToolBtn *relBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(64.0, ty, 26.0, 26.0)
                                                             kind: PuntaWebBtnReload target: self action: @selector(actionReload:)] autorelease];
    [relBtn setToolTip: PUNTAL(@"Reload", @"Reload")];
    [relBtn setAutoresizingMask: NSViewMinYMargin];

    PuntaWebToolBtn *stopBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(92.0, ty, 26.0, 26.0)
                                                              kind: PuntaWebBtnStop target: self action: @selector(actionStop:)] autorelease];
    [stopBtn setToolTip: PUNTAL(@"Stop", @"Stop")];
    [stopBtn setAutoresizingMask: NSViewMinYMargin];

    PuntaWebToolBtn *homeBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(120.0, ty, 26.0, 26.0)
                                                              kind: PuntaWebBtnHome target: self action: @selector(actionHome:)] autorelease];
    [homeBtn setToolTip: PUNTAL(@"Home", @"Home")];
    [homeBtn setAutoresizingMask: NSViewMinYMargin];

    /* HTTPS Güvenlik Kilidi */
    secBtn = [[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(150.0, ty, 26.0, 26.0)
                                             kind: PuntaWebBtnSecHTTPS target: self action: @selector(actionShowSecurityInfo:)];
    [secBtn setToolTip: @"HTTPS"];
    [secBtn setAutoresizingMask: NSViewMinYMargin];

    /* Adres Çubuğu */
    urlField = [[NSTextField alloc] initWithFrame: NSMakeRect(180.0, ty + 1.0, w - 306.0, 24.0)];
    [urlField setStringValue: HOME_URL];
    [urlField setTarget: self];
    [urlField setAction: @selector(actionGo:)];
    [urlField setDelegate: self];
    [urlField setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

    /* Yer İmi, Git, Ses, İndirmeler (Simgesel) */
    bookmarkBtn = [[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(w - 122.0, ty, 26.0, 26.0)
                                                  kind: PuntaWebBtnStarEmpty target: self action: @selector(actionToggleBookmark:)];
    [bookmarkBtn setToolTip: PUNTAL(@"Bookmark", @"Bookmark")];
    [bookmarkBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    PuntaWebToolBtn *goBtn = [[[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(w - 94.0, ty, 26.0, 26.0)
                                                            kind: PuntaWebBtnGo target: self action: @selector(actionGo:)] autorelease];
    [goBtn setToolTip: PUNTAL(@"Go", @"Go")];
    [goBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    muteBtn = [[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(w - 64.0, ty, 26.0, 26.0)
                                              kind: PuntaWebBtnSound target: self action: @selector(actionToggleMute:)];
    [muteBtn setToolTip: PUNTAL(@"Mute / Unmute", @"Mute / Unmute")];
    [muteBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    dlBtn = [[PuntaWebToolBtn alloc] initWithFrame: NSMakeRect(w - 34.0, ty, 26.0, 26.0)
                                            kind: PuntaWebBtnDownloads target: self action: @selector(actionToggleDownloadsPopover:)];
    [dlBtn setToolTip: PUNTAL(@"Downloads (Ctrl+J)", @"Downloads (Ctrl+J)")];
    [dlBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

    /* Yer İmi Çubuğu */
    bmBarView = [[NSView alloc] initWithFrame: NSMakeRect(0.0, h - TOOLBAR_HEIGHT - BMBAR_HEIGHT, w, BMBAR_HEIGHT)];
    [bmBarView setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

    /* Sekme Çubuğu */
    tabBar = [[PuntaTabBarView alloc] initWithFrame: NSMakeRect(0.0, h - HEADER_HEIGHT, w, TABBAR_HEIGHT)];
    [tabBar setDelegate: self];
    [tabBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

    /* Sayfa İçi Arama Çubuğu (Find Bar) */
    findBar = [[NSView alloc] initWithFrame: NSMakeRect(0.0, h - HEADER_HEIGHT - FINDBAR_HEIGHT, w, FINDBAR_HEIGHT)];
    [findBar setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
    [findBar setHidden: YES];

    NSTextField *flbl = [[[NSTextField alloc] initWithFrame: NSMakeRect(10.0, 5.0, 38.0, 18.0)] autorelease];
    [flbl setStringValue: PUNTAL(@"Find:", @"Find:")]; [flbl setBezeled: NO]; [flbl setDrawsBackground: NO]; [flbl setEditable: NO];
    findField = [[NSTextField alloc] initWithFrame: NSMakeRect(50.0, 3.0, 220.0, 22.0)];
    [findField setTarget: self]; [findField setAction: @selector(actionFindNext:)];
    [findField setDelegate: self];

    NSButton *fPrev = [[[NSButton alloc] initWithFrame: NSMakeRect(276.0, 3.0, 28.0, 22.0)] autorelease];
    [fPrev setTitle: @"<"]; [fPrev setTarget: self]; [fPrev setAction: @selector(actionFindPrev:)];
    NSButton *fNext = [[[NSButton alloc] initWithFrame: NSMakeRect(306.0, 3.0, 28.0, 22.0)] autorelease];
    [fNext setTitle: @">"]; [fNext setTarget: self]; [fNext setAction: @selector(actionFindNext:)];
    findMatchLabel = [[NSTextField alloc] initWithFrame: NSMakeRect(342.0, 5.0, 120.0, 18.0)];
    [findMatchLabel setStringValue: @""]; [findMatchLabel setBezeled: NO]; [findMatchLabel setDrawsBackground: NO]; [findMatchLabel setEditable: NO];
    NSButton *fClose = [[[NSButton alloc] initWithFrame: NSMakeRect(w - 34.0, 3.0, 26.0, 22.0)] autorelease];
    [fClose setTitle: @"X"]; [fClose setTarget: self]; [fClose setAction: @selector(actionCloseFind:)];
    [fClose setAutoresizingMask: NSViewMinXMargin];

    [findBar addSubview: flbl];
    [findBar addSubview: findField];
    [findBar addSubview: fPrev];
    [findBar addSubview: fNext];
    [findBar addSubview: findMatchLabel];
    [findBar addSubview: fClose];

    /* Web İçerik Kapsayıcısı */
    webContainer = [[NSView alloc] initWithFrame: NSMakeRect(0.0, 0.0, w, h - HEADER_HEIGHT)];
    [webContainer setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];

    [cv addSubview: backBtn];
    [cv addSubview: fwdBtn];
    [cv addSubview: relBtn];
    [cv addSubview: stopBtn];
    [cv addSubview: homeBtn];
    [cv addSubview: secBtn];
    [cv addSubview: urlField];
    [cv addSubview: bookmarkBtn];
    [cv addSubview: goBtn];
    [cv addSubview: muteBtn];
    [cv addSubview: dlBtn];
    [cv addSubview: bmBarView];
    [cv addSubview: tabBar];
    [cv addSubview: findBar];
    [cv addSubview: webContainer];

    [self rebuildBookmarksBar];
    [win makeKeyAndOrderFront: nil];
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSArray *recTabs = [ud arrayForKey: @"PuntaWebRecoveryTabs"];
    NSInteger recAct = [ud integerForKey: @"PuntaWebRecoveryActive"];
    if (recTabs && [recTabs count] > 0) {
        [ud removeObjectForKey: @"PuntaWebRecoveryTabs"];
        [ud removeObjectForKey: @"PuntaWebRecoveryActive"];
        [ud synchronize];
        NSUInteger ri;
        for (ri = 0; ri < [recTabs count]; ri++) {
            NSString *u = [recTabs objectAtIndex: ri];
            if ([u isKindOfClass: [NSString class]] && [u length] > 0) {
                [self addNewTabWithURL: u ephemeral: NO];
            }
        }
        if ([tabs count] == 0) {
            [self addNewTabWithURL: puntaWebHomeURL() ephemeral: NO];
        } else if (recAct >= 0 && (NSUInteger)recAct < [tabs count]) {
            [self selectTabAtIndex: (NSUInteger)recAct];
        }
    } else {
        [self addNewTabWithURL: puntaWebHomeURL() ephemeral: NO];
    }
}

- (void) webViewDidEncounterPersistentEGLFailure
{
    if (gWebEGLRestarting) return;
    gWebEGLRestarting = YES;
    [self _exitHTML5FullscreenNotifyDOM: NO];

    NSMutableArray *urls = [NSMutableArray array];
    NSUInteger i;
    NSInteger savedActive = 0;
    for (i = 0; i < [tabs count]; i++) {
        PuntaWebView *wv = [tabs objectAtIndex: i];
        if ([wv isPrivate]) continue;
        NSString *u = [wv currentURI];
        if (!u || [u length] == 0) u = puntaWebHomeURL();
        if (i == activeTabIndex) savedActive = (NSInteger)[urls count];
        [urls addObject: u];
    }
    if ([urls count] > 0) {
        NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
        [ud setObject: urls forKey: @"PuntaWebRecoveryTabs"];
        [ud setInteger: savedActive forKey: @"PuntaWebRecoveryActive"];
        [ud synchronize];
    }
    for (i = 0; i < [tabs count]; i++) {
        [[tabs objectAtIndex: i] shutdown];
    }
    puntaWebDestroyEGLSurface();
    /* İlk süreçte uygulamanın kendisinin koyduğu GPU/VA-API ortam değerlerini temizle ki
     * yazılım modunda yeniden başlarken Skia CPU ve GStreamer rank yeniden doğru hesaplansın
     * (kullanıcının dışarıdan verdiği özel ayarlar korunur). */
    if (gWebSetSkiaCPUEnv) unsetenv("WEBKIT_SKIA_ENABLE_CPU_RENDERING");
    if (gWebSetGstRankEnv) unsetenv("GST_PLUGIN_FEATURE_RANK");
    setenv("PUNTA_WEB_SOFTWARE", "1", 1);
    char exePath[512];
    ssize_t n = readlink("/proc/self/exe", exePath, sizeof(exePath) - 1);
    const char *prog = (n > 0) ? (exePath[n] = '\0', exePath) : (gWebArgv0[0] ? gWebArgv0 : "Web");
    char *const newArgv[] = { (char *)prog, NULL };
    execv(prog, newArgv);
    _exit(1);
}

- (void) windowDidResize: (NSNotification *)notif
{
    if ([notif object] == win) {
        [self rebuildBookmarksBar];
        [self _layoutWebContainer];
    }
}

/* Delegate Çağrıları */
- (void) webViewDidUpdate: (PuntaWebView *)wv
{
    if (wv == [self activeWebView]) {
        [self syncUIWithActiveTab];
    } else {
        [tabBar setTabs: tabs activeIndex: activeTabIndex progress: [[self activeWebView] loadProgress]];
    }
    if (![wv isPrivate] && [wv loadProgress] >= 0.99) {
        [self recordHistoryURL: [wv currentURI] title: [wv currentTitle]];
    }
}

- (void) webView: (PuntaWebView *)wv openNewTabWithURL: (NSString *)url
{
    [self addNewTabWithURL: url ephemeral: [wv isPrivate]];
}

- (void) webViewDownloadStatus: (NSString *)statusText
{
    [win setTitle: [NSString stringWithFormat: @"%@ — Web", statusText]];
}

- (void) _syncDownloadIndicator
{
    NSInteger activeCnt = 0;
    double sumProg = 0.0;
    if (gDownloads) {
        NSUInteger i;
        for (i = 0; i < [gDownloads count]; i++) {
            NSDictionary *d = [gDownloads objectAtIndex: i];
            NSString *st = [d objectForKey: @"status"] ?: @"";
            if ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"]) {
                activeCnt++;
                sumProg += [[d objectForKey: @"progress"] doubleValue];
            }
        }
    }
    if (dlBtn) {
        [dlBtn setDownloadProgress: (activeCnt > 0 ? (sumProg / (double)activeCnt) : 0.0)
                       activeCount: activeCnt];
    }
    if (dlPopoverView && dlPopoverWin && [dlPopoverWin isVisible]) {
        [dlPopoverView setNeedsDisplay: YES];
    }
}

- (void) closeDownloadsPopover
{
    if (dlPopoverWin) {
        [dlPopoverWin orderOut: nil];
    }
}

- (void) actionToggleDownloadsPopover: (id)sender
{
    if (dlPopoverWin && [dlPopoverWin isVisible]) {
        [self closeDownloadsPopover];
        return;
    }
    NSUInteger cnt = gDownloads ? MIN((NSUInteger)5, [gDownloads count]) : 0;
    CGFloat popW = 340.0;
    CGFloat popH = (cnt == 0) ? 116.0 : (66.0 + (CGFloat)cnt * 54.0);
    NSRect wf = [win frame];
    NSRect bf = dlBtn ? [dlBtn frame] : NSMakeRect(wf.size.width - 34.0, wf.size.height - 30.0, 26.0, 26.0);
    CGFloat px = wf.origin.x + NSMaxX(bf) - popW;
    CGFloat py = wf.origin.y + bf.origin.y - popH - 4.0;
    NSRect sr = puntaLiveScreenFrame();
    if (px < sr.origin.x + 6.0) px = sr.origin.x + 6.0;
    if (py < sr.origin.y + 6.0) py = sr.origin.y + 6.0;

    if (!dlPopoverWin) {
        dlPopoverWin = [[PuntaWebPopoverWindow alloc]
            initWithContentRect: NSMakeRect(px, py, popW, popH)
                      styleMask: NSBorderlessWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [dlPopoverWin setLevel: NSPopUpMenuWindowLevel];
        [dlPopoverWin setReleasedWhenClosed: NO];
        [dlPopoverWin setDelegate: self];
        dlPopoverView = [[PuntaWebDownloadsPopoverView alloc] initWithFrame: NSMakeRect(0, 0, popW, popH)];
        [dlPopoverView setDelegate: self];
        [dlPopoverWin setContentView: dlPopoverView];
    } else {
        [dlPopoverWin setFrame: NSMakeRect(px, py, popW, popH) display: NO];
        [dlPopoverView setFrame: NSMakeRect(0, 0, popW, popH)];
    }
    [dlPopoverView setNeedsDisplay: YES];
    [dlPopoverWin makeKeyAndOrderFront: nil];
}

- (void) popoverOpenDownloadsFolder
{
    [self closeDownloadsPopover];
    [self actionRevealDownloadsDir: nil];
}

- (void) popoverRevealDownloadAtIndex: (NSNumber *)idxNum
{
    [self closeDownloadsPopover];
    NSInteger r = [idxNum integerValue];
    NSString *targetDir = nil;
    if (gDownloads && r >= 0 && r < (NSInteger)[gDownloads count]) {
        NSString *p = [[gDownloads objectAtIndex: (NSUInteger)r] objectForKey: @"path"];
        if (p && [p length] > 0) {
            targetDir = [p stringByDeletingLastPathComponent];
        }
    }
    if (!targetDir || [targetDir length] == 0) {
        [self actionRevealDownloadsDir: nil];
        return;
    }
    [[NSDistributedNotificationCenter defaultCenter]
        postNotificationName: @"PuntaOpenPath"
                      object: targetDir];
}

- (void) popoverShowAllDownloads
{
    [self closeDownloadsPopover];
    [self actionShowDownloads: nil];
}

- (void) popoverCancelDownloadAtIndex: (NSNumber *)idxNum
{
    NSInteger r = [idxNum integerValue];
    if (gDownloads && r >= 0 && r < (NSInteger)[gDownloads count]) {
        NSMutableDictionary *d = [gDownloads objectAtIndex: (NSUInteger)r];
        [d setObject: @"Cancelled" forKey: @"status"];
        WebKitDownload *dl = (WebKitDownload *)[[d objectForKey: @"ptr"] pointerValue];
        if (dl) webkit_download_cancel(dl);
        [self _syncDownloadIndicator];
        if (downloadsTable) [downloadsTable reloadData];
    }
}

- (void) popoverPauseResumeDownloadAtIndex: (NSNumber *)idxNum
{
    NSInteger r = [idxNum integerValue];
    if (!gDownloads || r < 0 || r >= (NSInteger)[gDownloads count]) return;
    NSMutableDictionary *d = [gDownloads objectAtIndex: (NSUInteger)r];
    NSString *st = [d objectForKey: @"status"] ?: @"";
    if ([st isEqualToString: @"Downloading"] || [st isEqualToString: @"Starting"]) {
        [d setObject: @"Paused" forKey: @"status"];
        WebKitDownload *dl = (WebKitDownload *)[[d objectForKey: @"ptr"] pointerValue];
        if (dl) webkit_download_cancel(dl);
        [self _syncDownloadIndicator];
        if (downloadsTable) [downloadsTable reloadData];
    } else if ([st isEqualToString: @"Paused"]) {
        NSString *u = [d objectForKey: @"url"];
        PuntaWebView *wv = [self activeWebView];
        if (u && [u length] > 0 && wv) {
            [gDownloads removeObjectAtIndex: (NSUInteger)r];
            [wv downloadURI: u];
            [self _syncDownloadIndicator];
            if (downloadsTable) [downloadsTable reloadData];
        }
    }
}

- (void) windowDidResignKey: (NSNotification *)note
{
    if ([note object] == dlPopoverWin) {
        [self closeDownloadsPopover];
    }
}

- (void) webViewDownloadStarted
{
    [self _syncDownloadIndicator];
}

- (void) webViewDownloadsUpdated
{
    [self _syncDownloadIndicator];
    if (downloadsTable) [downloadsTable reloadData];
}

- (void) webView: (PuntaWebView *)wv didUpdateFindMatches: (int)count
{
    if (wv == [self activeWebView] && findMatchLabel) {
        [findMatchLabel setStringValue: [NSString stringWithFormat: @"%d matches", count]];
    }
}

- (void) webView: (PuntaWebView *)wv didReceiveConsoleLog: (NSString *)msg
{
    (void)wv;
    if (consoleText) {
        NSString *line = [NSString stringWithFormat: @"< %@\n", (msg ? msg : @"")];
        NSTextStorage *ts = [consoleText textStorage];
        [ts appendAttributedString: [[[NSAttributedString alloc] initWithString: line] autorelease]];
        [consoleText scrollRangeToVisible: NSMakeRange([ts length], 0)];
    }
}

- (void) webView: (PuntaWebView *)wv didFinishSourceHTML: (NSString *)html action: (NSString *)act
{
    if ([act isEqualToString: @"save"]) {
        NSSavePanel *sp = [NSSavePanel savePanel];
        [sp setAllowedFileTypes: [NSArray arrayWithObject: @"html"]];
        if ([sp runModal] == NSOKButton && [sp filename]) {
            [(html ? html : @"") writeToFile: [sp filename] atomically: YES encoding: NSUTF8StringEncoding error: NULL];
        }
    } else if ([act isEqualToString: @"print"]) {
        NSString *tmpHtml = [puntaRuntimeDir() stringByAppendingPathComponent: @"web_print.html"];
        [(html ? html : @"") writeToFile: tmpHtml atomically: YES encoding: NSUTF8StringEncoding error: NULL];
        NSAlert *al = [[[NSAlert alloc] init] autorelease];
        [al setMessageText: PUNTAL(@"Print Page", @"Print Page")];
        [al setInformativeText: [NSString stringWithFormat: @"Page exported to %@.\nSend to default CUPS printer?", tmpHtml]];
        [al addButtonWithTitle: @"Print (CUPS)"];
        [al addButtonWithTitle: @"Cancel"];
        if ([al runModal] == NSAlertFirstButtonReturn) {
            NSString *cmd = [NSString stringWithFormat: @"lp -- %@ >/dev/null 2>&1 &", puntaShellQuote(tmpHtml)];
            system([cmd UTF8String]);
        }
    } else {
        NSWindow *sw = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(120, 120, 680, 480)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [sw setTitle: [NSString stringWithFormat: @"Page Source — %@", ([wv currentURI] ?: @"")]];
        [sw setReleasedWhenClosed: YES];
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: [[sw contentView] bounds]] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        NSTextView *tv = [[[NSTextView alloc] initWithFrame: [[sv contentView] bounds]] autorelease];
        [tv setEditable: NO];
        [tv setFont: [NSFont userFixedPitchFontOfSize: 11.5]];
        [tv setString: (html ? html : @"")];
        [sv setDocumentView: tv];
        [[sw contentView] addSubview: sv];
        [sw makeKeyAndOrderFront: nil];
    }
}

- (void) webViewShortcutAction: (NSString *)actName arg: (NSInteger)arg
{
    if ([actName isEqualToString: @"find"]) [self actionShowFind: nil];
    else if ([actName isEqualToString: @"history"]) [self actionShowHistory: nil];
    else if ([actName isEqualToString: @"downloads"]) [self actionShowDownloads: nil];
    else if ([actName isEqualToString: @"source"]) [self actionViewSource: nil];
    else if ([actName isEqualToString: @"save"]) [self actionSavePage: nil];
    else if ([actName isEqualToString: @"print"]) [self actionPrintPage: nil];
    else if ([actName isEqualToString: @"console"]) [self actionShowConsole: nil];
    else if ([actName isEqualToString: @"reopenTab"]) [self actionReopenClosedTab: nil];
    else if ([actName isEqualToString: @"privateTab"]) [self actionNewPrivateTab: nil];
    else if ([actName isEqualToString: @"reload"]) [self actionReload: nil];
    else if ([actName isEqualToString: @"exitFullscreen"]) [self _exitHTML5FullscreenNotifyDOM: YES];
    else if ([actName isEqualToString: @"nextTab"] && [tabs count] > 1) {
        [self selectTabAtIndex: (activeTabIndex + 1) % [tabs count]];
    } else if ([actName isEqualToString: @"prevTab"] && [tabs count] > 1) {
        [self selectTabAtIndex: (activeTabIndex == 0 ? [tabs count] - 1 : activeTabIndex - 1)];
    } else if ([actName isEqualToString: @"selectTab"] && arg >= 0 && arg < (NSInteger)[tabs count]) {
        [self selectTabAtIndex: (NSUInteger)arg];
    }
}

/* URL Otomatik Öneri & Find Bar Metin Değişimi */
- (void) controlTextDidChange: (NSNotification *)notif
{
    id obj = [notif object];
    if (obj == findField) {
        [[self activeWebView] findText: [findField stringValue]];
        return;
    }
    if (obj == historyFilterField) {
        [self refreshHistoryFilter];
        return;
    }
    if (obj == urlField) {
        NSString *q = [[urlField stringValue] lowercaseString];
        [suggestItems removeAllObjects];
        if ([q length] >= 1) {
            NSMutableSet *seen = [NSMutableSet set];
            NSUInteger i;
            for (i = 0; i < [bookmarks count] && [suggestItems count] < 8; i++) {
                NSDictionary *b = [bookmarks objectAtIndex: i];
                NSString *u = [b objectForKey: @"url"];
                NSString *t = [b objectForKey: @"title"];
                if (([[u lowercaseString] rangeOfString: q].location != NSNotFound ||
                     [[t lowercaseString] rangeOfString: q].location != NSNotFound) &&
                    ![seen containsObject: u]) {
                    [seen addObject: u];
                    [suggestItems addObject: b];
                }
            }
            for (i = 0; i < [historyList count] && [suggestItems count] < 10; i++) {
                NSDictionary *h = [historyList objectAtIndex: i];
                NSString *u = [h objectForKey: @"url"];
                NSString *t = [h objectForKey: @"title"];
                if (([[u lowercaseString] rangeOfString: q].location != NSNotFound ||
                     [[t lowercaseString] rangeOfString: q].location != NSNotFound) &&
                    ![seen containsObject: u]) {
                    [seen addObject: u];
                    [suggestItems addObject: h];
                }
            }
        }
        if ([suggestItems count] > 0) {
            NSRect ur = [urlField frame];
            NSPoint pt = [win convertBaseToScreen: ur.origin];
            CGFloat sh = MIN(180.0, (CGFloat)[suggestItems count] * 22.0 + 4.0);
            if (!suggestWin) {
                suggestWin = [[NSWindow alloc]
                    initWithContentRect: NSMakeRect(pt.x, pt.y - sh, ur.size.width, sh)
                              styleMask: NSBorderlessWindowMask
                                backing: NSBackingStoreBuffered
                                  defer: NO];
                [suggestWin setLevel: NSFloatingWindowLevel];
                NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: [[suggestWin contentView] bounds]] autorelease];
                [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
                suggestTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
                [suggestTable setTag: 101];
                [suggestTable setHeaderView: nil];
                NSTableColumn *col = [[[NSTableColumn alloc] initWithIdentifier: @"s"] autorelease];
                [col setWidth: ur.size.width - 6.0];
                [suggestTable addTableColumn: col];
                [suggestTable setDataSource: self];
                [suggestTable setDelegate: self];
                [suggestTable setTarget: self];
                [suggestTable setAction: @selector(onPickSuggestion:)];
                [sv setDocumentView: suggestTable];
                [[suggestWin contentView] addSubview: sv];
            } else {
                [suggestWin setFrame: NSMakeRect(pt.x, pt.y - sh, ur.size.width, sh) display: YES];
            }
            [suggestTable reloadData];
            [suggestWin orderFront: nil];
        } else if (suggestWin) {
            [suggestWin orderOut: nil];
        }
    }
}

- (void) controlTextDidEndEditing: (NSNotification *)notif
{
    if ([notif object] == urlField && suggestWin) {
        [suggestWin performSelector: @selector(orderOut:) withObject: nil afterDelay: 0.15];
    }
}

- (void) onPickSuggestion: (id)sender
{
    NSInteger r = [suggestTable clickedRow];
    if (r < 0) r = [suggestTable selectedRow];
    if (r >= 0 && r < (NSInteger)[suggestItems count]) {
        NSString *u = [[suggestItems objectAtIndex: (NSUInteger)r] objectForKey: @"url"];
        [suggestWin orderOut: nil];
        if (u) [[self activeWebView] loadURLString: u];
    }
}

- (void) tabBarDidSelectIndex: (NSUInteger)index { [self selectTabAtIndex: index]; }
- (void) tabBarDidCloseIndex: (NSUInteger)index  { [self closeTabAtIndex: index]; }
- (void) tabBarDidRequestNewTab                  { [self addNewTabWithURL: HOME_URL ephemeral: NO]; }

/* Menü & Buton İşlemleri */
- (void) actionGo: (id)sender
{
    if (suggestWin) [suggestWin orderOut: nil];
    [[self activeWebView] loadURLString: [urlField stringValue]];
}
- (void) actionBack: (id)sender       { [[self activeWebView] goBack]; }
- (void) actionForward: (id)sender    { [[self activeWebView] goForward]; }
- (void) actionReload: (id)sender     { [[self activeWebView] reload]; }
- (void) actionStop: (id)sender       { [[self activeWebView] stopLoading]; }
- (void) actionHome: (id)sender       { [[self activeWebView] loadURLString: puntaWebHomeURL()]; }
- (void) actionToggleMute: (id)sender { [[self activeWebView] toggleMute]; }
- (void) actionNewWindow: (id)sender
{
    if (!win) {
        [self ensureMainWindow];
        return;
    }
    NSString *webApp = [[NSWorkspace sharedWorkspace] fullPathForApplication: @"PuntaWeb"];
    if (!webApp) webApp = @"PuntaWeb";
    NSString *esc = [webApp stringByReplacingOccurrencesOfString: @"'" withString: @"'\"'\"'"];
    NSString *cmd = [NSString stringWithFormat: @"openapp '%@' >/dev/null 2>&1 &", esc];
    system([cmd UTF8String]);
}
- (void) actionNewTab: (id)sender        { [self addNewTabWithURL: puntaWebHomeURL() ephemeral: NO]; }
- (void) actionNewPrivateTab: (id)sender { [self addNewTabWithURL: puntaWebHomeURL() ephemeral: YES]; }
- (void) actionCloseTab: (id)sender      { [self closeTabAtIndex: activeTabIndex]; }
- (void) actionReopenClosedTab: (id)sender
{
    if ([closedTabURLs count] > 0) {
        NSString *u = [[[closedTabURLs lastObject] retain] autorelease];
        [closedTabURLs removeLastObject];
        [self addNewTabWithURL: u ephemeral: NO];
    }
}
- (void) actionFocusURL: (id)sender   { [win makeFirstResponder: urlField]; }
- (void) actionZoomIn: (id)sender     { [[self activeWebView] zoomIn]; }
- (void) actionZoomOut: (id)sender    { [[self activeWebView] zoomOut]; }
- (void) actionZoomReset: (id)sender  { [[self activeWebView] zoomReset]; }

- (void) actionShowFind: (id)sender
{
    findBarVisible = YES;
    [self _layoutWebContainer];
    [win makeFirstResponder: findField];
}
- (void) actionFindNext: (id)sender  { [[self activeWebView] findNext]; }
- (void) actionFindPrev: (id)sender  { [[self activeWebView] findPrevious]; }
- (void) actionCloseFind: (id)sender
{
    findBarVisible = NO;
    [[self activeWebView] findFinish];
    [self _layoutWebContainer];
}

- (void) actionShowSecurityInfo: (id)sender
{
    NSString *u = [[self activeWebView] currentURI];
    BOOL isSec = [u hasPrefix: @"https://"];
    NSAlert *al = [[[NSAlert alloc] init] autorelease];
    [al setMessageText: (isSec ? @"Connection is Secure (HTTPS)" : @"Connection Not Encrypted")];
    [al setInformativeText: [NSString stringWithFormat: @"Address: %@", (u ?: @"")]];
    [al addButtonWithTitle: @"OK"];
    [al runModal];
}

- (void) actionSetSearchEngine: (id)sender
{
    NSString *t = [sender title];
    if (t) {
        [[NSUserDefaults standardUserDefaults] setObject: t forKey: @"PuntaWebSearchEngine"];
        [[NSUserDefaults standardUserDefaults] synchronize];
        [self rebuildSearchEngineMenu];
    }
}

- (void) actionSavePage: (id)sender   { [[self activeWebView] requestPageSourceForAction: @"save"]; }
- (void) actionPrintPage: (id)sender  { [[self activeWebView] requestPageSourceForAction: @"print"]; }
- (void) actionViewSource: (id)sender { [[self activeWebView] requestPageSourceForAction: @"source"]; }

- (void) actionShowConsole: (id)sender
{
    if (!consoleWin) {
        consoleWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(160, 100, 600, 340)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [consoleWin setTitle: PUNTAL(@"Developer JS Console — Web", @"Developer JS Console — Web")];
        NSView *cv = [consoleWin contentView];
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 34, 600, 306)] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        consoleText = [[NSTextView alloc] initWithFrame: [[sv contentView] bounds]];
        [consoleText setEditable: NO];
        [consoleText setFont: [NSFont userFixedPitchFontOfSize: 11.5]];
        [sv setDocumentView: consoleText];
        consoleInput = [[NSTextField alloc] initWithFrame: NSMakeRect(8, 6, 510, 22)];
        [consoleInput setTarget: self]; [consoleInput setAction: @selector(actionRunConsoleJS:)];
        [consoleInput setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
        NSButton *runBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(524, 5, 68, 24)] autorelease];
        [runBtn setTitle: PUNTAL(@"Run", @"Run")]; [runBtn setTarget: self]; [runBtn setAction: @selector(actionRunConsoleJS:)];
        [runBtn setAutoresizingMask: NSViewMinXMargin | NSViewMaxYMargin];
        [cv addSubview: sv]; [cv addSubview: consoleInput]; [cv addSubview: runBtn];
    }
    [consoleWin makeKeyAndOrderFront: nil];
    [consoleWin makeFirstResponder: consoleInput];
}

- (void) actionRunConsoleJS: (id)sender
{
    NSString *js = [consoleInput stringValue];
    if (!js || [js length] == 0) return;
    NSString *line = [NSString stringWithFormat: @"> %@\n", js];
    [[consoleText textStorage] appendAttributedString: [[[NSAttributedString alloc] initWithString: line] autorelease]];
    [consoleInput setStringValue: @""];
    [[self activeWebView] evalJavaScript: js];
}

/* Geçmiş Penceresi */
- (void) refreshHistoryFilter
{
    [filteredHistory removeAllObjects];
    NSString *q = historyFilterField ? [[historyFilterField stringValue] lowercaseString] : @"";
    NSUInteger i;
    for (i = 0; i < [historyList count]; i++) {
        NSDictionary *h = [historyList objectAtIndex: i];
        if ([q length] == 0 ||
            [[[h objectForKey: @"title"] lowercaseString] rangeOfString: q].location != NSNotFound ||
            [[[h objectForKey: @"url"] lowercaseString] rangeOfString: q].location != NSNotFound) {
            [filteredHistory addObject: h];
        }
    }
    if (historyTable) [historyTable reloadData];
}

- (void) actionShowHistory: (id)sender
{
    if (!historyWin) {
        historyWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(140, 140, 620, 420)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [historyWin setTitle: PUNTAL(@"History — Web", @"History — Web")];
        NSView *cv = [historyWin contentView];
        historyFilterField = [[NSTextField alloc] initWithFrame: NSMakeRect(10, 386, 480, 22)];
        [historyFilterField setDelegate: self];
        [historyFilterField setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
        NSButton *clrBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(500, 384, 110, 26)] autorelease];
        [clrBtn setTitle: PUNTAL(@"Clear History", @"Clear History")]; [clrBtn setTarget: self]; [clrBtn setAction: @selector(actionClearHistory:)];
        [clrBtn setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];

        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(10, 10, 600, 368)] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        historyTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
        [historyTable setTag: 102];
        NSTableColumn *c1 = [[[NSTableColumn alloc] initWithIdentifier: @"date"] autorelease];
        [c1 setWidth: 118.0]; [[c1 headerCell] setStringValue: PUNTAL(@"Date", @"Date")];
        NSTableColumn *c2 = [[[NSTableColumn alloc] initWithIdentifier: @"title"] autorelease];
        [c2 setWidth: 210.0]; [[c2 headerCell] setStringValue: PUNTAL(@"Title", @"Title")];
        NSTableColumn *c3 = [[[NSTableColumn alloc] initWithIdentifier: @"url"] autorelease];
        [c3 setWidth: 250.0]; [[c3 headerCell] setStringValue: @"URL"];
        [historyTable addTableColumn: c1]; [historyTable addTableColumn: c2]; [historyTable addTableColumn: c3];
        [historyTable setDataSource: self]; [historyTable setDelegate: self];
        [historyTable setDoubleAction: @selector(actionOpenHistoryRow:)];
        [historyTable setTarget: self];
        [sv setDocumentView: historyTable];
        [cv addSubview: historyFilterField]; [cv addSubview: clrBtn]; [cv addSubview: sv];
    }
    [self refreshHistoryFilter];
    [historyWin makeKeyAndOrderFront: nil];
}

- (void) actionOpenHistoryRow: (id)sender
{
    NSInteger r = [historyTable clickedRow];
    if (r >= 0 && r < (NSInteger)[filteredHistory count]) {
        NSString *u = [[filteredHistory objectAtIndex: (NSUInteger)r] objectForKey: @"url"];
        if (u) [self addNewTabWithURL: u ephemeral: NO];
    }
}

- (void) actionClearHistory: (id)sender
{
    [historyList removeAllObjects];
    [historyList writeToFile: [self historyFilePath] atomically: YES];
    [self rebuildHistoryMenu];
    [self refreshHistoryFilter];
}

- (void) actionClearBrowsingData: (id)sender
{
    NSAlert *al = [[[NSAlert alloc] init] autorelease];
    [al setMessageText: PUNTAL(@"Clear Browsing Data", @"Clear Browsing Data")];
    [al setInformativeText: PUNTAL(@"This will clear cookies, cache, local storage and browsing history.", @"This will clear cookies, cache, local storage and browsing history.")];
    [al addButtonWithTitle: @"Clear All"];
    [al addButtonWithTitle: @"Cancel"];
    if ([al runModal] == NSAlertFirstButtonReturn) {
        [self actionClearHistory: nil];
        WebKitWebsiteDataManager *dm = webkit_network_session_get_website_data_manager(getSharedNetworkSession());
        if (dm) {
            webkit_website_data_manager_clear(dm, WEBKIT_WEBSITE_DATA_ALL, 0, NULL, NULL, NULL);
        }
    }
}

/* Tarayıcı Ayarları Penceresi (General / Privacy & Security / History & Data) */
- (void) _syncSettingsWindow
{
    if (!settingsWin) return;
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    [setHomeField setStringValue: puntaWebHomeURL()];
    NSString *eng = [ud stringForKey: @"PuntaWebSearchEngine"];
    if (!eng || ![setEnginePopup itemWithTitle: eng]) eng = @"DuckDuckGo";
    [setEnginePopup selectItemWithTitle: eng];
    [setDlField setStringValue: puntaWebDownloadDir()];
    [setAskDlCheck setState: ([ud boolForKey: @"PuntaWebAskDownload"] ? NSOnState : NSOffState)];

    NSInteger cpol = [ud integerForKey: @"PuntaWebCookiePolicy"];
    if (cpol < 0 || cpol > 2) cpol = 0;
    [setCookiePopup selectItemAtIndex: cpol];
    [setJSCheck setState: (![ud boolForKey: @"PuntaWebDisableJS"] ? NSOnState : NSOffState)];
    [setStorageCheck setState: (![ud boolForKey: @"PuntaWebDisableStorage"] ? NSOnState : NSOffState)];
    [setHistCheck setState: (![ud boolForKey: @"PuntaWebDisableHistory"] ? NSOnState : NSOffState)];
}

- (void) actionShowSettings: (id)sender
{
    if (!settingsWin) {
        CGFloat sw = 500.0, sh = 340.0;
        settingsWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(160, 140, sw, sh)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [settingsWin setTitle: PUNTAL(@"Settings — Web", @"Settings — Web")];
        NSView *cv = [settingsWin contentView];

        NSTabView *tv = [[[NSTabView alloc] initWithFrame: NSMakeRect(12, 46, sw - 24, sh - 58)] autorelease];
        [cv addSubview: tv];

        /* TAB 1: General */
        NSTabViewItem *t1 = [[[NSTabViewItem alloc] initWithIdentifier: @"gen"] autorelease];
        [t1 setLabel: PUNTAL(@"General", @"General")];
        NSView *v1 = [t1 view];

        NSTextField *hl = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 206, 120, 18)] autorelease];
        [hl setStringValue: PUNTAL(@"Home Page:", @"Home Page:")]; [hl setBezeled: NO]; [hl setDrawsBackground: NO]; [hl setEditable: NO];
        setHomeField = [[NSTextField alloc] initWithFrame: NSMakeRect(140, 204, 224, 22)];
        NSButton *curBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(370, 202, 86, 26)] autorelease];
        [curBtn setTitle: PUNTAL(@"Use Current", @"Use Current")]; [curBtn setTarget: self]; [curBtn setAction: @selector(actionSettingsUseCurrentHome:)];

        NSTextField *el = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 168, 120, 18)] autorelease];
        [el setStringValue: PUNTAL(@"Search Engine:", @"Search Engine:")]; [el setBezeled: NO]; [el setDrawsBackground: NO]; [el setEditable: NO];
        setEnginePopup = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(140, 165, 180, 24) pullsDown: NO];
        [setEnginePopup addItemsWithTitles: [NSArray arrayWithObjects: @"DuckDuckGo", @"Google", @"Wikipedia", @"Bing", nil]];

        NSTextField *dl = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 126, 120, 18)] autorelease];
        [dl setStringValue: PUNTAL(@"Downloads Folder:", @"Downloads Folder:")]; [dl setBezeled: NO]; [dl setDrawsBackground: NO]; [dl setEditable: NO];
        setDlField = [[NSTextField alloc] initWithFrame: NSMakeRect(140, 124, 224, 22)];
        NSButton *chBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(370, 122, 86, 26)] autorelease];
        [chBtn setTitle: PUNTAL(@"Choose...", @"Choose...")]; [chBtn setTarget: self]; [chBtn setAction: @selector(actionSettingsChooseDlDir:)];

        setAskDlCheck = [[NSButton alloc] initWithFrame: NSMakeRect(140, 88, 300, 22)];
        [setAskDlCheck setButtonType: NSSwitchButton];
        [setAskDlCheck setTitle: PUNTAL(@"Always ask where to save each file", @"Always ask where to save each file")];

        [v1 addSubview: hl]; [v1 addSubview: setHomeField]; [v1 addSubview: curBtn];
        [v1 addSubview: el]; [v1 addSubview: setEnginePopup];
        [v1 addSubview: dl]; [v1 addSubview: setDlField]; [v1 addSubview: chBtn];
        [v1 addSubview: setAskDlCheck];
        [tv addTabViewItem: t1];

        /* TAB 2: Privacy & Security */
        NSTabViewItem *t2 = [[[NSTabViewItem alloc] initWithIdentifier: @"priv"] autorelease];
        [t2 setLabel: PUNTAL(@"Privacy & Security", @"Privacy & Security")];
        NSView *v2 = [t2 view];

        NSTextField *cl = [[[NSTextField alloc] initWithFrame: NSMakeRect(14, 206, 120, 18)] autorelease];
        [cl setStringValue: PUNTAL(@"Cookies Policy:", @"Cookies Policy:")]; [cl setBezeled: NO]; [cl setDrawsBackground: NO]; [cl setEditable: NO];
        setCookiePopup = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(140, 203, 240, 24) pullsDown: NO];
        [setCookiePopup addItemsWithTitles: [NSArray arrayWithObjects:
            @"Accept All Cookies", @"Block Third-Party Cookies", @"Block All Cookies", nil]];

        setJSCheck = [[NSButton alloc] initWithFrame: NSMakeRect(14, 164, 340, 22)];
        [setJSCheck setButtonType: NSSwitchButton];
        [setJSCheck setTitle: PUNTAL(@"Enable JavaScript (recommended for modern sites)", @"Enable JavaScript (recommended for modern sites)")];

        setStorageCheck = [[NSButton alloc] initWithFrame: NSMakeRect(14, 134, 340, 22)];
        [setStorageCheck setButtonType: NSSwitchButton];
        [setStorageCheck setTitle: PUNTAL(@"Enable HTML5 Local Storage & Web Databases", @"Enable HTML5 Local Storage & Web Databases")];

        NSButton *clrCacheBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(14, 80, 170, 26)] autorelease];
        [clrCacheBtn setTitle: PUNTAL(@"Clear Cookies & Cache", @"Clear Cookies & Cache")]; [clrCacheBtn setTarget: self]; [clrCacheBtn setAction: @selector(actionSettingsClearCookiesCache:)];
        NSButton *clrAllBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(194, 80, 170, 26)] autorelease];
        [clrAllBtn setTitle: PUNTAL(@"Clear All Data...", @"Clear All Data...")]; [clrAllBtn setTarget: self]; [clrAllBtn setAction: @selector(actionClearBrowsingData:)];

        [v2 addSubview: cl]; [v2 addSubview: setCookiePopup];
        [v2 addSubview: setJSCheck]; [v2 addSubview: setStorageCheck];
        [v2 addSubview: clrCacheBtn]; [v2 addSubview: clrAllBtn];
        [tv addTabViewItem: t2];

        /* TAB 3: History & Bookmarks */
        NSTabViewItem *t3 = [[[NSTabViewItem alloc] initWithIdentifier: @"hist"] autorelease];
        [t3 setLabel: PUNTAL(@"History & Bookmarks", @"History & Bookmarks")];
        NSView *v3 = [t3 view];

        setHistCheck = [[NSButton alloc] initWithFrame: NSMakeRect(14, 198, 340, 22)];
        [setHistCheck setButtonType: NSSwitchButton];
        [setHistCheck setTitle: PUNTAL(@"Record browsing history", @"Record browsing history")];

        NSButton *ohBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(14, 146, 170, 26)] autorelease];
        [ohBtn setTitle: PUNTAL(@"History Manager...", @"History Manager...")]; [ohBtn setTarget: self]; [ohBtn setAction: @selector(actionShowHistory:)];
        NSButton *obBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(194, 146, 170, 26)] autorelease];
        [obBtn setTitle: PUNTAL(@"Bookmarks Manager...", @"Bookmarks Manager...")]; [obBtn setTarget: self]; [obBtn setAction: @selector(actionManageBookmarks:)];
        NSButton *odBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(14, 108, 170, 26)] autorelease];
        [odBtn setTitle: PUNTAL(@"Downloads...", @"Downloads...")]; [odBtn setTarget: self]; [odBtn setAction: @selector(actionShowDownloads:)];
        NSButton *chistBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(194, 108, 170, 26)] autorelease];
        [chistBtn setTitle: PUNTAL(@"Clear History", @"Clear History")]; [chistBtn setTarget: self]; [chistBtn setAction: @selector(actionClearHistory:)];

        [v3 addSubview: setHistCheck];
        [v3 addSubview: ohBtn]; [v3 addSubview: obBtn];
        [v3 addSubview: odBtn]; [v3 addSubview: chistBtn];
        [tv addTabViewItem: t3];

        NSButton *applyBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(sw - 124, 10, 112, 28)] autorelease];
        [applyBtn setTitle: PUNTAL(@"Save & Apply", @"Save & Apply")]; [applyBtn setTarget: self]; [applyBtn setAction: @selector(actionSaveBrowserSettings:)];
        [cv addSubview: applyBtn];
    }
    [self _syncSettingsWindow];
    [settingsWin makeKeyAndOrderFront: nil];
}

- (void) actionSettingsUseCurrentHome: (id)sender
{
    NSString *u = [[self activeWebView] currentURI];
    if (u && [u length] > 0) [setHomeField setStringValue: u];
}

- (void) actionSettingsChooseDlDir: (id)sender
{
    NSOpenPanel *op = [NSOpenPanel openPanel];
    [op setCanChooseFiles: NO];
    [op setCanChooseDirectories: YES];
    if ([op runModal] == NSOKButton && [[op filenames] count] > 0) {
        [setDlField setStringValue: [[op filenames] objectAtIndex: 0]];
    }
}

- (void) actionSettingsClearCookiesCache: (id)sender
{
    WebKitWebsiteDataManager *dm = webkit_network_session_get_website_data_manager(getSharedNetworkSession());
    if (dm) {
        webkit_website_data_manager_clear(dm, WEBKIT_WEBSITE_DATA_ALL, 0, NULL, NULL, NULL);
    }
    NSAlert *al = [[[NSAlert alloc] init] autorelease];
    [al setMessageText: PUNTAL(@"Cookies & Cache Cleared", @"Cookies & Cache Cleared")];
    [al setInformativeText: PUNTAL(@"All stored cookies, cache and site data have been cleared.", @"All stored cookies, cache and site data have been cleared.")];
    [al addButtonWithTitle: @"OK"];
    [al runModal];
}

- (void) actionSaveBrowserSettings: (id)sender
{
    NSUserDefaults *ud = [NSUserDefaults standardUserDefaults];
    NSString *hp = [[setHomeField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([hp length] > 0) [ud setObject: hp forKey: @"PuntaWebHomePage"];
    NSString *eng = [setEnginePopup titleOfSelectedItem];
    if (eng) [ud setObject: eng forKey: @"PuntaWebSearchEngine"];
    NSString *dl = [[setDlField stringValue] stringByTrimmingCharactersInSet: [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([dl length] > 0) [ud setObject: dl forKey: @"PuntaWebDownloadDir"];
    [ud setBool: ([setAskDlCheck state] == NSOnState) forKey: @"PuntaWebAskDownload"];
    [ud setInteger: [setCookiePopup indexOfSelectedItem] forKey: @"PuntaWebCookiePolicy"];
    [ud setBool: ([setJSCheck state] != NSOnState) forKey: @"PuntaWebDisableJS"];
    [ud setBool: ([setStorageCheck state] != NSOnState) forKey: @"PuntaWebDisableStorage"];
    [ud setBool: ([setHistCheck state] != NSOnState) forKey: @"PuntaWebDisableHistory"];
    [ud synchronize];

    [self rebuildSearchEngineMenu];
    NSUInteger i;
    for (i = 0; i < [tabs count]; i++) {
        [[tabs objectAtIndex: i] applySettingsToWebView];
    }
    [settingsWin orderOut: nil];
}

/* İndirmeler Penceresi */
- (void) actionShowDownloads: (id)sender
{
    if (downloadsWin && ![downloadsWin isVisible]) {
        [downloadsWin setDelegate: nil];
        [downloadsWin close];
        downloadsWin = nil;
        downloadsTable = nil;
    }
    if (!downloadsWin) {
        NSRect sr = puntaLiveScreenFrame();
        CGFloat dw = 560.0, dh = 320.0;
        downloadsWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(floor(NSMidX(sr) - dw * 0.5), floor(NSMidY(sr) - dh * 0.5), dw, dh)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [downloadsWin setTitle: PUNTAL(@"Downloads — Web", @"Downloads — Web")];
        [downloadsWin setReleasedWhenClosed: YES];
        [downloadsWin setDelegate: self];
        NSView *cv = [downloadsWin contentView];
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(10, 44, 540, 266)] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        downloadsTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
        [downloadsTable setTag: 103];
        NSTableColumn *c1 = [[[NSTableColumn alloc] initWithIdentifier: @"file"] autorelease];
        [c1 setWidth: 230.0]; [[c1 headerCell] setStringValue: PUNTAL(@"File", @"File")];
        NSTableColumn *c2 = [[[NSTableColumn alloc] initWithIdentifier: @"status"] autorelease];
        [c2 setWidth: 180.0]; [[c2 headerCell] setStringValue: PUNTAL(@"Status", @"Status")];
        NSTableColumn *c3 = [[[NSTableColumn alloc] initWithIdentifier: @"prog"] autorelease];
        [c3 setWidth: 90.0]; [[c3 headerCell] setStringValue: PUNTAL(@"Progress", @"Progress")];
        [downloadsTable addTableColumn: c1]; [downloadsTable addTableColumn: c2]; [downloadsTable addTableColumn: c3];
        [downloadsTable setDataSource: self]; [downloadsTable setDelegate: self];
        [sv setDocumentView: downloadsTable];

        NSButton *openBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 10, 120, 26)] autorelease];
        [openBtn setTitle: PUNTAL(@"Open Folder", @"Open Folder")]; [openBtn setTarget: self]; [openBtn setAction: @selector(actionRevealDownloadsDir:)];
        NSButton *canBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(138, 10, 120, 26)] autorelease];
        [canBtn setTitle: PUNTAL(@"Cancel Selected", @"Cancel Selected")]; [canBtn setTarget: self]; [canBtn setAction: @selector(actionCancelDownload:)];
        [cv addSubview: sv]; [cv addSubview: openBtn]; [cv addSubview: canBtn];
    }
    if (downloadsTable) [downloadsTable reloadData];
    [NSApp activateIgnoringOtherApps: YES];
    [downloadsWin makeKeyAndOrderFront: nil];
    [downloadsWin orderFrontRegardless];
}

- (void) actionRevealDownloadsDir: (id)sender
{
    @try {
        NSString *dlDir = puntaWebDownloadDir();
        [[NSFileManager defaultManager] createDirectoryAtPath: dlDir
                                  withIntermediateDirectories: YES
                                                   attributes: nil
                                                        error: NULL];
        [[NSDistributedNotificationCenter defaultCenter]
            postNotificationName: @"PuntaOpenPath"
                          object: dlDir];
    } @catch (NSException *ex) {
        NSLog(@"PuntaWeb actionRevealDownloadsDir exception: %@ - %@", [ex name], [ex reason]);
    }
}

- (void) actionCancelDownload: (id)sender
{
    NSInteger r = downloadsTable ? [downloadsTable selectedRow] : -1;
    if (gDownloads && r >= 0 && r < (NSInteger)[gDownloads count]) {
        NSMutableDictionary *d = [gDownloads objectAtIndex: (NSUInteger)r];
        WebKitDownload *dl = (WebKitDownload *)[[d objectForKey: @"ptr"] pointerValue];
        if (dl) webkit_download_cancel(dl);
        [d setObject: @"Cancelled" forKey: @"status"];
        [downloadsTable reloadData];
    }
}

/* Yer İmleri Yöneticisi */
- (void) actionManageBookmarks: (id)sender
{
    if (!bmWin) {
        bmWin = [[NSWindow alloc]
            initWithContentRect: NSMakeRect(180, 160, 560, 340)
                      styleMask: NSTitledWindowMask | NSClosableWindowMask | NSResizableWindowMask
                        backing: NSBackingStoreBuffered
                          defer: NO];
        [bmWin setTitle: PUNTAL(@"Bookmarks Manager — Web", @"Bookmarks Manager — Web")];
        [bmWin setReleasedWhenClosed: YES];
        [bmWin setDelegate: self];
        NSView *cv = [bmWin contentView];
        NSScrollView *sv = [[[NSScrollView alloc] initWithFrame: NSMakeRect(10, 44, 540, 286)] autorelease];
        [sv setHasVerticalScroller: YES];
        [sv setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
        bmTable = [[NSTableView alloc] initWithFrame: [[sv contentView] bounds]];
        [bmTable setTag: 104];
        NSTableColumn *c1 = [[[NSTableColumn alloc] initWithIdentifier: @"title"] autorelease];
        [c1 setWidth: 200.0]; [[c1 headerCell] setStringValue: PUNTAL(@"Title", @"Title")];
        NSTableColumn *c2 = [[[NSTableColumn alloc] initWithIdentifier: @"url"] autorelease];
        [c2 setWidth: 310.0]; [[c2 headerCell] setStringValue: @"URL"];
        [bmTable addTableColumn: c1]; [bmTable addTableColumn: c2];
        [bmTable setDataSource: self]; [bmTable setDelegate: self];
        [bmTable setDoubleAction: @selector(actionOpenBookmarkRow:)];
        [bmTable setTarget: self];
        [sv setDocumentView: bmTable];

        NSButton *delBtn = [[[NSButton alloc] initWithFrame: NSMakeRect(10, 10, 120, 26)] autorelease];
        [delBtn setTitle: PUNTAL(@"Delete Selected", @"Delete Selected")]; [delBtn setTarget: self]; [delBtn setAction: @selector(actionDeleteBookmarkRow:)];
        [cv addSubview: sv]; [cv addSubview: delBtn];
    }
    [bmTable reloadData];
    [bmWin makeKeyAndOrderFront: nil];
}

- (void) actionOpenBookmarkRow: (id)sender
{
    NSInteger r = [bmTable clickedRow];
    if (r >= 0 && r < (NSInteger)[bookmarks count]) {
        NSString *u = [[bookmarks objectAtIndex: (NSUInteger)r] objectForKey: @"url"];
        if (u) [[self activeWebView] loadURLString: u];
    }
}

- (void) actionDeleteBookmarkRow: (id)sender
{
    NSInteger r = [bmTable selectedRow];
    if (r >= 0 && r < (NSInteger)[bookmarks count]) {
        [bookmarks removeObjectAtIndex: (NSUInteger)r];
        [bookmarks writeToFile: [self bookmarksFilePath] atomically: YES];
        [self rebuildBookmarksMenu];
        [bmTable reloadData];
        [self syncUIWithActiveTab];
    }
}

/* NSTableView DataSource */
- (NSInteger) numberOfRowsInTableView: (NSTableView *)tv
{
    if (tv == suggestTable) return (NSInteger)[suggestItems count];
    if (tv == historyTable) return (NSInteger)[filteredHistory count];
    if (tv == downloadsTable) return gDownloads ? (NSInteger)[gDownloads count] : 0;
    if (tv == bmTable) return (NSInteger)[bookmarks count];
    return 0;
}

- (id) tableView: (NSTableView *)tv objectValueForTableColumn: (NSTableColumn *)col row: (NSInteger)row
{
    NSString *cid = [col identifier];
    if (tv == suggestTable && row >= 0 && row < (NSInteger)[suggestItems count]) {
        NSDictionary *d = [suggestItems objectAtIndex: (NSUInteger)row];
        return [NSString stringWithFormat: @"%@ — %@", ([d objectForKey: @"title"] ?: @""), ([d objectForKey: @"url"] ?: @"")];
    }
    if (tv == historyTable && row >= 0 && row < (NSInteger)[filteredHistory count]) {
        return ([[filteredHistory objectAtIndex: (NSUInteger)row] objectForKey: cid] ?: @"");
    }
    if (tv == downloadsTable && gDownloads && row >= 0 && row < (NSInteger)[gDownloads count]) {
        NSDictionary *d = [gDownloads objectAtIndex: (NSUInteger)row];
        if ([cid isEqualToString: @"file"]) return ([d objectForKey: @"filename"] ?: @"");
        if ([cid isEqualToString: @"status"]) return ([d objectForKey: @"status"] ?: @"");
        if ([cid isEqualToString: @"prog"]) {
            int pct = (int)([[d objectForKey: @"progress"] doubleValue] * 100.0);
            return [NSString stringWithFormat: @"%d%%", pct];
        }
    }
    if (tv == bmTable && row >= 0 && row < (NSInteger)[bookmarks count]) {
        return ([[bookmarks objectAtIndex: (NSUInteger)row] objectForKey: cid] ?: @"");
    }
    return @"";
}

- (void) actionCut: (id)sender
{
    id fr = [win firstResponder];
    if ([fr isKindOfClass: [NSText class]]) [fr cut: sender];
    else [[self activeWebView] cutToPasteboard];
}
- (void) actionCopy: (id)sender
{
    id fr = [win firstResponder];
    if ([fr isKindOfClass: [NSText class]]) [fr copy: sender];
    else [[self activeWebView] copyToPasteboard];
}
- (void) actionPaste: (id)sender
{
    id fr = [win firstResponder];
    if ([fr isKindOfClass: [NSText class]]) [fr paste: sender];
    else [[self activeWebView] pasteFromPasteboard];
}
- (void) actionSelectAll: (id)sender
{
    id fr = [win firstResponder];
    if ([fr isKindOfClass: [NSText class]]) [fr selectAll: sender];
    else [[self activeWebView] execEditCommand: "SelectAll"];
}

- (void) actionOpenBookmark: (id)sender
{
    NSString *url = [sender representedObject];
    if (url) [[self activeWebView] loadURLString: url];
}

- (void) actionOpenBookmarkBar: (id)sender
{
    NSInteger idx = [sender tag];
    if (idx >= 0 && idx < (NSInteger)[bookmarks count]) {
        NSString *u = [[bookmarks objectAtIndex: (NSUInteger)idx] objectForKey: @"url"];
        if (u) [[self activeWebView] loadURLString: u];
    }
}

- (void) actionToggleBookmark: (id)sender
{
    PuntaWebView *wv = [self activeWebView];
    if (!wv) return;
    NSString *uri = [wv currentURI];
    NSString *title = [wv currentTitle];
    if (!uri || [uri length] == 0) return;

    NSUInteger i;
    for (i = 0; i < [bookmarks count]; i++) {
        if ([[[bookmarks objectAtIndex: i] objectForKey: @"url"] isEqualToString: uri]) {
            [bookmarks removeObjectAtIndex: i];
            [bookmarks writeToFile: [self bookmarksFilePath] atomically: YES];
            [self rebuildBookmarksMenu];
            if (bmTable) [bmTable reloadData];
            [self syncUIWithActiveTab];
            return;
        }
    }

    [bookmarks addObject: [NSDictionary dictionaryWithObjectsAndKeys:
                           (title && [title length] > 0 ? title : uri), @"title",
                           uri, @"url", nil]];
    [bookmarks writeToFile: [self bookmarksFilePath] atomically: YES];
    [self rebuildBookmarksMenu];
    if (bmTable) [bmTable reloadData];
    [self syncUIWithActiveTab];
}

- (BOOL) application: (NSApplication *)app openFile: (NSString *)filename
{
    if (!filename || [filename length] == 0) return NO;
    [self addNewTabWithURL: [NSString stringWithFormat: @"file://%@", filename] ephemeral: NO];
    return YES;
}

- (void) windowWillClose: (NSNotification *)notif
{
    id closed = [notif object];
    if (closed == downloadsWin) {
        downloadsWin = nil;
        downloadsTable = nil;
    } else if (closed == bmWin) {
        bmWin = nil;
        bmTable = nil;
    } else if (closed == historyWin) {
        historyWin = nil;
        historyTable = nil;
        historyFilterField = nil;
    } else if (closed == win) {
        NSUInteger ti;
        for (ti = 0; ti < [tabs count]; ti++) {
            [[tabs objectAtIndex: ti] shutdown];
        }
        [tabs removeAllObjects];
        puntaWebDestroyEGLSurface();
        activeTabIndex = -1;
        isHTML5Fullscreen = NO;
        fullscreenTab = nil;
        win = nil;
        webContainer = nil;
        tabBar = nil;
        bmBarView = nil;
        findBar = nil;
    }
}

- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
    return NO;
}

- (void) actionAbout: (id)sender
{
    [NSApp orderFrontStandardAboutPanel: sender];
}

@end

static void puntaWebUncaughtException(NSException *ex)
{
    NSLog(@"PuntaWeb Uncaught Exception: %@ — %@ (%@)", [ex name], [ex reason], [ex callStackSymbols]);
}

static char gWebPrimaryRenderNode[32] = {0};

static BOOL puntaHasHardwareGPU(void)
{
    DIR *dir = opendir("/dev/dri");
    if (!dir) return NO;
    BOOL found = NO;
    BOOL foundPreferred = NO;
    gWebPrimaryRenderNode[0] = '\0';
    struct dirent *ent;
    char devpath[128], drvpath[160], linkbuf[256];
    char bestDev[128] = {0}, bestDrv[64] = {0};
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
            BOOL isPreferred = (strcmp(base, "i915") == 0 || strcmp(base, "xe") == 0 ||
                                strcmp(base, "amdgpu") == 0 || strcmp(base, "radeon") == 0);
            BOOL isSupported = isPreferred || strcmp(base, "nouveau") == 0 || strcmp(base, "nvidia") == 0;
            if (isSupported && (!found || (isPreferred && !foundPreferred))) {
                found = YES;
                if (isPreferred) foundPreferred = YES;
                snprintf(gWebPrimaryRenderNode, sizeof(gWebPrimaryRenderNode), "%s", ent->d_name);
                snprintf(bestDev, sizeof(bestDev), "%s", devpath);
                snprintf(bestDrv, sizeof(bestDrv), "%s", base);
            }
        }
    }
    closedir(dir);
    if (found) {
        puntaLog(@"PuntaWeb", @"Hardware GPU detected: %s (%s)", bestDev, bestDrv);
    }
    return found;
}

int main(int argc, const char **argv)
{
    if (argc > 0 && argv[0]) {
        snprintf(gWebArgv0, sizeof(gWebArgv0), "%s", argv[0]);
    }
    NSAutoreleasePool *pool = [[NSAutoreleasePool alloc] init];
    puntaInstallCrashLogger(@"PuntaWeb");
    NSSetUncaughtExceptionHandler(puntaWebUncaughtException);

    const char *swEnv = getenv("PUNTA_WEB_SOFTWARE");
    BOOL forceSW = (swEnv != NULL && strcmp(swEnv, "1") == 0);
    BOOL hasHW = puntaHasHardwareGPU() && !forceSW;
    /* GStreamer 1.26 + Intel VA-API (renderD129) üzerinde tam ekran giriş/çıkışında
     * YouTube MSE akışının beyazlaşarak 15 sn takılmaması için:
     * - playbin3: kesintisiz çözünürlük/akış geçişi
     * - ALLOW_PLAYBACK_OF_INVISIBLE_VIDEOS: tam ekran/yeniden boyutlandırmada katman
     *   taşınırken GStreamer MSE hattının boşaltılmasını (flush) önler
     * - DMABUF_SINK_DISABLED: katman yenilenmesinde video sink'in beyaz ekranda kalmasını
     *   önler (VA-API donanım çözme ve X11/EGL bileştirme açık kalır). */
    setenv("WEBKIT_GST_USE_PLAYBIN3", "1", 0);
    setenv("WEBKIT_GST_ALLOW_PLAYBACK_OF_INVISIBLE_VIDEOS", "1", 0);
    setenv("WEBKIT_GST_DMABUF_SINK_DISABLED", "1", 0);
    setenv("MALLOC_ARENA_MAX", "2", 1);
    if (puntaSystemRAMMB() <= 768) {
        /* 512-768 MB RAM: ağır DFG/FTL JIT derleyicilerini kapat (sekme başı 40-80 MB kazanç) */
        setenv("JSC_useDFGJIT", "0", 1);
        setenv("JSC_useFTLJIT", "0", 1);
    }

    wpe_loader_init("libWPEBackend-fdo-1.0.so.1");
    BOOL enableVAAPI = NO;
    if (getenv("WEBKIT_SKIA_ENABLE_CPU_RENDERING") == NULL) {
        gWebSetSkiaCPUEnv = YES;
    }
    if (getenv("GST_PLUGIN_FEATURE_RANK") == NULL) {
        gWebSetGstRankEnv = YES;
    }
    if (hasHW && puntaWebInitEGL()) {
        /* Gerçek donanım GPU + X11/EGL yüzeyi etkin: sıfır-kopyalı DMABUF + VA-API video çözme.
         * WPE WebKit 2.48 Skia Ganesh GPU (GrGpu) Intel HD 630 tam ekranda ud2 çökmesi verdiği
         * için 2D sayfa rasterını kararlı Skia CPU (2 iş parçacığı) ile çalıştır. */
        unsetenv("WEBKIT_DISABLE_DMABUF_RENDERER");
        unsetenv("LIBGL_ALWAYS_SOFTWARE");
        setenv("WEBKIT_SKIA_ENABLE_CPU_RENDERING", "1", 0);
        setenv("WEBKIT_SKIA_CPU_PAINTING_THREADS", "2", 0);
        setenv("WEBKIT_SKIA_GPU_PAINTING_THREADS", "0", 0);
        enableVAAPI = YES;
    } else {
        /* Sanal makine (VirtualBox/QEMU) veya EGL kullanılamıyor: optimize wl_shm CPU yolu
         * (Skia CPU raster + 2 thread sınırı + VA-API varsayılan kapalı) */
        setenv("WEBKIT_DISABLE_DMABUF_RENDERER", "1", 1);
        setenv("WEBKIT_SKIA_ENABLE_CPU_RENDERING", "1", 0);
        setenv("WEBKIT_SKIA_CPU_PAINTING_THREADS", "2", 0);
        setenv("WEBKIT_SKIA_GPU_PAINTING_THREADS", "0", 0);
        setenv("LIBGL_ALWAYS_SOFTWARE", "1", 0);
        setenv("LP_NUM_THREADS", "2", 0);
        wpe_fdo_initialize_shm();
    }
    /* Donanım video çözme (VA-API) ile EGL sunumunu ayrı test edebilmek için PUNTA_WEB_VAAPI=0/1 desteği */
    const char *vaapiEnv = getenv("PUNTA_WEB_VAAPI");
    if (vaapiEnv) {
        enableVAAPI = (strcmp(vaapiEnv, "1") == 0);
    }
    if (enableVAAPI) {
        if (gWebPrimaryRenderNode[0] != '\0' && strcmp(gWebPrimaryRenderNode, "renderD128") != 0) {
            /* Hibrit GPU: düğüme özgü Intel/AMD çözücüyü MAX yap, genel adı PRIMARY bırak
             * (renderD128 VA açamadığında Intel genel adla kayıtlıysa hızlandırma kapanmasın). */
            char rankBuf[256];
            snprintf(rankBuf, sizeof(rankBuf),
                     "va%svp9dec:MAX,va%sh264dec:MAX,vavp9dec:PRIMARY,vah264dec:PRIMARY,vaapidecodebin:NONE,vaav1dec:NONE,av1dec:NONE,dav1ddec:NONE",
                     gWebPrimaryRenderNode, gWebPrimaryRenderNode);
            setenv("GST_PLUGIN_FEATURE_RANK", rankBuf, 0);
        } else {
            setenv("GST_PLUGIN_FEATURE_RANK",
                   "vavp9dec:MAX,vah264dec:MAX,vaapidecodebin:NONE,vaav1dec:NONE,av1dec:NONE,dav1ddec:NONE", 0);
        }
    } else {
        if (gWebPrimaryRenderNode[0] != '\0' && strcmp(gWebPrimaryRenderNode, "renderD128") != 0) {
            char rankBuf[256];
            snprintf(rankBuf, sizeof(rankBuf),
                     "va%svp9dec:NONE,va%sh264dec:NONE,va%sav1dec:NONE,vaapidecodebin:NONE,vah264dec:NONE,vavp9dec:NONE,vaav1dec:NONE,av1dec:NONE,dav1ddec:NONE",
                     gWebPrimaryRenderNode, gWebPrimaryRenderNode, gWebPrimaryRenderNode);
            setenv("GST_PLUGIN_FEATURE_RANK", rankBuf, 0);
        } else {
            setenv("GST_PLUGIN_FEATURE_RANK",
                   "vaapidecodebin:NONE,vah264dec:NONE,vavp9dec:NONE,vaav1dec:NONE,av1dec:NONE,dav1ddec:NONE", 0);
        }
    }

    [NSApplication sharedApplication];

    PuntaWebController *ctrl = [[PuntaWebController alloc] init];
    [NSApp setDelegate: ctrl];
    [NSApp run];

    puntaWebDestroyEGLSurface();
    RELEASE(ctrl);
    RELEASE(pool);
    return 0;
}

#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

typedef struct {
    unichar ch;
    unsigned int fg;   /* 0x00RRGGBB, 0xFFFFFFFF = default */
    unsigned int bg;   /* 0x00RRGGBB, 0xFFFFFFFF = default */
    unsigned char attrs; /* bit 0: bold, bit 1: reverse, bit 2: underline */
} PuntaTermCell;

@protocol PuntaTermSessionDelegate <NSObject>
- (void) termSessionDidUpdate: (id)session;
- (void) termSessionDidExit: (id)session;
@end

@interface PuntaTermSession : NSObject
{
    int masterFd;
    pid_t childPid;
    int cols;
    int rows;
    int curX;
    int curY;
    int savedX;
    int savedY;
    int scrollTop;
    int scrollBot;
    BOOL altScreen;
    BOOL appCursorKeys;
    BOOL cursorVisible;
    BOOL childExited;

    unsigned int curFg;
    unsigned int curBg;
    unsigned char curAttrs;

    PuntaTermCell *grid;
    PuntaTermCell *altGrid;
    NSMutableArray *scrollback; /* NSData of PuntaTermCell[cols] */

    /* Parser state */
    int parseState; /* 0=normal, 1=ESC, 2=CSI, 3=OSC, 4=charset */
    char csiBuf[128];
    int csiLen;
    unsigned char utfBuf[8];
    int utfLen;
    int utfNeed;

    NSString *title;
    NSTimer *pollTimer;
    id<PuntaTermSessionDelegate> delegate;
}

- (id) initWithCols: (int)c rows: (int)r;
- (id) initWithCols: (int)c rows: (int)r workingDirectory: (NSString *)cwd;
- (void) setDelegate: (id<PuntaTermSessionDelegate>)del;
- (void) resizeCols: (int)c rows: (int)r;
- (void) sendBytes: (const char *)bytes length: (NSUInteger)len;
- (void) sendString: (NSString *)str;
- (void) clearScrollbackAndScreen;
- (void) closeSession;

- (int) cols;
- (int) rows;
- (int) curX;
- (int) curY;
- (BOOL) cursorVisible;
- (BOOL) appCursorKeys;
- (BOOL) altScreen;
- (NSUInteger) scrollbackCount;
- (const PuntaTermCell *) rowCellsAtDisplayRow: (int)dRow scrollOffset: (NSInteger)scrollOff outCols: (int *)outCols;
- (NSString *) title;

@end

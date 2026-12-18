#ifndef PuntaPREFICON_H
#define PuntaPREFICON_H

#import <AppKit/AppKit.h>
#import "../PuntaKit/PuntaTextFit.h"

static inline NSImage *makePuntaPaneIcon(CGFloat r, CGFloat g, CGFloat b)
{
    int w = 36, h = 36;
    NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes: NULL
                      pixelsWide: w
                      pixelsHigh: h
                   bitsPerSample: 8
                 samplesPerPixel: 4
                        hasAlpha: YES
                        isPlanar: NO
                  colorSpaceName: NSCalibratedRGBColorSpace
                     bytesPerRow: w * 4
                    bitsPerPixel: 32] autorelease];

    unsigned char *px = [rep bitmapData];
    unsigned char cr = (unsigned char)(r * 255.0);
    unsigned char cg = (unsigned char)(g * 255.0);
    unsigned char cb = (unsigned char)(b * 255.0);

    int x, y;
    for (y = 0; y < h; y++) {
        for (x = 0; x < w; x++) {
            unsigned char *p = px + (y * w + x) * 4;
            if (x < 2 || y < 2 || x >= w - 2 || y >= h - 2) {
                p[0] = 0; p[1] = 0; p[2] = 0; p[3] = 0;
            } else if (x == 2 || y == 2 || x == w - 3 || y == h - 3) {
                p[0] = 40; p[1] = 44; p[2] = 52; p[3] = 255;
            } else if (y < 8) {
                p[0] = 235; p[1] = 235; p[2] = 240; p[3] = 255;
            } else {
                p[0] = cr; p[1] = cg; p[2] = cb; p[3] = 255;
            }
        }
    }

    NSImage *img = [[[NSImage alloc] initWithSize: NSMakeSize(36.0, 36.0)] autorelease];
    [img addRepresentation: rep];
    return img;
}

#endif

#ifndef OS7THEME_H
#define OS7THEME_H

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import "OS7MenuProtocol.h"

@interface OS7Theme : GSTheme <OS7MenuClientProtocol>
{
    BOOL isMenuClient;
    BOOL observersRegistered;
    NSUInteger menuRevision;
    NSMutableDictionary *menuSnapshot;
}
- (void) exportCurrentMenu;
@end

#endif /* OS7THEME_H */

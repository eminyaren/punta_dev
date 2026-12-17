#ifndef PuntaTHEME_H
#define PuntaTHEME_H

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import "PuntaMenuProtocol.h"

@interface PuntaTheme : GSTheme <PuntaMenuClientProtocol>
{
    BOOL isMenuClient;
    BOOL observersRegistered;
    NSUInteger menuRevision;
    NSMutableDictionary *menuSnapshot;
}
- (void) exportCurrentMenu;
@end

#endif /* PuntaTHEME_H */

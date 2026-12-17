#ifndef PuntaMENUPROTOCOL_H
#define PuntaMENUPROTOCOL_H

#import <Foundation/Foundation.h>

#define Punta_MENU_SERVER_NAME @"PuntaMenuServer"

@protocol PuntaMenuClientProtocol
- (oneway void) executeMenuItemAtPath: (bycopy NSArray *)indexPath;
@end

@protocol PuntaStatusItemClientProtocol
- (oneway void) statusItemSelectedAction: (bycopy NSString *)itemId
                                actionId: (bycopy NSString *)actionId;
@end

@protocol PuntaMenuServerProtocol
- (oneway void) setActiveAppName: (bycopy NSString *)appName
                        menuTree: (bycopy NSArray *)menuTree
                          client: (id<PuntaMenuClientProtocol>)client;
- (oneway void) closeMenus;
- (oneway void) registerStatusItem: (bycopy NSString *)itemId
                             title: (bycopy NSString *)title
                          iconPath: (bycopy NSString *)iconPath
                         menuItems: (bycopy NSArray *)menuItems
                            client: (id<PuntaStatusItemClientProtocol>)client;
- (oneway void) unregisterStatusItem: (bycopy NSString *)itemId;
@end

#endif /* PuntaMENUPROTOCOL_H */

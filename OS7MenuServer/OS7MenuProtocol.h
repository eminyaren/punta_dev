#ifndef OS7MENUPROTOCOL_H
#define OS7MENUPROTOCOL_H

#import <Foundation/Foundation.h>

#define OS7_MENU_SERVER_NAME @"OS7MenuServer"

@protocol OS7MenuClientProtocol
- (oneway void) executeMenuItemAtPath: (bycopy NSArray *)indexPath;
@end

@protocol OS7StatusItemClientProtocol
- (oneway void) statusItemSelectedAction: (bycopy NSString *)itemId
                                actionId: (bycopy NSString *)actionId;
@end

@protocol OS7MenuServerProtocol
- (oneway void) setActiveAppName: (bycopy NSString *)appName
                        menuTree: (bycopy NSArray *)menuTree
                          client: (id<OS7MenuClientProtocol>)client;
- (oneway void) closeMenus;
- (oneway void) registerStatusItem: (bycopy NSString *)itemId
                             title: (bycopy NSString *)title
                          iconPath: (bycopy NSString *)iconPath
                         menuItems: (bycopy NSArray *)menuItems
                            client: (id<OS7StatusItemClientProtocol>)client;
- (oneway void) unregisterStatusItem: (bycopy NSString *)itemId;
@end

#endif /* OS7MENUPROTOCOL_H */

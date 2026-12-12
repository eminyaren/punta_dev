include $(GNUSTEP_MAKEFILES)/common.make

SUBPROJECTS = OS7Display OS7Wallpaper OS7Network OS7Sound OS7DesktopUI OS7Mouse OS7Keyboard OS7Power OS7System OS7Users OS7Internet OS7DateTime OS7Fonts OS7StartupDisk

include $(GNUSTEP_MAKEFILES)/aggregate.make

after-install::
	rm -rf $(HOME)/GNUstep/Library/Bundles/OS7*.prefPane $(HOME)/GNUstep/Library/PreferencePanes/OS7*.prefPane
	mkdir -p $(GNUSTEP_LOCAL_LIBRARY)/Bundles
	rm -rf $(GNUSTEP_LOCAL_LIBRARY)/Bundles/OS7*.prefPane
	cp -r OS7Display/OS7Display.prefPane OS7Wallpaper/OS7Wallpaper.prefPane OS7Network/OS7Network.prefPane OS7Sound/OS7Sound.prefPane OS7DesktopUI/OS7DesktopUI.prefPane OS7Mouse/OS7Mouse.prefPane OS7Keyboard/OS7Keyboard.prefPane OS7Power/OS7Power.prefPane OS7System/OS7System.prefPane OS7Users/OS7Users.prefPane OS7Internet/OS7Internet.prefPane OS7DateTime/OS7DateTime.prefPane OS7Fonts/OS7Fonts.prefPane OS7StartupDisk/OS7StartupDisk.prefPane $(GNUSTEP_LOCAL_LIBRARY)/Bundles/

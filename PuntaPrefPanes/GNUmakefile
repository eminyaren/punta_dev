include $(GNUSTEP_MAKEFILES)/common.make

SUBPROJECTS = PuntaDisplay PuntaWallpaper PuntaNetwork PuntaSound PuntaDesktopUI PuntaMouse PuntaKeyboard PuntaPower PuntaSystem PuntaUsers PuntaInternet PuntaDateTime PuntaFonts PuntaStartupDisk

include $(GNUSTEP_MAKEFILES)/aggregate.make

after-install::
	rm -rf $(HOME)/Library/Bundles/Punta*.prefPane $(HOME)/Library/PreferencePanes/Punta*.prefPane
	mkdir -p $(GNUSTEP_LOCAL_LIBRARY)/Bundles
	rm -rf $(GNUSTEP_LOCAL_LIBRARY)/Bundles/Punta*.prefPane
	cp -r PuntaDisplay/PuntaDisplay.prefPane PuntaWallpaper/PuntaWallpaper.prefPane PuntaNetwork/PuntaNetwork.prefPane PuntaSound/PuntaSound.prefPane PuntaDesktopUI/PuntaDesktopUI.prefPane PuntaMouse/PuntaMouse.prefPane PuntaKeyboard/PuntaKeyboard.prefPane PuntaPower/PuntaPower.prefPane PuntaSystem/PuntaSystem.prefPane PuntaUsers/PuntaUsers.prefPane PuntaInternet/PuntaInternet.prefPane PuntaDateTime/PuntaDateTime.prefPane PuntaFonts/PuntaFonts.prefPane PuntaStartupDisk/PuntaStartupDisk.prefPane $(GNUSTEP_LOCAL_LIBRARY)/Bundles/

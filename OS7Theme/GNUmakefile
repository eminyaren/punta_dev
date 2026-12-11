include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = OS7
BUNDLE_EXTENSION = .theme
OS7_PRINCIPAL_CLASS = OS7Theme
OS7_OBJC_FILES = OS7Theme.m OS7FileDialog.m
OS7_BUNDLE_LIBS = -lgnustep-gui -lgnustep-base
ADDITIONAL_INCLUDE_DIRS = -I../OS7MenuServer

GNUSTEP_INSTALLATION_DOMAIN = LOCAL
BUNDLE_INSTALL_DIR = $(GNUSTEP_LOCAL_LIBRARY)/Themes

include $(GNUSTEP_MAKEFILES)/bundle.make

after-install::
	@rm -rf $(HOME)/GNUstep/Library/Themes/OS7.theme
	@mkdir -p $(BUNDLE_INSTALL_DIR)/OS7.theme/Resources
	@printf '{\n  "NSPrincipalClass" = "OS7Theme";\n  "NSExecutable" = "OS7";\n  "GSThemeAuthors" = ("OS7 Gemini");\n  "GSThemeDetails" = "Modernized System 7 Theme";\n  "GSThemeVersion" = "0.1";\n}\n' > $(BUNDLE_INSTALL_DIR)/OS7.theme/Resources/Info-gnustep.plist
	@cp $(BUNDLE_INSTALL_DIR)/OS7.theme/Resources/Info-gnustep.plist OS7.theme/Resources/Info-gnustep.plist
	@chmod -R a+rX $(BUNDLE_INSTALL_DIR)/OS7.theme

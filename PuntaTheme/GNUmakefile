include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = Punta
BUNDLE_EXTENSION = .theme
Punta_PRINCIPAL_CLASS = PuntaTheme
Punta_OBJC_FILES = PuntaTheme.m PuntaFileDialog.m
Punta_BUNDLE_LIBS = -lgnustep-gui -lgnustep-base
ADDITIONAL_INCLUDE_DIRS = -I../PuntaMenuServer

GNUSTEP_INSTALLATION_DOMAIN = LOCAL
BUNDLE_INSTALL_DIR = $(GNUSTEP_LOCAL_LIBRARY)/Themes

include $(GNUSTEP_MAKEFILES)/bundle.make

after-install::
	@rm -rf $(HOME)/Library/Themes/Punta.theme
	@mkdir -p $(BUNDLE_INSTALL_DIR)/Punta.theme/Resources
	@printf '{\n  "NSPrincipalClass" = "PuntaTheme";\n  "NSExecutable" = "Punta";\n  "GSThemeAuthors" = ("Punta OS");\n  "GSThemeDetails" = "Modernized System 7 Theme";\n  "GSThemeVersion" = "0.1";\n}\n' > $(BUNDLE_INSTALL_DIR)/Punta.theme/Resources/Info-gnustep.plist
	@cp $(BUNDLE_INSTALL_DIR)/Punta.theme/Resources/Info-gnustep.plist Punta.theme/Resources/Info-gnustep.plist
	@chmod -R a+rX $(BUNDLE_INSTALL_DIR)/Punta.theme

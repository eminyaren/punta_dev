include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Web
Web_OBJC_FILES = main.m PuntaCEFBridge.m
Web_RESOURCE_FILES = WebInfo.plist PuntaWeb.tiff

CEF_DIR ?= $(firstword $(wildcard /tmp/punta-cef-sdk ../iso/cef-sdk /Applications/Web.app/Resources/cef))

ADDITIONAL_OBJCFLAGS += -O3 -I$(CEF_DIR)
ADDITIONAL_GUI_LIBS  += -L$(CEF_DIR)/Release -L$(CEF_DIR) -lcef \
                        -Wl,-rpath,'$$ORIGIN/Resources/cef' \
                        -lX11 -lXext -lm

include $(GNUSTEP_MAKEFILES)/application.make

include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = OS7Web
OS7Web_OBJC_FILES = main.m
OS7Web_RESOURCE_FILES = OS7WebInfo.plist OS7Web.tiff

WPE_CFLAGS = $(shell pkg-config --cflags wpe-webkit-2.0) \
             $(shell pkg-config --cflags wpebackend-fdo-1.0) \
             $(shell pkg-config --cflags wpe-1.0) \
             $(shell pkg-config --cflags wayland-server 2>/dev/null)

WPE_LIBS   = $(shell pkg-config --libs wpe-webkit-2.0) \
             $(shell pkg-config --libs wpebackend-fdo-1.0) \
             $(shell pkg-config --libs wpe-1.0) \
             $(shell pkg-config --libs wayland-server 2>/dev/null)

ADDITIONAL_OBJCFLAGS += -O3 $(WPE_CFLAGS)
ADDITIONAL_GUI_LIBS  += $(WPE_LIBS)

include $(GNUSTEP_MAKEFILES)/application.make

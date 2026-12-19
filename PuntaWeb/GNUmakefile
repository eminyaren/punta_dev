include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Web
Web_OBJC_FILES = main.m
Web_RESOURCE_FILES = WebInfo.plist PuntaWeb.tiff

WPE_CFLAGS = $(shell pkg-config --cflags wpe-webkit-2.0) \
             $(shell pkg-config --cflags wpebackend-fdo-1.0) \
             $(shell pkg-config --cflags wpe-1.0) \
             $(shell pkg-config --cflags wayland-server 2>/dev/null)

WPE_LIBS   = $(shell pkg-config --libs wpe-webkit-2.0) \
             $(shell pkg-config --libs wpebackend-fdo-1.0) \
             $(shell pkg-config --libs wpe-1.0) \
             $(shell pkg-config --libs wayland-server 2>/dev/null)

ADDITIONAL_OBJCFLAGS += -O3 $(WPE_CFLAGS)
ADDITIONAL_GUI_LIBS  += $(WPE_LIBS) -lEGL -lGLESv2 -lX11 -lXext -lm

include $(GNUSTEP_MAKEFILES)/application.make

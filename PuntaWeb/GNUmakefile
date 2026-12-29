include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = Web
Web_OBJC_FILES = main.m PuntaCEFBridge.m
Web_RESOURCE_FILES = WebInfo.plist PuntaWeb.tiff

# Require a single complete CEF SDK containing headers, shared library, and resources together
# Allow clean/distclean targets even when CEF SDK is missing or moved
CEF_DIR ?= $(firstword $(foreach d,/tmp/punta-cef-sdk ../iso/cef-sdk,$(if $(and $(wildcard $(d)/include/cef_api_hash.h),$(wildcard $(d)/Release/libcef.so),$(wildcard $(d)/Resources/icudtl.dat)),$(d))))
ifneq ($(filter-out clean distclean internal-clean internal-distclean,$(if $(MAKECMDGOALS),$(MAKECMDGOALS),all)),)
ifeq ($(strip $(CEF_DIR)),)
$(error Complete CEF SDK not found (need include/cef_api_hash.h, Release/libcef.so, and Resources/icudtl.dat in /tmp/punta-cef-sdk or ../iso/cef-sdk))
endif
endif

ifneq ($(strip $(CEF_DIR)),)
ADDITIONAL_OBJCFLAGS += -O3 -I$(CEF_DIR)
ADDITIONAL_GUI_LIBS  += -L$(CEF_DIR)/Release -L$(CEF_DIR) -lcef \
                        -Wl,-rpath,'$$ORIGIN/Resources/cef' \
                        -lX11 -lXext -lm
endif

include $(GNUSTEP_MAKEFILES)/application.make

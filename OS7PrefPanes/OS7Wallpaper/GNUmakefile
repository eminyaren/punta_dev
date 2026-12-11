include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = OS7Wallpaper
BUNDLE_EXTENSION = .prefPane
OS7Wallpaper_OBJC_FILES = OS7WallpaperPane.m
OS7Wallpaper_RESOURCE_FILES = icon.tiff wallpapers/wp_platinum_waves.png wallpapers/wp_os7_horizon.png wallpapers/wp_aqua_graphite.png wallpapers/wp_emerald_grid.png wallpapers/wp_warm_sand.png wallpapers/wp_night_aurora.png
OS7Wallpaper_PRINCIPAL_CLASS = OS7WallpaperPane
OS7Wallpaper_BUNDLE_LIBS += -lPreferencePanes

GNUSTEP_INSTALLATION_DOMAIN = USER
BUNDLE_INSTALL_DIR = $(GNUSTEP_USER_LIBRARY)/PreferencePanes

include $(GNUSTEP_MAKEFILES)/bundle.make

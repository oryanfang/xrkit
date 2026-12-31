include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = xrkitPrefs
xrkitPrefs_FILES = $(wildcard *.m) ../Shared/XRKReport.m
xrkitPrefs_FRAMEWORKS = UIKit CoreImage
xrkitPrefs_PRIVATE_FRAMEWORKS = Preferences
xrkitPrefs_INSTALL_PATH = /Library/PreferenceBundles
xrkitPrefs_CFLAGS = -fobjc-arc -I../Shared

include $(THEOS_MAKE_PATH)/bundle.mk

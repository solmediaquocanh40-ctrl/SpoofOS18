TARGET := iphone:clang:16.5:15.0
ARCHS := arm64 arm64e
THEOS_PACKAGE_SCHEME := rootless

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = SpoofOS18Prefs

SpoofOS18Prefs_FILES = SOSRootListController.m SOSAppListController.m
SpoofOS18Prefs_FRAMEWORKS = UIKit Foundation
SpoofOS18Prefs_PRIVATE_FRAMEWORKS = Preferences
SpoofOS18Prefs_INSTALL_PATH = /Library/PreferenceBundles
SpoofOS18Prefs_CFLAGS = -fobjc-arc -Wno-deprecated-declarations

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage:: ; mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences && cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/SpoofOS18Prefs.plist

TARGET := iphone:clang:latest:15.0
ARCHS := arm64
THEOS_PACKAGE_SCHEME := rootless

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = SpoofOS18Prefs

SpoofOS18Prefs_FILES = SOSRootListController.m SOSAppListController.m
SpoofOS18Prefs_FRAMEWORKS = UIKit Foundation
SpoofOS18Prefs_PRIVATE_FRAMEWORKS = Preferences
SpoofOS18Prefs_INSTALL_PATH = /Library/PreferenceBundles
SpoofOS18Prefs_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
SpoofOS18Prefs_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist $(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/SpoofOS18Prefs.plist$(ECHO_END)

TARGET := iphone:clang:16.5:15.0
ARCHS := arm64 arm64e
THEOS_PACKAGE_SCHEME := rootless

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SpoofOS18

SpoofOS18_FILES = Tweak.x
SpoofOS18_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
SpoofOS18_FRAMEWORKS = UIKit Foundation

include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += SpoofOS18Prefs
include $(THEOS_MAKE_PATH)/aggregate.mk

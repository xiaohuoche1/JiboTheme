export TARGET = iphone:clang:16.5:15.0
export ARCHS = arm64 arm64e
export DEBUG = 0
export FINALPACKAGE = 1
export THEOS_PACKAGE_SCHEME ?= rootless

include $(THEOS)/makefiles/common.mk

INSTALL_TARGET_PROCESSES = WeChat Preferences

TWEAK_NAME = JiboTheme

JiboTheme_FILES = \
	API/JBTCommon.m \
	API/JBTZip.m \
	API/JBTTheme.m \
	API/JBTImageUtil.m \
	API/JBTThemeManager.m \
	API/JBTBottomBar.m \
	Hooks/JBTHooks.xm \
	UI/JBTThemeCenter.m

JiboTheme_CFLAGS = -fobjc-arc -Wno-deprecated-declarations -Wno-unused-function
JiboTheme_FRAMEWORKS = UIKit Foundation CoreGraphics CoreImage
JiboTheme_LIBRARIES = z

include $(THEOS_MAKE_PATH)/tweak.mk

BUNDLE_NAME = JiboThemePrefs

JiboThemePrefs_INSTALL_PATH = /Library/PreferenceBundles
JiboThemePrefs_FILES = Prefs/JiboThemePrefs.m
JiboThemePrefs_CFLAGS = -fobjc-arc -IPrefs/include
JiboThemePrefs_FRAMEWORKS = UIKit Foundation
JiboThemePrefs_LIBRARIES = z

include $(THEOS_MAKE_PATH)/bundle.mk

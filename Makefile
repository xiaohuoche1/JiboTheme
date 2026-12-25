ARCHS = arm64
TARGET = iphone:clang:latest:15.0
INSTALL_TARGET_PROCESSES = WeChat

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = JiboTheme
JiboTheme_FILES = Tweak.xm
JiboTheme_CFLAGS = -fobjc-arc
JiboTheme_FRAMEWORKS = UIKit Foundation UniformTypeIdentifiers
JiboTheme_LIBRARIES = z

include $(THEOS_MAKE_PATH)/tweak.mk

ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333

333_FILES = Tweak.xm Menu.mm
333_CFLAGS = -fobjc-arc -I./Menu
333_CCFLAGS = -std=c++11 -I./Menu
333_LDFLAGS = -framework UIKit -framework Foundation -framework CoreGraphics -framework Metal -framework MetalKit

# Добавляем иконку Леона в сборку
333_RESOURCE_FILES = icon.png

include $(THEOS_MAKE_PATH)/tweak.mk

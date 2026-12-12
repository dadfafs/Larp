ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333

333_FILES = Tweak.xm Menu.mm imgui.cpp imgui_draw.cpp imgui_tables.cpp imgui_widgets.cpp imgui_impl_metal.mm

# Отключаем ошибки из-за устаревших методов iOS
333_CFLAGS = -fobjc-arc -I. -Wno-deprecated-declarations -Wno-error
333_CCFLAGS = -std=c++11 -I. -Wno-deprecated-declarations -Wno-error
333_LDFLAGS = -framework UIKit -framework Foundation -framework CoreGraphics -framework Metal -framework MetalKit

333_RESOURCE_FILES = icon.png

include $(THEOS_MAKE_PATH)/tweak.mk

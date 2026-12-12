ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333

333_FILES = Tweak.xm Menu.mm imgui.cpp imgui_draw.cpp imgui_tables.cpp imgui_widgets.cpp imgui_impl_metal.mm

333_USE_SUBSTRATE = 0
333_OBJ_FILES = libdobby.a

333_CFLAGS = -fobjc-arc -I. -Wno-everything -Wno-deprecated-declarations -fvisibility=hidden -O2
333_CCFLAGS = -std=c++11 -I. -Wno-everything -Wno-deprecated-declarations -fvisibility=hidden -O2 -fno-exceptions -fno-rtti

333_LDFLAGS = -framework UIKit -framework Foundation -framework CoreGraphics -framework Metal -framework MetalKit -framework CoreFoundation -framework Security -framework SystemConfiguration

333_RESOURCE_FILES = Samson.ttf

include $(THEOS_MAKE_PATH)/tweak.mk

ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333
333_FILES = Tweak.xm Menu.mm imgui.cpp imgui_draw.cpp imgui_tables.cpp imgui_widgets.cpp imgui_impl_metal.mm

# Никакого substrate!
333_CFLAGS = -fobjc-arc -I. -Wno-everything
333_CCFLAGS = -std=c++11 -I. -Wno-everything
333_LDFLAGS = -framework UIKit -framework Foundation -framework CoreGraphics -framework Metal -framework MetalKit

# Убрали ресурсы, так как картинка теперь в Base64
include $(THEOS_MAKE_PATH)/tweak.mk

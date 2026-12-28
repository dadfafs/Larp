
ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333

333_FILES = \
    Tweak.xm \
    Menu.mm \
    imgui.cpp \
    imgui_draw.cpp \
    imgui_tables.cpp \
    imgui_widgets.cpp \
    imgui_impl_metal.mm

333_CFLAGS = -fobjc-arc -I. -Wno-everything
333_CXXFLAGS = -std=c++17 -fobjc-arc -I. -Wno-everything

333_FRAMEWORKS = \
    UIKit \
    Foundation \
    CoreGraphics \
    Metal \
    MetalKit

333_RESOURCE_FILES = Baloo2-Bold.ttf

include $(THEOS_MAKE_PATH)/tweak.mk

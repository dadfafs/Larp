ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333

333_FILES = Tweak.xm Menu/Menu.mm KittyMemory/KittyMemory.cpp
333_CFLAGS = -fobjc-arc -I./Menu -I./KittyMemory
333_CCFLAGS = -std=c++11 -I./Menu -I./KittyMemory
333_LDFLAGS = -framework UIKit -framework Foundation -framework CoreGraphics

include $(THEOS_MAKE_PATH)/tweak.mk

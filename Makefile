ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333

# Только наши файлы и ImGui
333_FILES = Tweak.xm Menu.mm imgui.cpp imgui_draw.cpp imgui_tables.cpp imgui_widgets.cpp imgui_impl_metal.mm

# Отключаем Substrate
333_USE_SUBSTRATE = 0

# Подключаем Dobby
333_OBJ_FILES = libdobby.a

# Флаги
333_CFLAGS = -fobjc-arc -I. -Wno-everything
333_CCFLAGS = -std=c++11 -I. -Wno-everything
333_LDFLAGS = -framework UIKit -framework Foundation -framework CoreGraphics -framework Metal -framework MetalKit

# Подключаем картинку Леона
333_RESOURCE_FILES = icon.png Baloo2-Bold.ttf

include $(THEOS_MAKE_PATH)/tweak.mk

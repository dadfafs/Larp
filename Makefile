ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333

# Все файлы, которые участвуют в сборке
333_FILES = Tweak.xm Menu.mm imgui.cpp imgui_draw.cpp imgui_tables.cpp imgui_widgets.cpp imgui_impl_metal.mm

# ОТКЛЮЧАЕМ SUBSTRATE (чтобы KSign его не вшивал)
333_USE_SUBSTRATE = 0

# ПОДКЛЮЧАЕМ DOBBY (файл libdobby.a должен лежать в корне)
333_OBJ_FILES = libdobby.a

# Флаги компиляции
333_CFLAGS = -fobjc-arc -I. -Wno-everything
333_CCFLAGS = -std=c++11 -I. -Wno-everything
333_LDFLAGS = -framework UIKit -framework Foundation -framework CoreGraphics -framework Metal -framework MetalKit

include $(THEOS_MAKE_PATH)/tweak.mk

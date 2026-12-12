ARCHS = arm64
TARGET = iphone:clang:latest:14.0

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333

# Все файлы нашего проекта и движка ImGui
333_FILES = Tweak.xm Menu.mm imgui.cpp imgui_draw.cpp imgui_tables.cpp imgui_widgets.cpp imgui_impl_metal.mm

# ОТКЛЮЧАЕМ SUBSTRATE (чтобы античит не палил стандартную библиотеку)
333_USE_SUBSTRATE = 0

# ПОДКЛЮЧАЕМ DOBBY (убедись, что libdobby.a лежит в корне!)
333_OBJ_FILES = libdobby.a

# Флаги компиляции: -Wno-everything убирает все предупреждения Apple
333_CFLAGS = -fobjc-arc -I. -Wno-everything
333_CCFLAGS = -std=c++11 -I. -Wno-everything

# Подключаем ВСЕ фреймворки, которые нужны новому коду
# Security и CommonCrypto - для перехвата хэшей (CC_MD5, CC_SHA256)
# SystemConfiguration - для системных вызовов
333_LDFLAGS = -framework UIKit -framework Foundation -framework CoreGraphics -framework Metal -framework MetalKit -framework CoreFoundation -framework Security -framework SystemConfiguration

# Ресурсы (твой шрифт, иконка, если используешь)
# Если картинка Леона зашита в Base64, icon.png можно убрать, но пусть будет
333_RESOURCE_FILES = icon.png Samson.ttf

include $(THEOS_MAKE_PATH)/tweak.mk

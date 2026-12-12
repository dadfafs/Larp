ARCHS = arm64
#arm64e
DEBUG = 0
FINALPACKAGE = 1
FOR_RELEASE = 1

# 0 to treat warnings as errors, 1 otherwise.
IGNORE_WARNINGS=0

# 0 to compile for rootful jailbreaks, 1 otherwise.
ROOTLESS = 0
ifeq ($(ROOTLESS), 1)
THEOS_PACKAGE_SCHEME = rootless
endif

# only set this to 1 if you are on mobile theos
MOBILE_THEOS=1
ifeq ($(MOBILE_THEOS),1)
  SDK_PATH = $(THEOS)/sdks/iPhoneOS11.2.sdk/
  $(info ===> Setting SYSROOT to $(SDK_PATH)...)
  SYSROOT = $(SDK_PATH)
else
  TARGET = iphone:clang:latest:8.0
endif

## Common frameworks ##
PROJ_COMMON_FRAMEWORKS = UIKit Foundation Security QuartzCore CoreGraphics CoreText

## source files ##
KITTYMEMORY_SRC = $(wildcard KittyMemory/*.cpp)
SCLALERTVIEW_SRC = $(wildcard SCLAlertView/*.m)
MENU_SRC = Menu.mm

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = 333
333_CFLAGS = -fobjc-arc
333_CCFLAGS = -std=c++11 -fno-rtti -fno-exceptions -DNDEBUG

ifeq ($(IGNORE_WARNINGS),1)
 333_CFLAGS += -w
 333_CCFLAGS += -w
endif

333_FILES = Tweak.xm $(MENU_SRC) $(KITTYMEMORY_SRC) $(SCLALERTVIEW_SRC)
333_LIBRARIES += substrate
333_FRAMEWORKS = $(PROJ_COMMON_FRAMEWORKS)

# GO_EASY_ON_ME = 1
include $(THEOS_MAKE_PATH)/tweak.mk

internal-package-check::
	@chmod 777 versionCheck.sh # Give permission to script
	@./versionCheck.sh # Script to verify template's current version

after-install::
	install.exec "killall -9 333 || :"

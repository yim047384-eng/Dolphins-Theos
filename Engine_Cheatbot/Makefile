# Universal Makefile — Jailbreak (Deb) + Sideloadly (Dylib)

DEBUG = 0
FINALPACKAGE = 1
FOR_RELEASE = 1
THEOS_PACKAGE_SCHEME = rootless

TARGET = iphone:clang:latest:14.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = cheatbotowner

cheatbotowner_FILES = $(shell find CheatbotEngine -name '*.cpp' -o -name '*.mm' -o -name '*.m') \
                      $(shell find Titanox/libtitanox -name '*.cpp' -o -name '*.mm' -o -name '*.m' -o -name '*.c')

COMMON_INCLUDES = -DHAS_DOBBY \
                  -ICheatbotEngine \
                  -ICheatbotEngine/Dobby \
                  -ICheatbotEngine/imgui \
                  -ICheatbotEngine/imgui/Metal \
                  -ITitanox/libtitanox \
                  -ITitanox/libtitanox/libtitanox \
                  -ITitanox/libtitanox/fishhook \
                  -ITitanox/libtitanox/brk_hook/Hook \
                  -ITitanox/libtitanox/static-inline-hook \
                  -ITitanox/libtitanox/vm_funcs \
                  -ITitanox/libtitanox/mempatch \
                  -ITitanox/libtitanox/MemX \
                  -ITitanox/libtitanox/utils

# C / Objective-C (.c, .m)
cheatbotowner_CFLAGS = -fobjc-arc -w -Wno-error -std=gnu11 -O3 $(COMMON_INCLUDES)

# C++ / Objective-C++ (.cpp, .mm)
cheatbotowner_CCFLAGS = -fobjc-arc -w -Wno-error -std=c++17 -O3 $(COMMON_INCLUDES)

cheatbotowner_FRAMEWORKS = UIKit Foundation Metal MetalKit QuartzCore AVFoundation CoreFoundation WebKit SystemConfiguration AdSupport IOKit Security MediaPlayer Accelerate

cheatbotowner_LIBRARIES = c++
cheatbotowner_LDFLAGS = -F. -framework JRMemory -LCheatbotEngine/Dobby -ldobby_fixed
cheatbotowner_STRIP = 1

include $(THEOS_MAKE_PATH)/tweak.mk

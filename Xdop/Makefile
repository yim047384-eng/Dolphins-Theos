# Universal Makefile for iOS ESP (Jailbreak + Sideloadly/E-Sign)

DEBUG = 0
FINALPACKAGE = 1
FOR_RELEASE = 1
THEOS_PACKAGE_SCHEME = rootless

TARGET = iphone:clang:latest:14.0
ARCHS = arm64

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ESP

# Automatically grab all source files from your folders
ESP_FILES = $(wildcard ESP/*.mm) $(wildcard ESP/*.cpp) $(wildcard ESP/*.m) \
            $(wildcard SDK/*.cpp) $(wildcard SDK/*.mm) \
            $(wildcard ESP/imgui/*.mm) $(wildcard ESP/imgui/*.cpp) \
            $(wildcard KittyMemory/*.cpp) $(wildcard KittyMemory/*.mm)

# Compiler Flags & Include Paths (added -F. for JRMemory)
ESP_CFLAGS = -fobjc-arc -w -Wno-error -std=gnu++17 -O3 \
             -I./ESP \
             -I./SDK \
             -I./ESP/imgui \
             -I./ESP/imgui/Metal \
             -I./KittyMemory \
             -I.

ESP_CCFLAGS = $(ESP_CFLAGS)

# Frameworks required for ImGui and Game Engine
ESP_FRAMEWORKS = UIKit Foundation Metal MetalKit QuartzCore AVFoundation CoreFoundation WebKit SystemConfiguration AdSupport IOKit Security MediaPlayer Accelerate

# Link Libraries & JRMemory Framework (Crucial for memory read/write on non-JB)
ESP_LIBRARIES = c++
ESP_LDFLAGS = -F. -framework JRMemory

ESP_STRIP = 1

include $(THEOS_MAKE_PATH)/tweak.mk

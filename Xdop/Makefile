ARCHS = arm64
TARGET = iphone:clang:latest:15.0
DEBUG = 0
FINALPACKAGE = 1
FOR_RELEASE = 1

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = ESP

ESP_FRAMEWORKS = UIKit Foundation Security QuartzCore CoreGraphics CoreText AVFoundation Accelerate GLKit SystemConfiguration GameController IOKit Metal MetalKit

ESP_CCFLAGS = -w -std=gnu++17 -fno-rtti -fno-exceptions -DNDEBUG -fobjc-arc
ESP_CFLAGS = -w -fobjc-arc -Wno-deprecated-declarations -Wno-unused-variable -Wno-unused-value

ESP_CFLAGS += -I./ESP -I./SDK -I./KittyMemory -I./ESP/imgui

ESP_FILES = $(wildcard ESP/*.mm) $(wildcard ESP/*.cpp) $(wildcard SDK/*.cpp) $(wildcard ESP/imgui/*.mm) $(wildcard ESP/imgui/*.cpp) $(wildcard KittyMemory/*.cpp) $(wildcard KittyMemory/*.mm)

include $(THEOS_MAKE_PATH)/tweak.mk

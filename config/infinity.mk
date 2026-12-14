#
# Project Infinity X features on LieppOS (owner decision 2026-12-13).
#
# common_full_phone.mk includes this file only when the Infinity X sources are
# in the tree (packages/apps/InfinitySuite), i.e. after
# lineage-24-work/infx/tools/infx-switch.sh on. Taken from vendor/infinity
# config/common.mk and vendor/extras/prebuilts.mk, without: Infinity branding,
# boot animation, Updater, Pixel GMS / sounds / themepicker, GameSpace,
# OmniJaws, the status bar height overlay (the device sets its own) and the
# Play Integrity / TrickyStore / game props spoofing (removed from the sources).
#

# Apps and services
PRODUCT_PACKAGES += \
    AxQuickLook \
    AxSandbox \
    AxThemeStore \
    LMOFreeform \
    LMOFreeformSidebar \
    OmniStyle \
    LiepposInfxSystemUIOverlay

# Theme, font, icon and clock overlays
include packages/overlays/Themes/themes.mk

# TensorFlow Lite JNI libraries (Settings, FaceUnlock). vendor/extras'
# ax_tflite/common.mk also lists libtensorflowlite_xnnpack_jni, which no
# module in the tree provides.
PRODUCT_PACKAGES += \
    libtensorflowlite_jni \
    libtensorflowlite_gpu_jni
PRODUCT_ARTIFACT_PATH_REQUIREMENT_ALLOWED_LIST += \
    system/lib/libtensorflowlite_jni.so \
    system/lib64/libtensorflowlite_jni.so \
    system/lib/libtensorflowlite_gpu_jni.so \
    system/lib64/libtensorflowlite_gpu_jni.so

# Lock screen widgets (glanceable hub) and IME navigation bar spacing
PRODUCT_PACKAGES += \
    GlanceableHubConfigOverlay \
    GlanceableHubSettingsConfigOverlay \
    GlanceableHubSettingsConfigOverlay2022 \
    GlanceableHubSysuiConfigOverlay \
    ImeNavBarSpaceOverlay

# Lock screen clock plugins: Google prebuilts, so only with Google apps
ifeq ($(LIEPPOS_FLAVOR),gapps)
PRODUCT_PACKAGES += \
    SystemUIClocks-BigNum \
    SystemUIClocks-Calligraphy \
    SystemUIClocks-Growth \
    SystemUIClocks-Inflate \
    SystemUIClocks-Metro \
    SystemUIClocks-NumOverlap
endif

# Face unlock (camera based, AOSPA sense service)
PRODUCT_PACKAGES += \
    FaceUnlock
PRODUCT_SYSTEM_EXT_PROPERTIES += \
    ro.face.sense_service=true
PRODUCT_COPY_FILES += \
    frameworks/native/data/etc/android.hardware.biometrics.face.xml:$(TARGET_COPY_OUT_SYSTEM_EXT)/etc/permissions/android.hardware.biometrics.face.xml

# Blur (the user enables it in Settings)
PRODUCT_SYSTEM_EXT_PROPERTIES += \
    ro.sf.blurs_are_expensive=1 \
    ro.surface_flinger.supports_background_blur=1 \
    ro.launcher.blur.appLaunch=0 \
    persist.sys.sf.disable_blurs=1

# Cloned apps (Sandbox) need these installed for every user type
PRODUCT_COPY_FILES += \
    vendor/lieppos/infx/preinstalled-packages-platform-infinity-product.xml:$(TARGET_COPY_OUT_PRODUCT)/etc/sysconfig/preinstalled-packages-platform-infinity-product.xml

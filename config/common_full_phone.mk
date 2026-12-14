#
# LieppOS ROM configuration for full device builds (LineageOS 24 trees).
#
# device/<vendor>/<device>/lineage_<device>.mk inherits this file instead of
# vendor/lineage/config/common_full_phone.mk when vendor/lieppos is present.
# It is the LineageOS phone configuration plus exactly one LieppOS flavor:
#
#   LIEPPOS_FLAVOR=personal  complete microG + Aurora Store (owner build)
#   LIEPPOS_FLAVOR=semi      complete microG + Aurora Store
#   LIEPPOS_FLAVOR=vanilla   no microG, no Google apps (default)
#   LIEPPOS_FLAVOR=gapps     Google apps from MindTheGapps (vendor/gapps,
#                            optional manifest gapps.xml in the manifest repo)
#
# The GSI products in device/phh/treble use flavors/<flavor>.mk together with
# lieppos.mk instead; both paths share flavors/microg-common.mk.
#
# Select the flavor through the environment (lineage-24.0/build.sh sets it):
#   LIEPPOS_FLAVOR=semi m
# Changing the flavor in an existing out/ needs `m installclean` first, or
# files of the previous flavor stay in the staging directories; build.sh does
# this automatically and tools/check-flavor.py verifies the result.
#

$(call inherit-product, vendor/lineage/config/common_full_phone.mk)

LIEPPOS_FLAVORS := gapps personal semi vanilla
LIEPPOS_FLAVOR ?= vanilla
ifneq ($(words $(LIEPPOS_FLAVOR)),1)
$(error LIEPPOS_FLAVOR must be exactly one of: $(LIEPPOS_FLAVORS))
endif
ifeq ($(filter $(LIEPPOS_FLAVOR),$(LIEPPOS_FLAVORS)),)
$(error Unknown LIEPPOS_FLAVOR '$(LIEPPOS_FLAVOR)'; use one of: $(LIEPPOS_FLAVORS))
endif

# vendor/lineage/config/partner_gms.mk would add vendor/partner_gms (microG +
# F-Droid, or Google GMS) on top of the selected flavor.
ifeq ($(WITH_GMS),true)
$(error WITH_GMS=true conflicts with LieppOS flavors; use LIEPPOS_FLAVOR=gapps for Google apps)
endif

# Google apps: MindTheGapps, the GApps package LineageOS recommends, built
# inline as its README describes (inherit vendor/gapps/<arch>/<arch>-vendor.mk).
# No microG, so restricted signature spoofing stays off.
ifeq ($(LIEPPOS_FLAVOR),gapps)
ifeq ($(wildcard vendor/gapps/arm64/arm64-vendor.mk),)
$(error LIEPPOS_FLAVOR=gapps needs MindTheGapps in vendor/gapps: add gapps.xml from the LieppOS manifest repo to .repo/local_manifests and repo sync vendor/gapps)
endif
$(call inherit-product, vendor/gapps/arm64/arm64-vendor.mk)
endif

ifneq ($(filter personal semi,$(LIEPPOS_FLAVOR)),)
$(call inherit-product, vendor/lieppos/flavors/microg-common.mk)
endif

ifneq ($(filter gapps vanilla,$(LIEPPOS_FLAVOR)),)
# No microG: restricted spoofing stays off even on userdebug builds.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.lieppos.microg_restricted_spoofing=false
endif

# GApps, vanilla and semi: TinyScreenService (apps/TinyScreenService) powers the rear
# sub-screen off at boot and disables its touch panel, which otherwise shows
# the stock logo permanently and sends its touches to the main display.
ifneq ($(filter gapps semi vanilla,$(LIEPPOS_FLAVOR)),)
PRODUCT_PACKAGES += \
    TinyScreenService
endif

# Personal flavor: rear sub-screen app (TinyDisplay, apps/TinyDisplay) and its
# touch daemon. The daemon's SELinux policy lives in the device tree.
ifeq ($(LIEPPOS_FLAVOR),personal)
PRODUCT_PACKAGES += \
    TinyDisplay
endif

PRODUCT_PRODUCT_PROPERTIES += \
    ro.lieppos.flavor=$(LIEPPOS_FLAVOR)

# AOSP GNSS configuration (SUPL and NTP servers). The stock vendor image has no
# gps.conf, and the MediaTek GNSS HAL uses its own agps profiles, so without
# this the framework runs on built-in defaults. Same file as the GSI builds.
PRODUCT_COPY_FILES += \
    vendor/lieppos/etc/gps.conf:$(TARGET_COPY_OUT_SYSTEM)/etc/gps.conf

# Project Infinity X features, when their sources are in the tree
ifneq ($(wildcard packages/apps/InfinitySuite/res),)
$(call inherit-product, vendor/lieppos/config/infinity.mk)
endif

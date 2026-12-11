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
#
# There is no Google apps flavor: real GApps are not supported.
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

LIEPPOS_FLAVORS := personal semi vanilla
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
$(error WITH_GMS=true conflicts with LieppOS flavors; select LIEPPOS_FLAVOR instead)
endif

ifneq ($(filter personal semi,$(LIEPPOS_FLAVOR)),)
$(call inherit-product, vendor/lieppos/flavors/microg-common.mk)
endif

ifeq ($(LIEPPOS_FLAVOR),vanilla)
# No microG: restricted spoofing stays off even on userdebug builds.
PRODUCT_PRODUCT_PROPERTIES += \
    ro.lieppos.microg_restricted_spoofing=false
endif

# Vanilla and semi: TinyScreenService (apps/TinyScreenService) powers the rear
# sub-screen off at boot and disables its touch panel, which otherwise shows
# the stock logo permanently and sends its touches to the main display.
ifneq ($(filter semi vanilla,$(LIEPPOS_FLAVOR)),)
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

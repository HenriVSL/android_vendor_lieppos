# Test status of the LieppOS 24.0 platform patches

`patches/lineage-24/` is applied by `tools/lieppos-prepare.sh` to every LieppOS device build. The owner's rule: a fix is **potential** on a phone until it has been tested on that phone. Commits that add an untested fix say `[potential]` in the subject.

Status values:

- **verified**: the effect was checked on that phone.
- **in use**: part of the build running on that phone, with no problem seen, but not separately checked.
- **potential**: not yet run on that phone.

Most of these patches only do something when a device property turns them on. The device column notes where that property is set.

| Patch | Ulefone Armor 29 Pro | Oukitel WP60 |
|---|---|---|
| frameworks_base 0001 microG: gate restricted spoofing on the LieppOS flavor | in use (gapps flavor: inactive) | potential |
| frameworks_base 0002 SystemUI: bind up to 6 custom tile services | in use | potential |
| frameworks_base 0003 powerstats: driver energy counters as custom energy consumers | in use | potential |
| frameworks_base 0004 power stats: restart accumulated usage stats when custom consumers change | in use | potential |
| frameworks_base 0005 SystemUI: deliver custom tile clicks without waiting for a rebind | in use | potential |
| frameworks_base 0006 DisplayModeDirector: optional full refresh range in battery saver (`ro.lieppos.low_power_limits_refresh_rate`) | in use (property set) | potential (property not set: inactive) |
| frameworks_base 0007 usb: per-device permission allowlist for system apps (`ro.lieppos.usb_device_allowlist`) | in use (ThermoVue thermal camera) | potential (property not set: inactive) |
| frameworks_base 0008 fingerprint: don't redirect a declared `IFingerprint/virtual` HAL to the AOSP virtual HAL | verified (the stock power-key sensor enrolls and unlocks) | potential (only matters if its vendor declares `IFingerprint/virtual`) |
| frameworks_native 0001 SurfaceFlinger: keep the mode when only NoVote layers update (`ro.lieppos.sf.novote_keeps_mode`) | in use (property set) | potential (property not set: inactive) |
| packages_apps_Launcher3 0001 always-visible "Clear all" in the Recents actions row | in use | potential (visible on every device) |
| packages_apps_Settings 0001 mobile network: VoNR switch below VoLTE | in use | potential (visible where VoNR is offered) |

Moved here from the Armor device tree on 2026-12-25: 0008, frameworks_native 0001, Launcher3 0001 and Settings 0001. All of them also apply to plain LineageOS 24.0 (checked against lineage-24.0 on 2026-12-25) and to the Infinity X forks.

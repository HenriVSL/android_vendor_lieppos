#!/usr/bin/env python3
"""Verify a built LieppOS device flavor from its staging directories.

    vendor/lieppos/tools/check-flavor.py <flavor> [PRODUCT_OUT]

Run from the Android tree top. Checks, without touching a device:
  * ro.lieppos.flavor / ro.lieppos.microg_restricted_spoofing in product build.prop
  * expected and forbidden packages per flavor (microG, Aurora, Google apps, F-Droid,
    UnifiedNlp backends, DroidGuard Helper, FM apps)
  * no package name installed twice across system, system_ext, product and vendor
  * pinned prebuilts are byte-identical to prebuilts.lock (official signature kept)
    and signed by the pinned upstream certificate
  * every signature|privileged framework permission requested by a priv-app is
    covered by that partition's privapp-permissions allowlist
    (ro.control_privapp_permissions=enforce would otherwise stop boot)
  * microG ROM defaults keep registration, push, DroidGuard and online services off
Exit status 1 on any FAIL.
"""
import glob
import hashlib
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

FLAVORS = ("gapps", "personal", "semi", "vanilla")
MICROG = ("personal", "semi")
PARTITIONS = ("system", "system_ext", "product", "vendor")
MICROG_SIGNER = "9bd06727e62796c0130eb6dab39b73157451582cbd138e86c468acc395d14165"
AURORA_SIGNER = "4c626157ad02bda3401a7263555f68a79663fc3e13a4d4369a12570941aa280f"
NEVER = {
    "org.fdroid.fdroid": "F-Droid client",
    "org.fdroid.basic": "F-Droid Basic",
    "org.fdroid.fdroid.privileged": "F-Droid Privileged Extension",
    "org.microg.gms.droidguard": "standalone DroidGuard Helper",
    "org.fitchfamily.android.dejavu": "Deja Vu UnifiedNlp backend",
    "org.microg.nlp": "UnifiedNlp",
    "org.microg.nlp.backend.ichnaea": "UnifiedNlp Mozilla backend",
    "org.microg.nlp.backend.nominatim": "UnifiedNlp Nominatim backend",
    "de.sorunome.unifiednlp.trains": "UnifiedNlp trains backend",
}

fails, warns = [], []


def fail(msg):
    fails.append(msg)
    print("FAIL  " + msg)


def ok(msg):
    print("ok    " + msg)


def warn(msg):
    warns.append(msg)
    print("WARN  " + msg)


def tool(top, *candidates):
    for c in candidates:
        p = os.path.join(top, c)
        if os.path.exists(p):
            return p
    sys.exit("missing tool: " + candidates[0])


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def props(path):
    out = {}
    if os.path.exists(path):
        for line in open(path, errors="replace"):
            if "=" in line and not line.startswith("#"):
                k, v = line.rstrip("\n").split("=", 1)
                out[k] = v
    return out


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in FLAVORS:
        sys.exit(__doc__)
    flavor = sys.argv[1]
    top = os.getcwd()
    out = sys.argv[2] if len(sys.argv) > 2 else os.environ.get(
        "ANDROID_PRODUCT_OUT", os.path.join(top, "out/target/product/gq5012bf1"))
    aapt2 = tool(top, "out/host/linux-x86/bin/aapt2", "prebuilts/sdk/tools/linux/bin/aapt2")
    apksigner = tool(top, "prebuilts/sdk/tools/linux/lib/apksigner.jar")
    lock = os.path.join(top, "vendor/lieppos/prebuilt/prebuilts.lock")
    print("== LieppOS flavor check: %s (%s)" % (flavor, out))

    def aapt(*args):
        return subprocess.run([aapt2, "dump"] + list(args), capture_output=True,
                              text=True).stdout

    def signer(apk):
        r = subprocess.run(["java", "-jar", apksigner, "verify", "--print-certs", apk],
                           capture_output=True, text=True)
        m = re.search(r"Signer #1 certificate SHA-256 digest: (\w+)", r.stdout)
        return m.group(1) if m else None

    # -- properties -------------------------------------------------------------
    pp = props(os.path.join(out, "product/etc/build.prop"))
    if pp.get("ro.lieppos.flavor") == flavor:
        ok("ro.lieppos.flavor=" + flavor)
    else:
        fail("ro.lieppos.flavor=%r, expected %r" % (pp.get("ro.lieppos.flavor"), flavor))
    want = "true" if flavor in MICROG else "false"
    got = pp.get("ro.lieppos.microg_restricted_spoofing")
    (ok if got == want else fail)("ro.lieppos.microg_restricted_spoofing=%s (expected %s)" % (got, want))

    # -- package inventory ------------------------------------------------------
    pkgs = {}
    for part in PARTITIONS:
        for apk in glob.glob(os.path.join(out, part, "**", "*.apk"), recursive=True):
            name = aapt("packagename", apk).strip()
            if name:
                pkgs.setdefault(name, []).append(os.path.relpath(apk, out))
    print("      %d packages in %s" % (len(pkgs), "/".join(PARTITIONS)))
    dups = {k: v for k, v in pkgs.items() if len(v) > 1}
    if dups:
        for k, v in sorted(dups.items()):
            fail("package %s installed %d times: %s" % (k, len(v), ", ".join(v)))
    else:
        ok("no duplicate package names")

    for name, what in NEVER.items():
        if name in pkgs:
            fail("%s (%s) must not ship: %s" % (what, name, pkgs[name]))
    ok("no F-Droid, UnifiedNlp backends or DroidGuard Helper") if not any(
        n in pkgs for n in NEVER) else None

    def single(name):
        v = pkgs.get(name)
        return os.path.join(out, v[0]) if v else None

    # -- microG / Aurora / no Google apps ------------------------------------------------
    lock_rows = {}
    for line in open(lock):
        f = line.split()
        if len(f) == 5 and not f[0].startswith("#"):
            lock_rows[os.path.basename(f[1])] = (f[2], f[3])

    expect = {
        # Installed under the MicroG* module names (prebuilt/microg/Android.mk);
        # the second field is the pinned upstream file in prebuilts.lock.
        "com.google.android.gms": ("product/priv-app/MicroGGmsCore/MicroGGmsCore.apk", "GmsCore.apk"),
        "com.android.vending": ("product/priv-app/MicroGCompanion/MicroGCompanion.apk", "FakeStore.apk"),
        "com.google.android.gsf": ("product/app/MicroGGsfProxy/MicroGGsfProxy.apk", "GsfProxy.apk"),
        "com.aurora.store": ("product/app/AuroraStore/AuroraStore.apk", "AuroraStore.apk"),
    }
    if flavor in MICROG:
        for name, (rel, src) in expect.items():
            path = os.path.join(out, rel)
            if pkgs.get(name) != [rel]:
                fail("%s expected only at %s, found %s" % (name, rel, pkgs.get(name)))
                continue
            want_sha, want_signer = lock_rows[src]
            (ok if sha256(path) == want_sha else fail)(
                "%s byte-identical to pinned upstream release" % rel)
            (ok if signer(path) == want_signer else fail)(
                "%s signed by pinned upstream key" % rel)
        settings = os.path.join(out, "product/etc/com.google.android.gms/settings.xml")
        if not os.path.exists(settings):
            fail("microG ROM defaults missing: " + settings)
        else:
            vals = {e.get("name"): (e.get("value") if e.tag == "boolean" else e.text)
                    for e in ET.parse(settings).getroot()}
            off = ["checkin_enable_service", "gcm_enable_mcs_service", "safetynet_enabled",
                   "droidguard_enabled", "location_wifi_mls", "location_cell_mls",
                   "location_ichnaea_contribute", "location_geocoder_nominatim",
                   "vending_licensing", "vending_billing", "vending_apps_install"]
            bad = [k for k in off if vals.get(k) != "false"]
            (fail if bad else ok)("microG defaults keep opt-in services off%s" % (
                ": " + ", ".join(bad) if bad else ""))
            (ok if vals.get("location_online_source") == "beacondb" else fail)(
                "microG online location source preselected: %s" % vals.get("location_online_source"))
        # Google's own apps must never ship next to microG.
        google = sorted(n for n, v in pkgs.items() if n.startswith("com.google.android.")
                        and n not in ("com.google.android.gms", "com.google.android.gsf")
                        and any("/priv-app/" in x or "/app/" in x for x in v)
                        and n in ("com.google.android.gsf.login", "com.google.android.syncadapters.contacts",
                                  "com.google.android.syncadapters.calendar", "com.google.android.setupwizard",
                                  "com.google.android.apps.restore", "com.google.android.partnersetup"))
        (fail if google else ok)("no Google apps next to microG%s" % (": " + ", ".join(google) if google else ""))
    else:
        for name in ("com.aurora.store",):
            if name in pkgs:
                fail("%s must not ship in %s: %s" % (name, flavor, pkgs[name]))
        for name in ("com.google.android.gms", "com.android.vending", "com.google.android.gsf"):
            p = single(name)
            if p and signer(p) == MICROG_SIGNER:
                fail("microG package %s ships in %s" % (name, flavor))
        if flavor == "gapps":
            # MindTheGapps: Play Store and Google Services Framework as APKs
            # (Play services itself ships in the com.google.android.gmssystem APEX).
            for name in ("com.android.vending", "com.google.android.gsf"):
                (ok if name in pkgs else fail)("%s present: %s" % (name, pkgs.get(name)))
            lfs = [p for v in pkgs.values() for p in v if os.path.getsize(os.path.join(out, p)) < 1024]
            (fail if lfs else ok)("no tiny APKs (unfetched Git LFS pointers)%s" % (
                ": " + ", ".join(lfs) if lfs else ""))
        if flavor == "vanilla":
            present = [n for n in ("com.google.android.gms", "com.android.vending",
                                   "com.google.android.gsf") if n in pkgs]
            (fail if present else ok)("no Google/microG services%s" % (
                ": " + ", ".join(present) if present else ""))
        ok("no microG / Aurora Store in %s" % flavor) if not [
            f for f in fails if "must not ship" in f or "microG package" in f] else None

    # -- FM radio -----------------------------------------------------------------
    fm = pkgs.get("com.android.fmradio", [])
    want_fm = "system_ext/priv-app/RevampedFMRadio/RevampedFMRadio.apk"
    (ok if fm == [want_fm] else fail)("com.android.fmradio = RevampedFMRadio only (%s)" % fm)
    lib = glob.glob(os.path.join(out, "system_ext/**/libmtkfmjni.so"), recursive=True)
    (ok if lib else fail)("libmtkfmjni.so installed (%s)" % [os.path.relpath(x, out) for x in lib])
    sp = props(os.path.join(out, "system_ext/etc/build.prop"))
    (ok if sp.get("ro.fm.chip") == "0x6635" else fail)("ro.fm.chip=%s" % sp.get("ro.fm.chip"))
    if fm:
        x = aapt("xmltree", "--file", "AndroidManifest.xml", os.path.join(out, fm[0]))
        (fail if "sharedUserId" in x else ok)("RevampedFMRadio runs without the system UID")
        (fail if "android.permission.INTERNET" in x else ok)("RevampedFMRadio has no INTERNET permission")

    # -- privileged permission allowlists ---------------------------------------------
    fw = open(os.path.join(top, "frameworks/base/core/res/AndroidManifest.xml")).read()
    privileged = set()
    for m in re.finditer(r"<permission\s([^>]*?)/?>", fw, re.S):
        n = re.search(r'android:name="([^"]+)"', m.group(1))
        p = re.search(r'android:protectionLevel="([^"]+)"', m.group(1))
        if n and p and "privileged" in p.group(1):
            privileged.add(n.group(1))
    ours = {"com.google.android.gms", "com.android.vending", "com.android.fmradio"}
    # With enforce, system_server aborts at boot on any missing entry.
    enforce = any(props(os.path.join(out, f)).get("ro.control_privapp_permissions") == "enforce"
                  for f in ("system/build.prop", "system_ext/etc/build.prop",
                            "product/etc/build.prop", "vendor/build.prop"))
    for part in ("system", "system_ext", "product"):
        allow, deny = {}, {}
        for x in glob.glob(os.path.join(out, part, "etc/permissions/*.xml")):
            try:
                root = ET.parse(x).getroot()
            except ET.ParseError:
                continue
            for pp_ in root.iter("privapp-permissions"):
                pk = pp_.get("package")
                for e in pp_:
                    (allow if e.tag == "permission" else deny).setdefault(pk, set()).add(e.get("name"))
        for apk in glob.glob(os.path.join(out, part, "priv-app/*/*.apk")):
            name = aapt("packagename", apk).strip()
            req = set(re.findall(r"uses-permission: name='([^']+)'", aapt("permissions", apk)))
            missing = sorted((req & privileged) - allow.get(name, set()) - deny.get(name, set()))
            rel = os.path.relpath(apk, out)
            if missing:
                (fail if enforce or name in ours else warn)("%s (%s) privileged permissions not allowlisted: %s"
                                                 % (rel, name, ", ".join(missing)))
            elif name in ours:
                ok("%s privapp allowlist complete" % rel)

    print("== %s: %d FAIL, %d WARN" % (flavor, len(fails), len(warns)))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())

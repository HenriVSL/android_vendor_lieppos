#!/usr/bin/env bash
#
# Prepare a LineageOS 24 tree for a LieppOS device build of one flavor.
# Run from the top of the Android tree (vendor/lieppos must be present there).
#
#   vendor/lieppos/tools/lieppos-prepare.sh <gapps|personal|semi|vanilla>
#
# 1. Applies vendor/lieppos/patches/lineage-24/<project>/*.patch idempotently:
#    already applied -> skipped, applies cleanly -> applied, otherwise -> error.
#    If LIEPPOS_PATCH_OVERRIDES is set and holds lineage-24/<project>/<same name>,
#    that file is used instead (for trees whose sources differ, e.g. the
#    Infinity X variant in HenriVSL/lieppos-infx).
# 2. Fetches and verifies the flavor's pinned prebuilts (tools/fetch-prebuilts.sh),
#    or for gapps checks that MindTheGapps is synced with its LFS objects.
#
set -euo pipefail

FLAVOR=${1:-}
case "$FLAVOR" in gapps|personal|semi|vanilla) ;; *)
    echo "usage: $0 <gapps|personal|semi|vanilla>" >&2; exit 2 ;;
esac

TOP=$(pwd)
VL="$TOP/vendor/lieppos"
[ -f "$VL/config/common_full_phone.mk" ] || { echo "run from the Android tree top (vendor/lieppos missing)" >&2; exit 1; }
export APKSIGNER_JAR="${APKSIGNER_JAR:-$TOP/prebuilts/sdk/tools/linux/lib/apksigner.jar}"

git_() { git -c safe.directory='*' "$@"; }

# --- 1. platform patches ------------------------------------------------------
patch_root="$VL/patches/lineage-24"
for dir in "$patch_root"/*/; do
    [ -d "$dir" ] || continue
    name=$(basename "$dir")
    project=$(sed -e 's/^platform_//' -e 's;_;/;g' <<<"$name")
    [ -d "$TOP/$project" ] || { echo "patch target $project missing" >&2; exit 1; }
    for p in "$dir"*.patch; do
        [ -f "$p" ] || continue
        ov="${LIEPPOS_PATCH_OVERRIDES:-}/lineage-24/$name/$(basename "$p")"
        if [ -n "${LIEPPOS_PATCH_OVERRIDES:-}" ] && [ -f "$ov" ]; then
            echo "patch    override $project: $(basename "$p")"
            p=$ov
        fi
        if git_ -C "$TOP/$project" apply --check -R "$p" 2>/dev/null; then
            echo "patch    applied  $project: $(basename "$p")"
        elif git_ -C "$TOP/$project" apply --check "$p" 2>/dev/null; then
            git_ -C "$TOP/$project" apply "$p"
            echo "patch    APPLIED  $project: $(basename "$p")"
        else
            echo "patch    CONFLICT $project: $(basename "$p")" >&2
            exit 1
        fi
    done
done

# --- 2. prebuilts -------------------------------------------------------------
case "$FLAVOR" in
    personal|semi) "$VL/tools/fetch-prebuilts.sh" microg aurora ;;
    gapps)
        G="$TOP/vendor/gapps"
        [ -f "$G/arm64/arm64-vendor.mk" ] || {
            echo "vendor/gapps missing: copy gapps.xml from the LieppOS manifest repo to" >&2
            echo ".repo/local_manifests/ and run: repo sync vendor/gapps" >&2; exit 1; }
        # Git LFS pointer files are small text files starting with "version https://git-lfs".
        if git_ -C "$G" lfs ls-files -n 2>/dev/null | while read -r f; do
               head -c 40 "$G/$f" | grep -q '^version https://git-lfs' && echo "$f"; done | grep -q .; then
            echo "vendor/gapps has unfetched Git LFS objects: run git -C vendor/gapps lfs pull" >&2; exit 1
        fi
        echo "gapps    ok       vendor/gapps $(git_ -C "$G" log -1 --format='%h %cs')" ;;
esac

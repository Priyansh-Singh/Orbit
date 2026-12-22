#!/usr/bin/env python3
"""
Cross-builds an unsigned Orbit.ipa on Linux (no Xcode needed).

Needs:
  --swiftc   a Swift 6.x `swiftc` (e.g. the swiftlang package from Ubuntu 25.10, or swift.org Linux toolchain)
  --sdk      an iPhoneOS SDK folder (iPhoneOS16.5.sdk or newer)
  --ld       ld64.lld (from LLVM's lld package)

Example:
  python3 tools/build_ipa.py --swiftc /opt/swift/usr/bin/swiftc --sdk ~/sdks/iPhoneOS16.5.sdk --ld /usr/bin/ld64.lld
"""
import argparse
import glob
import os
import plistlib
import shutil
import subprocess
import sys
import zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APP_NAME = "Orbit"
BUNDLE_ID = "com.orbitplanner.app"
DEPLOY = "16.4"


def run(cmd):
    print("+", " ".join(cmd[:12]) + (" …" if len(cmd) > 12 else ""), flush=True)
    subprocess.run(cmd, check=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--swiftc", required=True)
    ap.add_argument("--sdk", required=True)
    ap.add_argument("--ld", required=True)
    ap.add_argument("--sdk-version", default="16.5")
    ap.add_argument("--out", default=os.path.join(ROOT, "build"))
    ap.add_argument("--bundle-id", default=BUNDLE_ID)
    args = ap.parse_args()

    out = os.path.abspath(args.out)
    shutil.rmtree(out, ignore_errors=True)
    obj_dir = os.path.join(out, "obj")
    app = os.path.join(out, "Payload", APP_NAME + ".app")
    os.makedirs(obj_dir)
    os.makedirs(app)

    sources = sorted(f for folder in ("Orbit", "Shared") for f in glob.glob(os.path.join(ROOT, folder, "**", "*.swift"), recursive=True))
    obj = os.path.join(obj_dir, APP_NAME + ".o")
    target = f"arm64-apple-ios{DEPLOY}"

    # 1. Compile the whole module to one object file.
    run([args.swiftc,
         "-target", target,
         "-sdk", args.sdk,
         "-module-name", APP_NAME,
         "-parse-as-library",
         "-swift-version", "5",
         "-O", "-wmo",
         "-runtime-compatibility-version", "none",
         "-Xfrontend", "-disable-autolinking-runtime-compatibility",
         "-Xfrontend", "-disable-autolinking-runtime-compatibility-concurrency",
         "-Xfrontend", "-disable-autolinking-runtime-compatibility-dynamic-replacements",
         "-module-cache-path", os.path.join(out, "module-cache"),
         "-emit-object", "-o", obj] + sources)

    # 2. Link against the SDK's text stubs (.tbd). Swift's autolink entries pull in the frameworks.
    exe = os.path.join(app, APP_NAME)
    run([args.ld,
         "-arch", "arm64",
         "-platform_version", "ios", DEPLOY, args.sdk_version,
         "-syslibroot", args.sdk,
         "-L", os.path.join(args.sdk, "usr/lib/swift"),
         "-L", os.path.join(args.sdk, "usr/lib"),
         "-F", os.path.join(args.sdk, "System/Library/Frameworks"),
         "-rpath", "/usr/lib/swift",
         "-rpath", "@executable_path/Frameworks",
         "-dead_strip",
         "-adhoc_codesign",
         "-lSystem", "-lobjc",
         obj, "-o", exe])

    # 3. Resources: fonts and loose icon PNGs (no asset catalog compiler on Linux).
    for f in glob.glob(os.path.join(ROOT, "Orbit/Resources/Fonts/*.[to]tf")):
        shutil.copy(f, app)
    for f in glob.glob(os.path.join(ROOT, "Orbit/Resources/Icons/*.png")):
        shutil.copy(f, app)

    # 4. Info.plist with concrete values.
    with open(os.path.join(ROOT, "Orbit/Info.plist"), "rb") as f:
        info = plistlib.load(f)
    subs = {
        "$(EXECUTABLE_NAME)": APP_NAME,
        "$(PRODUCT_BUNDLE_IDENTIFIER)": args.bundle_id,
        "$(PRODUCT_NAME)": APP_NAME,
        "$(MARKETING_VERSION)": "1.0",
        "$(CURRENT_PROJECT_VERSION)": "1",
    }
    for k, v in list(info.items()):
        if isinstance(v, str) and v in subs:
            info[k] = subs[v]
    info.update({
        "CFBundleSupportedPlatforms": ["iPhoneOS"],
        "MinimumOSVersion": DEPLOY,
        "UIDeviceFamily": [1, 2],
        "UIRequiredDeviceCapabilities": ["arm64"],
        "DTPlatformName": "iphoneos",
        "DTPlatformVersion": args.sdk_version,
        "DTSDKName": "iphoneos" + args.sdk_version,
        "CFBundleIcons": {"CFBundlePrimaryIcon": {"CFBundleIconFiles": ["AppIcon60x60", "AppIcon40x40", "AppIcon29x29"]}},
        "CFBundleIcons~ipad": {"CFBundlePrimaryIcon": {"CFBundleIconFiles": ["AppIcon60x60", "AppIcon76x76", "AppIcon83.5x83.5", "AppIcon40x40", "AppIcon29x29"]}},
    })
    with open(os.path.join(app, "Info.plist"), "wb") as f:
        plistlib.dump(info, f, fmt=plistlib.FMT_BINARY)
    with open(os.path.join(app, "PkgInfo"), "w") as f:
        f.write("APPL????")

    # 5. Zip as an unsigned IPA (Payload/Orbit.app). Re-sign with your own certificate before installing.
    ipa = os.path.join(out, APP_NAME + "-unsigned.ipa")
    with zipfile.ZipFile(ipa, "w", zipfile.ZIP_DEFLATED) as z:
        for dirpath, _, files in os.walk(os.path.join(out, "Payload")):
            for name in files:
                full = os.path.join(dirpath, name)
                arc = os.path.relpath(full, out)
                zi = zipfile.ZipInfo.from_file(full, arc)
                if name == APP_NAME and os.path.dirname(full) == app:
                    zi.external_attr = (0o100755 << 16)
                with open(full, "rb") as src:
                    z.writestr(zi, src.read(), zipfile.ZIP_DEFLATED)
    print("built", ipa)


if __name__ == "__main__":
    sys.exit(main())

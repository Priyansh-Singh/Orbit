#!/usr/bin/env python3
"""Generates Orbit.xcodeproj from the files under Orbit/. Run from the repo root: python3 tools/gen_xcodeproj.py"""
import hashlib
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "Orbit")
BUNDLE_ID = "com.orbitplanner.app"
DEPLOY = "16.4"


def uid(name):
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()


def q(s):
    return '"' + s.replace('"', '\\"') + '"'


file_refs = {}   # relpath -> (id, filetype)
build_files = {}  # relpath -> id
groups = {}      # relpath(dir) -> (id, [child ids])

SKIP_DIRS = {"Icons"}


def file_type(name):
    if name.endswith(".swift"):
        return "sourcecode.swift"
    if name.endswith(".xcassets"):
        return "folder.assetcatalog"
    if name.endswith(".plist"):
        return "text.plist.xml"
    if name.endswith((".ttf", ".otf")):
        return "file"
    if name.endswith(".txt"):
        return "text"
    return "file"


def walk(rel):
    gid = uid("group:" + rel)
    children = []
    full = os.path.join(SRC, rel) if rel else SRC
    for name in sorted(os.listdir(full), key=lambda n: (not os.path.isdir(os.path.join(full, n)) or n.endswith(".xcassets"), n.lower())):
        path = os.path.join(full, name)
        child_rel = os.path.join(rel, name) if rel else name
        if name.startswith("."):
            continue
        if os.path.isdir(path) and not name.endswith(".xcassets"):
            if name in SKIP_DIRS:
                continue
            children.append(walk(child_rel))
        else:
            fid = uid("file:" + child_rel)
            file_refs[child_rel] = (fid, file_type(name))
            children.append(fid)
            if name.endswith(".swift") or name.endswith((".xcassets", ".ttf", ".otf")):
                build_files[child_rel] = uid("build:" + child_rel)
    groups[rel] = (gid, children)
    return gid


walk("")

APP = uid("product:Orbit.app")
MAIN = uid("group:main")
PRODUCTS = uid("group:products")
TARGET = uid("target:Orbit")
PROJECT = uid("project")
SOURCES = uid("phase:sources")
FRAMEWORKS = uid("phase:frameworks")
RESOURCES = uid("phase:resources")
P_DEBUG, P_RELEASE = uid("cfg:proj:debug"), uid("cfg:proj:release")
T_DEBUG, T_RELEASE = uid("cfg:tgt:debug"), uid("cfg:tgt:release")
P_LIST, T_LIST = uid("cfglist:proj"), uid("cfglist:tgt")

out = []
w = out.append
w("// !$*UTF8*$!")
w("{")
w("\tarchiveVersion = 1;")
w("\tclasses = {\n\t};")
w("\tobjectVersion = 56;")
w("\tobjects = {")
w("")
w("/* Begin PBXBuildFile section */")
for rel, bid in sorted(build_files.items()):
    name = os.path.basename(rel)
    phase = "Sources" if name.endswith(".swift") else "Resources"
    w(f"\t\t{bid} /* {name} in {phase} */ = {{isa = PBXBuildFile; fileRef = {file_refs[rel][0]} /* {name} */; }};")
w("/* End PBXBuildFile section */")
w("")
w("/* Begin PBXFileReference section */")
w(f"\t\t{APP} /* Orbit.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Orbit.app; sourceTree = BUILT_PRODUCTS_DIR; }};")
for rel, (fid, ftype) in sorted(file_refs.items()):
    name = os.path.basename(rel)
    w(f"\t\t{fid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {ftype}; path = {q(name)}; sourceTree = \"<group>\"; }};")
w("/* End PBXFileReference section */")
w("")
w("/* Begin PBXFrameworksBuildPhase section */")
w(f"\t\t{FRAMEWORKS} /* Frameworks */ = {{\n\t\t\tisa = PBXFrameworksBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};")
w("/* End PBXFrameworksBuildPhase section */")
w("")
w("/* Begin PBXGroup section */")
w(f"\t\t{MAIN} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t\t{groups[''][0]} /* Orbit */,\n\t\t\t\t{PRODUCTS} /* Products */,\n\t\t\t);\n\t\t\tsourceTree = \"<group>\";\n\t\t}};")
w(f"\t\t{PRODUCTS} /* Products */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n\t\t\t\t{APP} /* Orbit.app */,\n\t\t\t);\n\t\t\tname = Products;\n\t\t\tsourceTree = \"<group>\";\n\t\t}};")
for rel, (gid, children) in sorted(groups.items()):
    name = os.path.basename(rel) if rel else "Orbit"
    path = name
    kids = "\n".join(f"\t\t\t\t{c}," for c in children)
    w(f"\t\t{gid} /* {name} */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n{kids}\n\t\t\t);\n\t\t\tpath = {q(path)};\n\t\t\tsourceTree = \"<group>\";\n\t\t}};")
w("/* End PBXGroup section */")
w("")
w("/* Begin PBXNativeTarget section */")
w(f"""\t\t{TARGET} /* Orbit */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {T_LIST} /* Build configuration list for PBXNativeTarget "Orbit" */;
\t\t\tbuildPhases = (
\t\t\t\t{SOURCES} /* Sources */,
\t\t\t\t{FRAMEWORKS} /* Frameworks */,
\t\t\t\t{RESOURCES} /* Resources */,
\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
\t\t\t);
\t\t\tname = Orbit;
\t\t\tproductName = Orbit;
\t\t\tproductReference = {APP} /* Orbit.app */;
\t\t\tproductType = "com.apple.product-type.application";
\t\t}};""")
w("/* End PBXNativeTarget section */")
w("")
w("/* Begin PBXProject section */")
w(f"""\t\t{PROJECT} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1500;
\t\t\t\tLastUpgradeCheck = 1500;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{TARGET} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {P_LIST} /* Build configuration list for PBXProject "Orbit" */;
\t\t\tcompatibilityVersion = "Xcode 14.0";
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {MAIN};
\t\t\tproductRefGroup = {PRODUCTS} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{TARGET} /* Orbit */,
\t\t\t);
\t\t}};""")
w("/* End PBXProject section */")
w("")


def phase(pid, isa, label, kinds):
    files = "\n".join(
        f"\t\t\t\t{bid} /* {os.path.basename(rel)} in {label} */,"
        for rel, bid in sorted(build_files.items())
        if any(rel.endswith(k) for k in kinds)
    )
    w(f"\t\t{pid} /* {label} */ = {{\n\t\t\tisa = {isa};\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n{files}\n\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};")


w("/* Begin PBXResourcesBuildPhase section */")
phase(RESOURCES, "PBXResourcesBuildPhase", "Resources", [".xcassets", ".ttf", ".otf"])
w("/* End PBXResourcesBuildPhase section */")
w("")
w("/* Begin PBXSourcesBuildPhase section */")
phase(SOURCES, "PBXSourcesBuildPhase", "Sources", [".swift"])
w("/* End PBXSourcesBuildPhase section */")
w("")

common_proj = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_CXX_LANGUAGE_STANDARD": q("gnu++20"),
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "COPY_PHASE_STRIP": "NO",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOY,
    "SDKROOT": "iphoneos",
}
proj_debug = dict(common_proj, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": '(\n\t\t\t\t\t"DEBUG=1",\n\t\t\t\t\t"$(inherited)",\n\t\t\t\t)',
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
    "SWIFT_OPTIMIZATION_LEVEL": q("-Onone"),
})
proj_release = dict(common_proj, **{
    "DEBUG_INFORMATION_FORMAT": q("dwarf-with-dsym"),
    "ENABLE_NS_ASSERTIONS": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "SWIFT_OPTIMIZATION_LEVEL": q("-O"),
    "VALIDATE_PRODUCT": "YES",
})
target_common = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES": q(" ".join(sorted(
        d[:-len(".appiconset")] for d in os.listdir(os.path.join(SRC, "Resources/Assets.xcassets")) if d.startswith("AppIcon-")))),
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": q(""),
    "ENABLE_PREVIEWS": "NO",
    "GENERATE_INFOPLIST_FILE": "NO",
    "INFOPLIST_FILE": "Orbit/Info.plist",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOY,
    "LD_RUNPATH_SEARCH_PATHS": '(\n\t\t\t\t\t"$(inherited)",\n\t\t\t\t\t"@executable_path/Frameworks",\n\t\t\t\t)',
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID,
    "PRODUCT_NAME": q("$(TARGET_NAME)"),
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "SWIFT_VERSION": "5.0",
    "TARGETED_DEVICE_FAMILY": q("1,2"),
}


def config(cid, name, settings, comment):
    body = "\n".join(f"\t\t\t\t{k} = {v};" for k, v in sorted(settings.items()))
    w(f"\t\t{cid} /* {name} */ = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n{body}\n\t\t\t}};\n\t\t\tname = {name};\n\t\t}};")


w("/* Begin XCBuildConfiguration section */")
config(P_DEBUG, "Debug", proj_debug, "")
config(P_RELEASE, "Release", proj_release, "")
config(T_DEBUG, "Debug", target_common, "")
config(T_RELEASE, "Release", target_common, "")
w("/* End XCBuildConfiguration section */")
w("")
w("/* Begin XCConfigurationList section */")
for lid, label, d, r in [(P_LIST, 'PBXProject "Orbit"', P_DEBUG, P_RELEASE), (T_LIST, 'PBXNativeTarget "Orbit"', T_DEBUG, T_RELEASE)]:
    w(f"\t\t{lid} /* Build configuration list for {label} */ = {{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n\t\t\t\t{d} /* Debug */,\n\t\t\t\t{r} /* Release */,\n\t\t\t);\n\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Release;\n\t\t}};")
w("/* End XCConfigurationList section */")
w("\t};")
w(f"\trootObject = {PROJECT} /* Project object */;")
w("}")

proj_dir = os.path.join(ROOT, "Orbit.xcodeproj")
os.makedirs(os.path.join(proj_dir, "xcshareddata", "xcschemes"), exist_ok=True)
with open(os.path.join(proj_dir, "project.pbxproj"), "w") as f:
    f.write("\n".join(out) + "\n")

scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1500" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{TARGET}" BuildableName = "Orbit.app" BlueprintName = "Orbit" ReferencedContainer = "container:Orbit.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{TARGET}" BuildableName = "Orbit.app" BlueprintName = "Orbit" ReferencedContainer = "container:Orbit.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
   </ProfileAction>
   <AnalyzeAction buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""
with open(os.path.join(proj_dir, "xcshareddata", "xcschemes", "Orbit.xcscheme"), "w") as f:
    f.write(scheme)

print(f"wrote {proj_dir}: {sum(1 for r in build_files if r.endswith('.swift'))} swift files, {len(build_files)} build files")

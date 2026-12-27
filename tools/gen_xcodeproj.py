#!/usr/bin/env python3
"""Generates Orbit.xcodeproj from the files on disk. Run from the repo root: python3 tools/gen_xcodeproj.py

Two targets: the app (Orbit/ and Shared/) and its widgets (OrbitWidgets/ and Shared/).
With --touch-tests there's a third, Tests/TouchTests/, which touches the app in a simulator. That project isn't committed.
"""
import hashlib
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BUNDLE_ID = "com.orbitplanner.app"
DEPLOY = "16.4"
TOUCH = "--touch-tests" in sys.argv
TESTS = "Tests/TouchTests"
FOLDERS = ["Orbit", "OrbitWidgets", "Shared"] + ([TESTS] if TOUCH else [])
SKIP_DIRS = {"Icons"}
RESOURCES = (".xcassets", ".ttf", ".otf", ".html", ".js")
# Files of the app that the widgets carry a copy of.
WIDGET_EXTRAS = ["Orbit/Resources/Fonts/OrbitSerifDisplay-Regular.ttf"]


def uid(name):
    return hashlib.md5(name.encode()).hexdigest()[:24].upper()


def q(s):
    return '"' + s.replace('"', '\\"') + '"'


def file_type(name):
    for end, kind in [(".swift", "sourcecode.swift"), (".xcassets", "folder.assetcatalog"), (".plist", "text.plist.xml"), (".txt", "text"), (".html", "text.html"), (".js", "sourcecode.javascript")]:
        if name.endswith(end):
            return kind
    return "file"


file_refs = {}  # path from the root -> id
groups = {}     # folder from the root -> (id, [child ids])


def walk(rel):
    children = []
    full = os.path.join(ROOT, rel)

    def order(name):
        return (not os.path.isdir(os.path.join(full, name)) or name.endswith(".xcassets"), name.lower())

    for name in sorted(os.listdir(full), key=order):
        path = os.path.join(rel, name)
        if name.startswith("."):
            continue
        if os.path.isdir(os.path.join(ROOT, path)) and not name.endswith(".xcassets"):
            if name not in SKIP_DIRS:
                children.append(walk(path))
        else:
            file_refs[path] = uid("file:" + path)
            children.append(file_refs[path])
    groups[rel] = (uid("group:" + rel), children)
    return groups[rel][0]


for folder in FOLDERS:
    walk(folder)


class Target:
    def __init__(self, name, product, kind, folders, settings, extras=()):
        self.name, self.product, self.kind, self.settings = name, product, kind, settings
        self.id, self.product_id = uid("target:" + name), uid("product:" + product)
        self.sources_id, self.frameworks_id, self.resources_id = (uid(f"phase:{name}:{p}") for p in ("sources", "frameworks", "resources"))
        self.debug_id, self.release_id, self.list_id = (uid(f"cfg:{name}:{c}") for c in ("debug", "release", "list"))
        mine = [p for p in sorted(file_refs) if any(p.startswith(f + "/") for f in folders)] + list(extras)
        self.sources = [p for p in mine if p.endswith(".swift")]
        self.resources = [p for p in mine if p.endswith(RESOURCES)]

    def build_id(self, path):
        return uid(f"build:{self.name}:{path}")


def alternates():
    catalog = os.path.join(ROOT, "Orbit/Resources/Assets.xcassets")
    return " ".join(sorted(d[:-len(".appiconset")] for d in os.listdir(catalog) if d.startswith("AppIcon-")))


SHARED_SETTINGS = {
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": q(""),
    "ENABLE_PREVIEWS": "NO",
    "GENERATE_INFOPLIST_FILE": "NO",
    "IPHONEOS_DEPLOYMENT_TARGET": DEPLOY,
    "MARKETING_VERSION": "1.0",
    "PRODUCT_NAME": q("$(TARGET_NAME)"),
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "NO",
    "SWIFT_VERSION": "5.0",
    "TARGETED_DEVICE_FAMILY": q("1,2"),
}


def run_paths(*paths):
    return "(\n" + "".join(f"\t\t\t\t\t{q(p)},\n" for p in ("$(inherited)",) + paths) + "\t\t\t\t)"


app = Target("Orbit", "Orbit.app", "com.apple.product-type.application", ["Orbit", "Shared"], dict(SHARED_SETTINGS, **{
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES": q(alternates()),
    "INFOPLIST_FILE": "Orbit/Info.plist",
    "LD_RUNPATH_SEARCH_PATHS": run_paths("@executable_path/Frameworks"),
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID,
}))
widgets = Target("OrbitWidgets", "OrbitWidgets.appex", "com.apple.product-type.app-extension", ["OrbitWidgets", "Shared"], dict(SHARED_SETTINGS, **{
    "APPLICATION_EXTENSION_API_ONLY": "YES",
    "INFOPLIST_FILE": "OrbitWidgets/Info.plist",
    "LD_RUNPATH_SEARCH_PATHS": run_paths("@executable_path/Frameworks", "@executable_path/../../Frameworks"),
    "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID + ".widgets",
    "SKIP_INSTALL": "YES",
}), WIDGET_EXTRAS)
TARGETS = [app, widgets]
if TOUCH:
    tests = Target("OrbitTouchTests", "OrbitTouchTests.xctest", "com.apple.product-type.bundle.ui-testing", [TESTS], dict(SHARED_SETTINGS, **{
        "GENERATE_INFOPLIST_FILE": "YES",
        "IPHONEOS_DEPLOYMENT_TARGET": "18.0",
        "LD_RUNPATH_SEARCH_PATHS": run_paths("@executable_path/Frameworks", "@loader_path/Frameworks"),
        "PRODUCT_BUNDLE_IDENTIFIER": BUNDLE_ID + ".touchtests",
        "TEST_TARGET_NAME": "Orbit",
    }))
    TARGETS.append(tests)

MAIN, PRODUCTS, PROJECT = uid("group:main"), uid("group:products"), uid("project")
P_DEBUG, P_RELEASE, P_LIST = uid("cfg:proj:debug"), uid("cfg:proj:release"), uid("cfglist:proj")
EMBED, EMBED_FILE, DEPENDENCY, PROXY = uid("phase:embed"), uid("build:embed"), uid("dependency:widgets"), uid("proxy:widgets")
# What a target waits for: (target, dependency, proxy).
NEEDS = {app.name: [(widgets, DEPENDENCY, PROXY)]}
if TOUCH:
    NEEDS[tests.name] = [(app, uid("dependency:app"), uid("proxy:app"))]

out = []
w = out.append


def section(name, objects):
    w(f"/* Begin {name} section */")
    for o in objects:
        w("\t\t" + o)
    w(f"/* End {name} section */\n")


def listing(ids):
    return "".join(f"\t\t\t\t{i},\n" for i in ids)


def phase(pid, isa, label, target, paths):
    files = listing(f"{target.build_id(p)} /* {os.path.basename(p)} in {label} */" for p in paths)
    return f"{pid} /* {label} */ = {{\n\t\t\tisa = {isa};\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = (\n{files}\t\t\t);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"


def config(cid, name, settings):
    body = "".join(f"\t\t\t\t{k} = {v};\n" for k, v in sorted(settings.items()))
    return f"{cid} /* {name} */ = {{\n\t\t\tisa = XCBuildConfiguration;\n\t\t\tbuildSettings = {{\n{body}\t\t\t}};\n\t\t\tname = {name};\n\t\t}};"


def config_list(lid, label, debug, release):
    return (f"{lid} /* Build configuration list for {label} */ = {{\n\t\t\tisa = XCConfigurationList;\n\t\t\tbuildConfigurations = (\n"
            + listing([f"{debug} /* Debug */", f"{release} /* Release */"])
            + "\t\t\t);\n\t\t\tdefaultConfigurationIsVisible = 0;\n\t\t\tdefaultConfigurationName = Release;\n\t\t};")


w("// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n\tobjectVersion = 56;\n\tobjects = {\n")

build_files = [f"{t.build_id(p)} /* {os.path.basename(p)} in {label} */ = {{isa = PBXBuildFile; fileRef = {file_refs[p]} /* {os.path.basename(p)} */; }};"
               for t in TARGETS for label, paths in (("Sources", t.sources), ("Resources", t.resources)) for p in paths]
build_files.append(f"{EMBED_FILE} /* {widgets.product} in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {widgets.product_id} /* {widgets.product} */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};")
section("PBXBuildFile", build_files)

section("PBXContainerItemProxy", [f"{proxy} /* PBXContainerItemProxy */ = {{\n\t\t\tisa = PBXContainerItemProxy;\n\t\t\tcontainerPortal = {PROJECT} /* Project object */;\n\t\t\tproxyType = 1;\n\t\t\tremoteGlobalIDString = {t.id};\n\t\t\tremoteInfo = {t.name};\n\t\t}};" for wants in NEEDS.values() for t, _, proxy in wants])

section("PBXCopyFilesBuildPhase", [f"{EMBED} /* Embed Foundation Extensions */ = {{\n\t\t\tisa = PBXCopyFilesBuildPhase;\n\t\t\tbuildActionMask = 2147483647;\n\t\t\tdstPath = \"\";\n\t\t\tdstSubfolderSpec = 13;\n\t\t\tfiles = (\n\t\t\t\t{EMBED_FILE} /* {widgets.product} in Embed Foundation Extensions */,\n\t\t\t);\n\t\t\tname = \"Embed Foundation Extensions\";\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t}};"])

section("PBXFileReference", [
    f"{app.product_id} /* {app.product} */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = {app.product}; sourceTree = BUILT_PRODUCTS_DIR; }};",
    f"{widgets.product_id} /* {widgets.product} */ = {{isa = PBXFileReference; explicitFileType = \"wrapper.app-extension\"; includeInIndex = 0; path = {widgets.product}; sourceTree = BUILT_PRODUCTS_DIR; }};",
] + ([f"{tests.product_id} /* {tests.product} */ = {{isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0; path = {tests.product}; sourceTree = BUILT_PRODUCTS_DIR; }};"] if TOUCH else []) + [f"{fid} /* {os.path.basename(p)} */ = {{isa = PBXFileReference; lastKnownFileType = {file_type(p)}; path = {q(os.path.basename(p))}; sourceTree = \"<group>\"; }};" for p, fid in sorted(file_refs.items())])

section("PBXFrameworksBuildPhase", [phase(t.frameworks_id, "PBXFrameworksBuildPhase", "Frameworks", t, []) for t in TARGETS])

section("PBXGroup", [
    f"{MAIN} = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n{listing([f'{groups[f][0]} /* {f} */' for f in FOLDERS] + [f'{PRODUCTS} /* Products */'])}\t\t\t);\n\t\t\tsourceTree = \"<group>\";\n\t\t}};",
    f"{PRODUCTS} /* Products */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n{listing(f'{t.product_id} /* {t.product} */' for t in TARGETS)}\t\t\t);\n\t\t\tname = Products;\n\t\t\tsourceTree = \"<group>\";\n\t\t}};",
] + [f"{gid} /* {os.path.basename(rel)} */ = {{\n\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n{listing(children)}\t\t\t);\n\t\t\tpath = {q(rel if rel in FOLDERS else os.path.basename(rel))};\n\t\t\tsourceTree = \"<group>\";\n\t\t}};" for rel, (gid, children) in sorted(groups.items())])

natives = []
for t in TARGETS:
    phases = [f"{t.sources_id} /* Sources */", f"{t.frameworks_id} /* Frameworks */", f"{t.resources_id} /* Resources */"]
    needs = [f"{dependency} /* PBXTargetDependency */" for _, dependency, _ in NEEDS.get(t.name, [])]
    if t is app:
        phases.append(f"{EMBED} /* Embed Foundation Extensions */")
    natives.append(f"{t.id} /* {t.name} */ = {{\n\t\t\tisa = PBXNativeTarget;\n\t\t\tbuildConfigurationList = {t.list_id} /* Build configuration list for PBXNativeTarget \"{t.name}\" */;\n\t\t\tbuildPhases = (\n{listing(phases)}\t\t\t);\n\t\t\tbuildRules = (\n\t\t\t);\n\t\t\tdependencies = (\n{listing(needs)}\t\t\t);\n\t\t\tname = {t.name};\n\t\t\tproductName = {t.name};\n\t\t\tproductReference = {t.product_id} /* {t.product} */;\n\t\t\tproductType = \"{t.kind}\";\n\t\t}};")
section("PBXNativeTarget", natives)

made_with = "".join(f"\t\t\t\t\t{t.id} = {{\n\t\t\t\t\t\tCreatedOnToolsVersion = 15.0;\n" + (f"\t\t\t\t\t\tTestTargetID = {app.id};\n" if t.kind.endswith("ui-testing") else "") + "\t\t\t\t\t};\n" for t in TARGETS)
section("PBXProject", [f"{PROJECT} /* Project object */ = {{\n\t\t\tisa = PBXProject;\n\t\t\tattributes = {{\n\t\t\t\tBuildIndependentTargetsInParallel = 1;\n\t\t\t\tLastSwiftUpdateCheck = 1500;\n\t\t\t\tLastUpgradeCheck = 1500;\n\t\t\t\tTargetAttributes = {{\n{made_with}\t\t\t\t}};\n\t\t\t}};\n\t\t\tbuildConfigurationList = {P_LIST} /* Build configuration list for PBXProject \"Orbit\" */;\n\t\t\tcompatibilityVersion = \"Xcode 14.0\";\n\t\t\tdevelopmentRegion = en;\n\t\t\thasScannedForEncodings = 0;\n\t\t\tknownRegions = (\n\t\t\t\ten,\n\t\t\t\tBase,\n\t\t\t);\n\t\t\tmainGroup = {MAIN};\n\t\t\tproductRefGroup = {PRODUCTS} /* Products */;\n\t\t\tprojectDirPath = \"\";\n\t\t\tprojectRoot = \"\";\n\t\t\ttargets = (\n{listing(f'{t.id} /* {t.name} */' for t in TARGETS)}\t\t\t);\n\t\t}};"])

section("PBXResourcesBuildPhase", [phase(t.resources_id, "PBXResourcesBuildPhase", "Resources", t, t.resources) for t in TARGETS])
section("PBXSourcesBuildPhase", [phase(t.sources_id, "PBXSourcesBuildPhase", "Sources", t, t.sources) for t in TARGETS])
section("PBXTargetDependency", [f"{dependency} /* PBXTargetDependency */ = {{\n\t\t\tisa = PBXTargetDependency;\n\t\t\ttarget = {t.id} /* {t.name} */;\n\t\t\ttargetProxy = {proxy} /* PBXContainerItemProxy */;\n\t\t}};" for wants in NEEDS.values() for t, dependency, proxy in wants])

common = {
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
debug = dict(common, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": '(\n\t\t\t\t\t"DEBUG=1",\n\t\t\t\t\t"$(inherited)",\n\t\t\t\t)',
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG",
    "SWIFT_OPTIMIZATION_LEVEL": q("-Onone"),
})
release = dict(common, **{
    "DEBUG_INFORMATION_FORMAT": q("dwarf-with-dsym"),
    "ENABLE_NS_ASSERTIONS": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
    "SWIFT_OPTIMIZATION_LEVEL": q("-O"),
    "VALIDATE_PRODUCT": "YES",
})
configs = [config(P_DEBUG, "Debug", debug), config(P_RELEASE, "Release", release)]
lists = [config_list(P_LIST, 'PBXProject "Orbit"', P_DEBUG, P_RELEASE)]
for t in TARGETS:
    configs += [config(t.debug_id, "Debug", t.settings), config(t.release_id, "Release", t.settings)]
    lists.append(config_list(t.list_id, f'PBXNativeTarget "{t.name}"', t.debug_id, t.release_id))
section("XCBuildConfiguration", configs)
section("XCConfigurationList", lists)
w("\t};")
w(f"\trootObject = {PROJECT} /* Project object */;")
w("}")

proj_dir = os.path.join(ROOT, "Orbit.xcodeproj")
os.makedirs(os.path.join(proj_dir, "xcshareddata", "xcschemes"), exist_ok=True)
with open(os.path.join(proj_dir, "project.pbxproj"), "w") as f:
    f.write("\n".join(out) + "\n")

# Building the app builds the widgets along with it.
reference = f'<BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{app.id}" BuildableName = "Orbit.app" BlueprintName = "Orbit" ReferencedContainer = "container:Orbit.xcodeproj">\n            </BuildableReference>'
testable = f"""
      <Testables>
         <TestableReference skipped = "NO">
            <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "{tests.id}" BuildableName = "{tests.product}" BlueprintName = "{tests.name}" ReferencedContainer = "container:Orbit.xcodeproj">
            </BuildableReference>
         </TestableReference>
      </Testables>""" if TOUCH else ""
scheme = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme LastUpgradeVersion = "1500" version = "1.7">
   <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
            {reference}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "YES">{testable}
   </TestAction>
   <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
      <BuildableProductRunnable runnableDebuggingMode = "0">
         {reference}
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

print(f"wrote {proj_dir}: " + ", ".join(f"{t.name} with {len(t.sources)} swift files and {len(t.resources)} resources" for t in TARGETS))

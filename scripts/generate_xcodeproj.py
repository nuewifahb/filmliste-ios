#!/usr/bin/env python3
"""
Deterministic Xcode project.pbxproj & Filmliste.xcscheme generator for Filmliste (iOS 17+, Swift 5.0).
Scans Filmliste/ for all .swift files, Info.plist, and Resources/Assets.xcassets,
and emits Filmliste.xcodeproj/project.pbxproj with collision-free 24-hex-character UUIDs.
"""

from __future__ import annotations

import hashlib
import os
import sys
from pathlib import Path
from typing import Dict, List, Tuple


# Fixed UUIDs matching Filmliste.xcscheme BlueprintIdentifier & existing project structure
TARGET_UUID = "64752B5A283CB403A76EA575"
PROJECT_UUID = "4F29B48B8CB7B1991C6BCE1C"
MAIN_GROUP_UUID = "171D6C198AE40ED4A040BB61"
PRODUCTS_GROUP_UUID = "27376E0C7D98A85EF39644D5"
FILMLISTE_ROOT_GROUP_UUID = "C04773B71E46B5CE75774BE4"
APP_PRODUCT_REF_UUID = "4C456C98C1D8D2471FB3E7CC"
SOURCES_PHASE_UUID = "D3D4C1C582710A82D6D5CD53"
FRAMEWORKS_PHASE_UUID = "C3083349B4A3E8C34BC629F5"
RESOURCES_PHASE_UUID = "85ED75F9767CD9F6ED7EB945"
PROJECT_CONFIG_LIST_UUID = "1B9DAA1375A387B9D21031EF"
TARGET_CONFIG_LIST_UUID = "2B29651C5D60CB44D2936B9D"
PROJECT_DEBUG_CONFIG_UUID = "ADBF2A7E925260D30804AD46"
PROJECT_RELEASE_CONFIG_UUID = "97EA59459CE2CD2C081B49D2"
TARGET_DEBUG_CONFIG_UUID = "C30EBC9344CFB7A1C3F1AB0A"
TARGET_RELEASE_CONFIG_UUID = "7320F091D944CBFEF9A70ACE"
INFO_PLIST_REF_UUID = "2EE0D0A9B97E955EFDF7CE35"
ASSETS_REF_UUID = "B6D8B9AABCF1A050417C423E"
ASSETS_BUILD_UUID = "4C3BEA6150EAE672F33B40D3"


def make_uuid(namespace: str, used: set[str]) -> str:
    salt = 0
    while True:
        key = f"filmliste-pbx:{namespace}:{salt}".encode("utf-8")
        candidate = hashlib.sha256(key).hexdigest()[:24].upper()
        if candidate not in used:
            used.add(candidate)
            return candidate
        salt += 1


def generate_xcodeproj(repo_root: Path) -> Tuple[int, List[str]]:
    src_root = repo_root / "Filmliste"
    if not src_root.is_dir():
        raise FileNotFoundError(f"Missing source directory: {src_root}")

    info_plist = src_root / "Info.plist"
    assets_catalog = src_root / "Resources" / "Assets.xcassets"
    if not info_plist.is_file():
        raise FileNotFoundError(f"Missing Info.plist: {info_plist}")
    if not assets_catalog.is_dir():
        raise FileNotFoundError(f"Missing Assets.xcassets: {assets_catalog}")

    used_uuids: set[str] = {
        TARGET_UUID,
        PROJECT_UUID,
        MAIN_GROUP_UUID,
        PRODUCTS_GROUP_UUID,
        FILMLISTE_ROOT_GROUP_UUID,
        APP_PRODUCT_REF_UUID,
        SOURCES_PHASE_UUID,
        FRAMEWORKS_PHASE_UUID,
        RESOURCES_PHASE_UUID,
        PROJECT_CONFIG_LIST_UUID,
        TARGET_CONFIG_LIST_UUID,
        PROJECT_DEBUG_CONFIG_UUID,
        PROJECT_RELEASE_CONFIG_UUID,
        TARGET_DEBUG_CONFIG_UUID,
        TARGET_RELEASE_CONFIG_UUID,
        INFO_PLIST_REF_UUID,
        ASSETS_REF_UUID,
        ASSETS_BUILD_UUID,
    }

    # Discover all .swift files relative to Filmliste/
    swift_rel_paths: List[Path] = sorted(
        p.relative_to(src_root)
        for p in src_root.rglob("*.swift")
        if p.is_file() and not p.name.startswith(".")
    )

    # Check for duplicate filenames across directories (Swift module basename collision check)
    basenames: Dict[str, Path] = {}
    for rel in swift_rel_paths:
        if rel.name in basenames:
            raise ValueError(
                f"Duplicate Swift filename '{rel.name}' in '{basenames[rel.name]}' and '{rel}'"
            )
        basenames[rel.name] = rel

    # Map file references and build files
    file_ref_uuids: Dict[Path, str] = {}
    build_file_uuids: Dict[Path, str] = {}
    for rel in swift_rel_paths:
        rel_key = rel.as_posix()
        file_ref_uuids[rel] = make_uuid(f"fileref:{rel_key}", used_uuids)
        build_file_uuids[rel] = make_uuid(f"buildfile:{rel_key}", used_uuids)

    # Build directory tree under Filmliste/
    # Directories to include: all parent dirs of swift files + Resources
    all_dirs: set[Path] = {Path("Resources")}
    for rel in swift_rel_paths:
        parent = rel.parent
        while parent != Path("."):
            all_dirs.add(parent)
            parent = parent.parent

    group_uuids: Dict[Path, str] = {Path("."): FILMLISTE_ROOT_GROUP_UUID}
    for d in sorted(all_dirs, key=lambda p: p.as_posix()):
        group_uuids[d] = make_uuid(f"group:{d.as_posix()}", used_uuids)

    # Build children lists for each group
    group_subdirs: Dict[Path, List[Path]] = {g: [] for g in group_uuids}
    for d in sorted(all_dirs, key=lambda p: p.as_posix()):
        group_subdirs[d.parent].append(d)

    group_files: Dict[Path, List[Tuple[str, str]]] = {g: [] for g in group_uuids}
    for rel in swift_rel_paths:
        group_files[rel.parent].append((file_ref_uuids[rel], rel.name))
    # Special non-Swift files
    group_files[Path("Resources")].append((ASSETS_REF_UUID, "Assets.xcassets"))
    group_files[Path(".")].append((INFO_PLIST_REF_UUID, "Info.plist"))

    # Render PBXBuildFile section
    build_file_lines: List[str] = []
    for rel in swift_rel_paths:
        bf_uuid = build_file_uuids[rel]
        fr_uuid = file_ref_uuids[rel]
        name = rel.name
        build_file_lines.append(
            f"\t\t{bf_uuid} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {fr_uuid} /* {name} */; }};"
        )
    build_file_lines.append(
        f"\t\t{ASSETS_BUILD_UUID} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {ASSETS_REF_UUID} /* Assets.xcassets */; }};"
    )

    # Render PBXFileReference section
    file_ref_lines: List[str] = [
        f"\t\t{APP_PRODUCT_REF_UUID} /* Filmliste.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Filmliste.app; sourceTree = BUILT_PRODUCTS_DIR; }};",
        f'\t\t{INFO_PLIST_REF_UUID} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "Info.plist"; sourceTree = "<group>"; }};',
        f'\t\t{ASSETS_REF_UUID} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = "Assets.xcassets"; sourceTree = "<group>"; }};',
    ]
    for rel in swift_rel_paths:
        fr_uuid = file_ref_uuids[rel]
        name = rel.name
        file_ref_lines.append(
            f'\t\t{fr_uuid} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = "{name}"; sourceTree = "<group>"; }};'
        )

    # Render PBXGroup section
    group_lines: List[str] = []

    def emit_group(dir_path: Path, group_uuid: str, comment: str, path_attr: str) -> None:
        children_entries: List[str] = []
        for sub in sorted(group_subdirs[dir_path], key=lambda p: p.name.lower()):
            children_entries.append(f"\t\t\t\t{group_uuids[sub]} /* {sub.name} */,")
        for f_uuid, f_name in sorted(group_files[dir_path], key=lambda t: t[1].lower()):
            children_entries.append(f"\t\t\t\t{f_uuid} /* {f_name} */,")
        children_block = "\n".join(children_entries)
        group_lines.append(
            f"\t\t{group_uuid} /* {comment} */ = {{\n"
            f"\t\t\tisa = PBXGroup;\n"
            f"\t\t\tchildren = (\n"
            f"{children_block}\n"
            f"\t\t\t);\n"
            f'\t\t\tpath = "{path_attr}";\n'
            f'\t\t\tsourceTree = "<group>";\n'
            f"\t\t}};"
        )

    group_lines.append(
        f"\t\t{MAIN_GROUP_UUID} = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{FILMLISTE_ROOT_GROUP_UUID} /* Filmliste */,\n"
        f"\t\t\t\t{PRODUCTS_GROUP_UUID} /* Products */,\n"
        f"\t\t\t);\n"
        f'\t\t\tsourceTree = "<group>";\n'
        f"\t\t}};"
    )
    group_lines.append(
        f"\t\t{PRODUCTS_GROUP_UUID} /* Products */ = {{\n"
        f"\t\t\tisa = PBXGroup;\n"
        f"\t\t\tchildren = (\n"
        f"\t\t\t\t{APP_PRODUCT_REF_UUID} /* Filmliste.app */,\n"
        f"\t\t\t);\n"
        f"\t\t\tname = Products;\n"
        f'\t\t\tsourceTree = "<group>";\n'
        f"\t\t}};"
    )

    emit_group(Path("."), FILMLISTE_ROOT_GROUP_UUID, "Filmliste", "Filmliste")
    for d in sorted(all_dirs, key=lambda p: p.as_posix()):
        emit_group(d, group_uuids[d], d.name, d.name)

    # Render Sources build phase entries
    sources_entries = "\n".join(
        f"\t\t\t\t{build_file_uuids[rel]} /* {rel.name} in Sources */,"
        for rel in swift_rel_paths
    )

    pbxproj = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{chr(10).join(build_file_lines)}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{chr(10).join(file_ref_lines)}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{FRAMEWORKS_PHASE_UUID} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
{chr(10).join(group_lines)}
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{TARGET_UUID} /* Filmliste */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {TARGET_CONFIG_LIST_UUID} /* Build configuration list for PBXNativeTarget "Filmliste" */;
			buildPhases = (
				{SOURCES_PHASE_UUID} /* Sources */,
				{FRAMEWORKS_PHASE_UUID} /* Frameworks */,
				{RESOURCES_PHASE_UUID} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = Filmliste;
			productName = Filmliste;
			productReference = {APP_PRODUCT_REF_UUID} /* Filmliste.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{PROJECT_UUID} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1600;
				LastUpgradeCheck = 1600;
				TargetAttributes = {{
					{TARGET_UUID} = {{
						CreatedOnToolsVersion = 16.0;
					}};
				}};
			}};
			buildConfigurationList = {PROJECT_CONFIG_LIST_UUID} /* Build configuration list for PBXProject "Filmliste" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = de;
			hasScannedForEncodings = 0;
			knownRegions = (
				de,
				en,
				Base,
			);
			mainGroup = {MAIN_GROUP_UUID};
			productRefGroup = {PRODUCTS_GROUP_UUID} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{TARGET_UUID} /* Filmliste */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{RESOURCES_PHASE_UUID} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{ASSETS_BUILD_UUID} /* Assets.xcassets in Resources */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{SOURCES_PHASE_UUID} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{sources_entries}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		{PROJECT_DEBUG_CONFIG_UUID} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				ENABLE_TESTABILITY = YES;
				GCC_DYNAMIC_NO_PIC = NO;
				GCC_OPTIMIZATION_LEVEL = 0;
				GCC_PREPROCESSOR_DEFINITIONS = (
					"DEBUG=1",
					"$(inherited)",
				);
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				MTL_ENABLE_DEBUG_INFO = INCLUDE_SOURCE;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
			}};
			name = Debug;
		}};
		{PROJECT_RELEASE_CONFIG_UUID} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS = YES;
				CLANG_ANALYZER_NONNULL = YES;
				CLANG_CXX_LANGUAGE_STANDARD = "gnu++20";
				CLANG_ENABLE_MODULES = YES;
				CLANG_ENABLE_OBJC_ARC = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				ENABLE_NS_ASSERTIONS = NO;
				ENABLE_STRICT_OBJC_MSGSEND = YES;
				GCC_C_LANGUAGE_STANDARD = gnu17;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				MTL_ENABLE_DEBUG_INFO = NO;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				VALIDATE_PRODUCT = YES;
			}};
			name = Release;
		}};
		{TARGET_DEBUG_CONFIG_UUID} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Filmliste/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = ch.filmliste.app;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1";
			}};
			name = Debug;
		}};
		{TARGET_RELEASE_CONFIG_UUID} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME = AccentColor;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 1;
				ENABLE_PREVIEWS = YES;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = Filmliste/Info.plist;
				IPHONEOS_DEPLOYMENT_TARGET = 17.0;
				LD_RUNPATH_SEARCH_PATHS = (
					"$(inherited)",
					"@executable_path/Frameworks",
				);
				MARKETING_VERSION = 1.0.0;
				PRODUCT_BUNDLE_IDENTIFIER = ch.filmliste.app;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				SWIFT_OPTIMIZATION_LEVEL = "-O";
				SWIFT_VERSION = 5.0;
				TARGETED_DEVICE_FAMILY = "1";
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{PROJECT_CONFIG_LIST_UUID} /* Build configuration list for PBXProject "Filmliste" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{PROJECT_DEBUG_CONFIG_UUID} /* Debug */,
				{PROJECT_RELEASE_CONFIG_UUID} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{TARGET_CONFIG_LIST_UUID} /* Build configuration list for PBXNativeTarget "Filmliste" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{TARGET_DEBUG_CONFIG_UUID} /* Debug */,
				{TARGET_RELEASE_CONFIG_UUID} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */
	}};
	rootObject = {PROJECT_UUID} /* Project object */;
}}
"""

    scheme_xml = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES"
      buildArchitectures = "Automatic">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            <BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{TARGET_UUID}"
               BuildableName = "Filmliste.app"
               BlueprintName = "Filmliste"
               ReferencedContainer = "container:Filmliste.xcodeproj">
            </BuildableReference>
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES"
      shouldAutocreateTestPlan = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{TARGET_UUID}"
            BuildableName = "Filmliste.app"
            BlueprintName = "Filmliste"
            ReferencedContainer = "container:Filmliste.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         <BuildableReference
            BuildableIdentifier = "primary"
            BlueprintIdentifier = "{TARGET_UUID}"
            BuildableName = "Filmliste.app"
            BlueprintName = "Filmliste"
            ReferencedContainer = "container:Filmliste.xcodeproj">
         </BuildableReference>
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""

    pbxproj_path = repo_root / "Filmliste.xcodeproj" / "project.pbxproj"
    scheme_path = repo_root / "Filmliste.xcodeproj" / "xcshareddata" / "xcschemes" / "Filmliste.xcscheme"
    pbxproj_path.parent.mkdir(parents=True, exist_ok=True)
    scheme_path.parent.mkdir(parents=True, exist_ok=True)

    pbxproj_path.write_text(pbxproj, encoding="utf-8")
    scheme_path.write_text(scheme_xml, encoding="utf-8")

    return len(swift_rel_paths), [p.as_posix() for p in swift_rel_paths]


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    count, files = generate_xcodeproj(repo_root)
    print(f"Generated Filmliste.xcodeproj with {count} Swift source files:")
    for f in files:
        print(f"  - Filmliste/{f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

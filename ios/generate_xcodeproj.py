#!/usr/bin/env python3
"""Generate a ready-to-open Dogewallet.xcodeproj without requiring XcodeGen."""

from pathlib import Path

ROOT = Path(__file__).resolve().parent
APP = ROOT / "DogewalletApp"
PROJECT = ROOT / "Dogewallet.xcodeproj"
PROJECT.mkdir(exist_ok=True)

swift_files = sorted(p.name for p in APP.glob("*.swift"))

# Stable 24-char IDs
ids = {
    "project": "A10000000000000000000001",
    "target": "A10000000000000000000002",
    "sources": "A10000000000000000000003",
    "resources": "A10000000000000000000004",
    "frameworks": "A10000000000000000000005",
    "product": "A10000000000000000000006",
    "main_group": "A10000000000000000000007",
    "app_group": "A10000000000000000000008",
    "products_group": "A10000000000000000000009",
    "assets": "A1000000000000000000000A",
    "assets_build": "A1000000000000000000000B",
    "info": "A1000000000000000000000C",
    "package_ref": "A1000000000000000000000D",
    "package_product": "A1000000000000000000000E",
    "package_build": "A1000000000000000000000F",
    "project_debug": "A10000000000000000000010",
    "project_release": "A10000000000000000000011",
    "target_debug": "A10000000000000000000012",
    "target_release": "A10000000000000000000013",
    "project_configs": "A10000000000000000000014",
    "target_configs": "A10000000000000000000015",
}

file_ids = {}
build_ids = {}
for i, name in enumerate(swift_files, start=1):
    file_ids[name] = f"B1000000000000000000{i:04d}"
    build_ids[name] = f"C1000000000000000000{i:04d}"

def file_refs():
    lines = []
    for name in swift_files:
        lines.append(
            f'\t\t{file_ids[name]} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = "<group>"; }};'
        )
    lines.append(
        f'\t\t{ids["assets"]} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = "<group>"; }};'
    )
    lines.append(
        f'\t\t{ids["info"]} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; }};'
    )
    lines.append(
        f'\t\t{ids["product"]} /* Dogewallet.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Dogewallet.app; sourceTree = BUILT_PRODUCTS_DIR; }};'
    )
    return "\n".join(lines)

def build_files():
    lines = []
    for name in swift_files:
        lines.append(
            f'\t\t{build_ids[name]} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_ids[name]} /* {name} */; }};'
        )
    lines.append(
        f'\t\t{ids["assets_build"]} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {ids["assets"]} /* Assets.xcassets */; }};'
    )
    lines.append(
        f'\t\t{ids["package_build"]} /* DogewalletCore in Frameworks */ = {{isa = PBXBuildFile; productRef = {ids["package_product"]} /* DogewalletCore */; }};'
    )
    return "\n".join(lines)

app_children = "\n".join(
    [f'\t\t\t\t{file_ids[name]} /* {name} */,' for name in swift_files]
    + [
        f'\t\t\t\t{ids["assets"]} /* Assets.xcassets */,',
        f'\t\t\t\t{ids["info"]} /* Info.plist */,',
    ]
)
source_entries = "\n".join(f'\t\t\t\t{build_ids[name]} /* {name} in Sources */,' for name in swift_files)

pbx = f"""// !$*UTF8*$!
{{
	archiveVersion = 1;
	classes = {{
	}};
	objectVersion = 56;
	objects = {{

/* Begin PBXBuildFile section */
{build_files()}
/* End PBXBuildFile section */

/* Begin PBXFileReference section */
{file_refs()}
/* End PBXFileReference section */

/* Begin PBXFrameworksBuildPhase section */
		{ids["frameworks"]} /* Frameworks */ = {{
			isa = PBXFrameworksBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{ids["package_build"]} /* DogewalletCore in Frameworks */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
		{ids["main_group"]} = {{
			isa = PBXGroup;
			children = (
				{ids["app_group"]} /* DogewalletApp */,
				{ids["products_group"]} /* Products */,
			);
			sourceTree = "<group>";
		}};
		{ids["app_group"]} /* DogewalletApp */ = {{
			isa = PBXGroup;
			children = (
{app_children}
			);
			path = DogewalletApp;
			sourceTree = "<group>";
		}};
		{ids["products_group"]} /* Products */ = {{
			isa = PBXGroup;
			children = (
				{ids["product"]} /* Dogewallet.app */,
			);
			name = Products;
			sourceTree = "<group>";
		}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
		{ids["target"]} /* Dogewallet */ = {{
			isa = PBXNativeTarget;
			buildConfigurationList = {ids["target_configs"]} /* Build configuration list for PBXNativeTarget "Dogewallet" */;
			buildPhases = (
				{ids["sources"]} /* Sources */,
				{ids["frameworks"]} /* Frameworks */,
				{ids["resources"]} /* Resources */,
			);
			buildRules = (
			);
			dependencies = (
			);
			name = Dogewallet;
			packageProductDependencies = (
				{ids["package_product"]} /* DogewalletCore */,
			);
			productName = Dogewallet;
			productReference = {ids["product"]} /* Dogewallet.app */;
			productType = "com.apple.product-type.application";
		}};
/* End PBXNativeTarget section */

/* Begin PBXProject section */
		{ids["project"]} /* Project object */ = {{
			isa = PBXProject;
			attributes = {{
				BuildIndependentTargetsInParallel = 1;
				LastSwiftUpdateCheck = 1500;
				LastUpgradeCheck = 1500;
				TargetAttributes = {{
					{ids["target"]} = {{
						CreatedOnToolsVersion = 15.0;
					}};
				}};
			}};
			buildConfigurationList = {ids["project_configs"]} /* Build configuration list for PBXProject "Dogewallet" */;
			compatibilityVersion = "Xcode 14.0";
			developmentRegion = en;
			hasScannedForEncodings = 0;
			knownRegions = (
				en,
				Base,
			);
			mainGroup = {ids["main_group"]};
			packageReferences = (
				{ids["package_ref"]} /* XCLocalSwiftPackageReference "DogewalletCore" */,
			);
			productRefGroup = {ids["products_group"]} /* Products */;
			projectDirPath = "";
			projectRoot = "";
			targets = (
				{ids["target"]} /* Dogewallet */,
			);
		}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
		{ids["resources"]} /* Resources */ = {{
			isa = PBXResourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
				{ids["assets_build"]} /* Assets.xcassets in Resources */,
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
		{ids["sources"]} /* Sources */ = {{
			isa = PBXSourcesBuildPhase;
			buildActionMask = 2147483647;
			files = (
{source_entries}
			);
			runOnlyForDeploymentPostprocessing = 0;
		}};
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
		{ids["project_debug"]} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = dwarf;
				ENABLE_TESTABILITY = YES;
				GCC_DYNAMIC_NO_PIC = NO;
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				ONLY_ACTIVE_ARCH = YES;
				SDKROOT = iphoneos;
				SWIFT_ACTIVE_COMPILATION_CONDITIONS = DEBUG;
				SWIFT_OPTIMIZATION_LEVEL = "-Onone";
				SWIFT_VERSION = 5.9;
			}};
			name = Debug;
		}};
		{ids["project_release"]} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ALWAYS_SEARCH_USER_PATHS = NO;
				CLANG_ENABLE_MODULES = YES;
				COPY_PHASE_STRIP = NO;
				DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
				IPHONEOS_DEPLOYMENT_TARGET = 16.0;
				SDKROOT = iphoneos;
				SWIFT_COMPILATION_MODE = wholemodule;
				SWIFT_VERSION = 5.9;
				VALIDATE_PRODUCT = YES;
			}};
			name = Release;
		}};
		{ids["target_debug"]} /* Debug */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 8;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = DogewalletApp/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 0.1.7-alpha;
				PRODUCT_BUNDLE_IDENTIFIER = app.buck.dogewallet;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = 1;
			}};
			name = Debug;
		}};
		{ids["target_release"]} /* Release */ = {{
			isa = XCBuildConfiguration;
			buildSettings = {{
				ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;
				CODE_SIGN_STYLE = Automatic;
				CURRENT_PROJECT_VERSION = 8;
				GENERATE_INFOPLIST_FILE = NO;
				INFOPLIST_FILE = DogewalletApp/Info.plist;
				LD_RUNPATH_SEARCH_PATHS = "$(inherited) @executable_path/Frameworks";
				MARKETING_VERSION = 0.1.7-alpha;
				PRODUCT_BUNDLE_IDENTIFIER = app.buck.dogewallet;
				PRODUCT_NAME = "$(TARGET_NAME)";
				SWIFT_EMIT_LOC_STRINGS = YES;
				TARGETED_DEVICE_FAMILY = 1;
			}};
			name = Release;
		}};
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
		{ids["project_configs"]} /* Build configuration list for PBXProject "Dogewallet" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{ids["project_debug"]} /* Debug */,
				{ids["project_release"]} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
		{ids["target_configs"]} /* Build configuration list for PBXNativeTarget "Dogewallet" */ = {{
			isa = XCConfigurationList;
			buildConfigurations = (
				{ids["target_debug"]} /* Debug */,
				{ids["target_release"]} /* Release */,
			);
			defaultConfigurationIsVisible = 0;
			defaultConfigurationName = Release;
		}};
/* End XCConfigurationList section */

/* Begin XCLocalSwiftPackageReference section */
		{ids["package_ref"]} /* XCLocalSwiftPackageReference "DogewalletCore" */ = {{
			isa = XCLocalSwiftPackageReference;
			relativePath = DogewalletCore;
		}};
/* End XCLocalSwiftPackageReference section */

/* Begin XCSwiftPackageProductDependency section */
		{ids["package_product"]} /* DogewalletCore */ = {{
			isa = XCSwiftPackageProductDependency;
			package = {ids["package_ref"]} /* XCLocalSwiftPackageReference "DogewalletCore" */;
			productName = DogewalletCore;
		}};
/* End XCSwiftPackageProductDependency section */
	}};
	rootObject = {ids["project"]} /* Project object */;
}}
"""

(PROJECT / "project.pbxproj").write_text(pbx)
print(f"wrote {PROJECT / 'project.pbxproj'} with {len(swift_files)} Swift files")

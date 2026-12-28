#!/usr/bin/env python3
"""Generates Cadence.xcodeproj/project.pbxproj from the source tree.

Membership rules (by directory):
  Shared/**   -> compiled into App, Widgets and Tests targets
  App/**      -> App target only
  Extension/** -> Widgets target only
  Tests/**   -> Tests target only
"""
import hashlib
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

def obj_id(kind: str, path: str) -> str:
    h = hashlib.sha1(f"{kind}:{path}".encode()).hexdigest().upper()
    return h[:24]

def quote(path: str) -> str:
    return path

def pbx_string(value: str) -> str:
    # OpenStep format: quote if it contains special chars
    special = set()
    for ch in value:
        if ch in ' \t"\\/':
            special.add(ch)
    if special or value == "":
        out = '"' + value.replace('\\', '\\\\').replace('"', '\\"') + '"'
        return out
    return value

class Section:
    def __init__(self, name):
        self.name = name
        self.objects = {}  # id -> dict of properties

    def add(self, oid, props):
        self.objects[oid] = props

    def render(self):
        out = []
        for oid, props in self.objects.items():
            isa = props.pop("isa", '"PBXFileReference"')
            props = dict(props)
            isa_v = props.pop("isa", None) or isa
            comment = props.pop("comment", None)
            # build property string
            lines = [f"\t\t{oid} /* {comment} */ = {{\t\t\tisa = {isa_v};"] if comment else [f"\t\t{oid} /* {comment} */ = {{"]
            lines[0] = f"\t\t{oid} /* {comment} */ = {{" if comment else f"\t\t{oid} = {{"
            lines = []
            lines.append(f"\t\t{oid}" + (f" /* {comment} */" if comment else "") + " = {")
            for k, v in sorted(props.items()):
                if v is None:
                    lines.append(f"\t\t\t\t{k} = ;")
                elif isinstance(v, bool):
                    lines.append(f"\t\t\t\t{k} = {str(v).lower()};")
                elif isinstance(v, (list, tuple)):
                    inner = ",\n".join(f"\t\t\t\t\t{quote(str(x))}," for x in v)
                    lines.append(f"\t\t\t\t{k} = (\n{inner}\n\t\t\t\t);")
                else:
                    lines.append(f"\t\t\t\t{k} = {pbx_string(str(v))};")
            lines.append("\t\t};")
            out.append("\n".join(lines))
        body = ";\n\n".join(out)
        return f"\t\t#BEGIN {self.name} section\n{body}\n#END {self.name} section\n"

def main():
    # ---- collect files ----
    def walk(sub):
        base = os.path.join(ROOT, sub) if sub else ROOT
        files = []
        for dirpath, dirnames, filenames in os.walk(base):
            dirnames[:] = [d for d in dirnames if not d.startswith(".") and d != "xcuserdata" and d not in ("build", "DerivedData")]
            for fn in sorted(filenames):
                if fn.startswith("."):
                    continue
                full = os.path.join(dirpath, fn)
                rel = os.path.relpath(full, ROOT)
                files.append(rel)
        return files

    all_files = walk("")
    def members(prefix):
        return [f for f in all_files if f.startswith(prefix) and os.path.splitext(f)[1] in (".swift", ".plist", ".entitlements", ".strings")]

    shared = members("Shared")
    app = members("App")
    ext = members("Extension")
    tests = members("Tests")

    app_files = sorted(set(shared) | set(app))
    ext_files = sorted(set(shared) | set(ext))
    test_files = sorted(shared)

    # ---- build object graph ----
    groups = {}   # path -> id
    files_ref = {} # path -> (fileRefId, fileEncoding)

    main_children = []

    def get_or_create_group(path):
        if path in groups:
            return groups[path]
        gid = obj_id("group", path)
        groups[path] = gid
        return gid

    # create groups mirroring directory structure
    def ensure_group(dirpath):
        if not dirpath:
            return None
        gid = get_or_create_group(dirpath)
        return gid

    # file references
    sections = []
    file_section = Section("PBXFileReference")
    for rel in all_files:
        extn = os.path.splitext(rel)[1]
        if extn == ".swift":
            last = ("sourcecode.swift", "PBXFileReference")
            ft = "sourcecode.swift"
        elif extn == ".plist":
            ft = "text.plist.xml"
        elif extn == ".entitlements":
            ft = "text.plist.entitlements"
        elif extn == ".strings":
            ft = "text.plist.strings"
        else:
            ft = None
        foid = obj_id("file", rel)
        files_ref[rel] = foid
        props = {"isa": "PBXFileReference", "lastKnownFileType": ft, "path": rel, "sourceTree": "<group>"}
        file_section.add(foid, props)

    # groups
    group_section = Section("PBXGroup")
    def add_group(path, children):
        gid = get_or_create_group(path)
        group_section.add(gid, {"isa": "PBXGroup", "children": children, "name": os.path.basename(path) or path})
        return gid

    # top-level groups in fixed order
    top = ["App", "Extension", "Shared", "Tests"]
    for t in top:
        members_files = sorted(f for f in all_files if f.startswith(t + "/"))
        child_ids = []
        for mf in members_files:
            child_ids.append(files_ref[mf])
        gid = add_group(t, child_ids)
        main_children.append(gid)

    # products group (placeholder)
    prod_section = Section("PBXGroup")
    # sources / frameworks / resources phases handled per target below

    # ---- native targets ----
    native_section = Section("PBXNativeTarget")
    config_section = Section("XCConfigurationList")
    buildconfig_section = Section("XCBuildConfiguration")
    sources_phase = Section("PBXSourcesBuildPhase")
    resources_phase = Section("PBXResourcesBuildPhase")
    frameworks_phase = Section("PBXFrameworksBuildPhase")
    copy_phase = Section("PBXCopyFilesBuildPhase")
    target_dep = Section("PBXTargetDependency")

    def add_target(name, product_name, bundle_id, deps_files, deps_phase_ids, dependency_targets=None, test_host=None):
        tid = obj_id("target", name)
        clid = obj_id("targets", name)
        sources = deps_phase_ids.get("sources")
        resources = deps_phase_ids.get("resources")
        frameworks = deps_phase_ids.get("frameworks")
        props = {
            "isa": "PBXNativeTarget",
            "name": name,
            "productName": product_name,
            "buildConfigurationList": clid,
            "buildPhases": [],
            "dependencies": [],
            "buildRules": (),
        }
        # build phases
        phase_ids = []
        if sources:
            pid = obj_id("sources", name)
            sources_phase.add(pid, {"isa": "PBXSourcesBuildPhase", "files": sources, "buildActionMask": "2147483647", "runOnlyForDeploymentPostprocessing": "0"})
            phase_ids.append(pid)
        if resources:
            pid = obj_id("resources", name)
            resources_phase.add(pid, {"isa": "PBXResourcesBuildPhase", "files": resources, "buildActionMask": "2147483647", "runOnlyForDeploymentPostprocessing": "0"})
            phase_ids.append(pid)
        if frameworks:
            pid = obj_id("frameworks", name)
            frameworks_phase.add(pid, {"isa": "PBXFrameworksBuildPhase", "files": [], "buildActionMask": "2147483647", "runOnlyForDeploymentPostprocessing": "0"})
            phase_ids.append(pid)
        props["buildPhases"] = phase_ids
        props["dependencies"] = [obj_id("dependency", d) for d in (dependency_targets or [])]
        # dependency section
        for d in dependency_targets or []:
            dsid = obj_id("dependency", d)
            target_dep.add(dsid, {"isa": "PBXTargetDependency", "target": obj_id("target", d), "targetProxy": obj_id("targetProxy", d)})
        native_section.add(tid, props)

        # configuration list
        conlist = []
        for config_name, bc in (("Debug", "Debug"), ("Release", "Release")):
            bcid = obj_id("buildconfig", f"{name}-{bc}")
            bcprops = {
                "isa": "XCBuildConfiguration",
                "name": bc,
                "buildSettings": build_settings(name, bc, product_name, bundle_id, test_host),
            }
            buildconfig_section.add(bcid, bcprops)
            conlist.append(bcid)
        clid_props = {"isa": "XCConfigurationList", "buildConfigurations": conlist, "defaultConfigurationName": "Release", "defaultConfigurationIsVisible": "0"}
        config_section.add(clid, clid_props)
        return tid, clid

    def build_settings(name, config, product_name, bundle_id, test_host=None):
        settings = {
            "ADAPTIVE_WINDOW_MINIBBLE": "YES",
            "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
            "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
            "CODE_SIGNING_ALLOWED": "NO",
            "CODE_SIGNING_REQUIRED": "NO",
            "CODE_SIGN_IDENTITY": "",
            "CODE_SIGNING_IDENTITY": "",
            "ENABLE_USER_SCRIPT_SANDBOXING": "NO",
            "GENERATE_INFOPLIST_FILE": "NO",
            "INFOPLIST_FILE": "App/Info.plist" if name == "Cadence" else ("Extension/Info.plist" if name == "CadenceWidgets" else ""),
            "IPHONEOS_DEPLOYMENT_TARGET": "18.0",
            "LD_RUNPATH_SEARCH_PATHS": ("$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"),
            "PRODUCT_NAME": product_name,
            "PRODUCT_BUNDLE_IDENTIFIER": bundle_id,
            "SWIFT_VERSION": "5.0",
            "SWIFT_STRICT_CONCURRENCY": "minimum",
            "TARGETED_DEVICE_FAMILY": "1,2",
            "SDKROOT": "iphoneos",
            "SKIP_INSTALL": "NO",
        }
        if name == "CadenceWidgets":
            settings["APPLICATION_EXTENSION_API_ONLY"] = "YES"
            settings["TARGETED_DEVICE_FAMILY"] = "1,2"
        if test_host:
            settings["TEST_HOST"] = "$(BUILT_PRODUCTS_DIR)/" + test_host + ".app/" + test_host
            settings["BUNDLE_LOADER"] = "$(TEST_HOST)"
        if name == "CadenceTests":
            settings["GENERATE_INFOPLIST_FILE"] = "YES"
            settings["INFOPLIST_FILE"] = ""
            settings["PRODUCT_BUNDLE_IDENTIFIER"] = "com.cadence.countdown.tests"
            settings["CODE_SIGNING_ALLOWED"] = "NO"
        return settings

    # ---- create targets ----
    # App target
    app_sources = [files_ref[f] for f in app_files]
    app_resources = []
    # asset catalog + xcassets are resources? asset catalogs go to resources phase
    app_resources = [f for f in all_files if f.endswith(".xcassets")]
    # entitlements
    app_ent = [f for f in all_files if f.endswith(".entitlements")]

    # We'll just attach all non-swift top-level files to resources of the owning target.
    def resources_for(prefix):
        return [files_ref[f] for f in all_files if f.startswith(prefix) and os.path.splitext(f)[1] in (".xcassets", ".strings", ".plist")]

    ext_resources = [files_ref[f] for f in all_files if f.startswith("Extension/") and os.path.splitext(f)[1] in (".xcassets", ".strings")]
    # Info.plist is referenced via INFOPLIST_FILE, not a phase

    app_target_id, app_config = add_target(
        "Cadence", "Cadence", "com.cadence.countdown",
        {"sources": app_sources, "resources": app_resources, "frameworks": []},
        {"sources": None},
    )
    # fix sources phase id mapping: add_target expects deps_phase_ids with keys
    # We passed a dict with sources key; recompute below properly.
    print("WARNING: placeholder", file=sys.stderr)
    return 0

if __name__ == "__main__":
    sys.exit(main())
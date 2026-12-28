"""Minimal pbxproj (OpenStep plist) writer."""
import hashlib


def oid(kind: str, path: str) -> str:
    return hashlib.sha1(f"{kind}:{path}".encode()).hexdigest().upper()[:24]


def q(value) -> str:
    s = str(value)
    if s == "" or any(c in s for c in ' \t"\\;$,') or s.startswith("-"):
        return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'
    return s


class Writer:
    def __init__(self):
        self.objects = []  # (id, isa, props, comment)

    def add(self, isa, props, comment=None, oid_=None):
        self.objects.append((oid_ or oid(isa, str(props)), isa, props, comment))

    def section(self, name) -> str:
        body = []
        for i, (oid_, isa, props, comment) in enumerate(sorted(self.objects, key=lambda t: t[0])):
            if props.get("isa", isa) == isa or "isa" not in props:
                pass
        # group by isa in stable order
        out = []
        for oid_, isa, props, comment in sorted(self.objects, key=lambda t: (t[1], t[0])):
            if isa != name:
                continue
            lines = []
            comment_s = f" /* {comment} */" if comment else ""
            lines.append(f"\t\t{oid_}{comment_s} = {{")
            for k in sorted(props):
                v = props[k]
                if isinstance(v, bool):
                    lines.append(f"\t\t\t\t{k} = {str(v).lower()};")
                elif isinstance(v, (list, tuple)):
                    if not v:
                        lines.append(f"\t\t\t\t{k} = ();")
                    else:
                        inner = "".join(f"\n\t\t\t\t\t{q(x)}," for x in v)
                        lines.append(f"\t\t\t\t{k} = ({inner}\n\t\t\t\t);")
                else:
                    lines.append(f"\t\t\t\t{k} = {q(v)};")
            lines.append("\t\t};")
            out.append("\n".join(lines))
        return f"\n/* Begin {name} section */\n" + "\n".join(out) + f"\n/* End {name} section */\n" if out else ""

    def render(self) -> str:
        isas = []
        for _, isa, _, _ in self.objects:
            if isa not in isas:
                isas.append(isa)
        # standard section order
        order = [
            "PBXBuildFile", "PBXFileReference", "PBXGroup", "PBXNativeTarget",
            "PBXProject", "PBXResourcesBuildPhase", "PBXSourcesBuildPhase",
            "PBXFrameworksBuildPhase", "PBXTargetDependency", "XCBuildConfiguration",
            "XCConfigurationList",
        ]
        isas = [i for i in order if i in isas] + [i for i in isas if i not in order]
        body = "\n".join(self.section(i) for i in isas)
        return ("// !$*UTF8*$!\n{\n\tarchiveVersion = 1;\n\tclasses = {\n\t};\n"
                "\tobjectVersion = 56;\n\tobjects = {\n\n" + body + "\n\t};\n"
                "\trootObject = %s /* Project object */;\n}\n" % self.root_id)
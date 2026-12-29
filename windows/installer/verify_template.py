#!/usr/bin/env python3
"""Static checks for the Viewer installer association template.

The isolated test build uses the same value names and command layout as the
production build while writing under a throwaway HKCU root. These checks fail
when the two branches drift, when a supported extension loses its Open with or
capabilities entry, when a format points at the wrong icon resource, or when
unconditional registry deletion is reintroduced.
"""

from __future__ import annotations

import hashlib
import pathlib
import re
import struct
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
ISS = ROOT / "windows" / "installer" / "viewer.iss"
SCOPE = ROOT / "lib" / "src" / "browser" / "directory_scope.dart"
RESOURCE_H = ROOT / "windows" / "runner" / "resource.h"
RUNNER_RC = ROOT / "windows" / "runner" / "Runner.rc"
RESOURCES = ROOT / "windows" / "runner" / "resources"

REGISTERED_NAME = "LumaLeaf Viewer"
EXTENSIONS = (".png", ".jpg", ".jpeg", ".apng", ".gif", ".webp", ".tif", ".tiff", ".bmp", ".qwir", ".qwb")
ICON_SIZES = {16, 20, 24, 32, 40, 48, 64, 96, 128, 256}
LEGACY = {
    "prog_id": "LumaLeaf.Viewer.Image",
    "friendly": "Image document",
    "macro": "IDI_IMAGE_DOCUMENT",
    "ico": "image_document.ico",
    "svg": "image_document.svg",
    "label": "IMG",
}
# label, extensions, ProgID, resource macro, icon file, friendly type name, accent pair
FORMATS = (
    ("PNG", (".png",), "LumaLeaf.Viewer.PNG", "IDI_IMAGE_DOCUMENT_PNG",
     "image_document_png.ico", "PNG image", ("#0E9C84", "#06685E")),
    ("JPG", (".jpg", ".jpeg"), "LumaLeaf.Viewer.JPEG", "IDI_IMAGE_DOCUMENT_JPG",
     "image_document_jpg.ico", "JPG image", ("#B26A10", "#8A4E08")),
    ("QWIR", (".qwir",), "LumaLeaf.Viewer.QWIR", "IDI_IMAGE_DOCUMENT_QWIR",
     "image_document_qwir.ico", "QWIR project", ("#2562DA", "#1B47A8")),
    ("QWB", (".qwb",), "LumaLeaf.Viewer.QWB", "IDI_IMAGE_DOCUMENT_QWB",
     "image_document_qwb.ico", "QWB project", ("#6A4FD0", "#4E33A8")),
    ("APNG", (".apng",), "LumaLeaf.Viewer.APNG", "IDI_IMAGE_DOCUMENT_APNG",
     "image_document_apng.ico", "APNG image", ("#0E9C84", "#06685E")),
    ("GIF", (".gif",), "LumaLeaf.Viewer.GIF", "IDI_IMAGE_DOCUMENT_GIF",
     "image_document_gif.ico", "GIF image", ("#6A4FD0", "#4E33A8")),
    ("WEBP", (".webp",), "LumaLeaf.Viewer.WEBP", "IDI_IMAGE_DOCUMENT_WEBP",
     "image_document_webp.ico", "WebP image", ("#2562DA", "#1B47A8")),
    ("TIFF", (".tif", ".tiff"), "LumaLeaf.Viewer.TIFF", "IDI_IMAGE_DOCUMENT_TIFF",
     "image_document_tiff.ico", "TIFF image", ("#B26A10", "#8A4E08")),
    ("BMP", (".bmp",), "LumaLeaf.Viewer.BMP", "IDI_IMAGE_DOCUMENT_BMP",
     "image_document_bmp.ico", "BMP image", ("#B26A10", "#8A4E08")),
)
CHECKS = 0


def require(condition: bool, message: str) -> None:
    global CHECKS
    CHECKS += 1
    if not condition:
        raise SystemExit(f"FAIL: {message}")


def read(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8")


def ico_sizes(path: pathlib.Path) -> set[int]:
    data = path.read_bytes()
    reserved, kind, count = struct.unpack_from("<HHH", data, 0)
    if reserved != 0 or kind != 1:
        raise ValueError("not an ICO file")
    sizes: set[int] = set()
    for index in range(count):
        width, height = struct.unpack_from("<BB", data, 6 + index * 16)
        width = width or 256
        height = height or 256
        if width != height:
            raise ValueError("ICO frame is not square")
        sizes.add(width)
    return sizes


def main() -> None:
    iss = read(ISS)
    scope = read(SCOPE)
    resource_h = read(RESOURCE_H)
    runner_rc = read(RUNNER_RC)

    # The app's supported-open set is the single extension list the installer
    # must offer; adding an extension requires updating this test and the ISS.
    for extension in EXTENSIONS:
        require(f"'{extension}'" in scope, f"supported-open scope is missing {extension}")
    require(
        "bool isSupportedOpenExtension(" in scope,
        "supported-open extension predicate is missing",
    )
    raster = re.search(r"const Set<String> _rasterExtensions = <String>\{([^}]+)\};", scope)
    projects = re.search(r"const Set<String> _projectExtensions = <String>\{([^}]+)\};", scope)
    require(raster is not None and projects is not None, "supported-open extension sets are missing")
    dart_extensions = set(re.findall(r"'(\.[a-z0-9]+)'", raster.group(1) + projects.group(1)))
    require(
        dart_extensions == set(EXTENSIONS),
        f"installer association formats {sorted(EXTENSIONS)} do not match supported-open formats {sorted(dart_extensions)}",
    )
    installed_extensions = tuple(ext for fmt in FORMATS for ext in fmt[1])
    require(
        sorted(installed_extensions) == sorted(EXTENSIONS),
        "each supported extension must map to exactly one format",
    )
    require(
        len({fmt[2] for fmt in FORMATS}) == len(FORMATS)
        and len({fmt[4] for fmt in FORMATS}) == len(FORMATS),
        "each format needs its own ProgID and icon file",
    )

    macros = re.search(r"#ifdef IsolatedTest\s+(.*?)#else\s+(.*?)#endif", iss, re.S)
    require(macros is not None, "the IsolatedTest macro branch is missing")
    isolated, production = macros.group(1), macros.group(2)

    for value in (
        r"Software\Classes",
        r"Software\LumaLeaf\Viewer\Capabilities",
        r"Software\RegisteredApplications",
    ):
        require(value in production, f"production root is missing {value}")
        require(value not in isolated, f"isolated branch leaks production root {value}")
    for value in (
        r"Software\LumaLeaf\ViewerIsolatedTest\Classes",
        r"Software\LumaLeaf\ViewerIsolatedTest\Capabilities",
        r"Software\LumaLeaf\ViewerIsolatedTest\RegisteredApplications",
    ):
        require(value in isolated, f"isolated root is missing {value}")

    require(
        re.search(r"\b(?:uninsdeletekey|uninsdeletevalue|deletekey)\b", iss, re.I)
        is None,
        "unconditional registry deletion flag is not allowed",
    )

    # Resource IDs are declared once and drive both the RC embedding and the
    # installer's DefaultIcon references.
    resource_ids: dict[str, int] = {
        name: int(value)
        for name, value in re.findall(r"#define\s+(IDI_[A-Z0-9_]+)\s+(\d+)\b", resource_h)
    }
    require(resource_ids.get("IDI_APP_ICON") == 101, "IDI_APP_ICON must stay resource 101")
    require(resource_ids.get(LEGACY["macro"]) == 102, "the generic IMG document icon must stay resource 102")
    require(
        len({resource_ids.get(fmt[3]) for fmt in FORMATS}) == len(FORMATS)
        and not ({resource_ids.get(fmt[3]) for fmt in FORMATS} & {101, 102}),
        "the per-format document icons need distinct resource IDs separate from the app and legacy icons",
    )

    def check_icon(macro: str, ico_name: str) -> None:
        require(macro in resource_ids, f"{macro} is missing from resource.h")
        require(
            re.search(rf'{macro}\s+ICON\s+"resources\\\\{re.escape(ico_name)}"', runner_rc) is not None,
            f"{macro} is not embedded from {ico_name} in Runner.rc",
        )
        ico_path = RESOURCES / ico_name
        require(ico_path.is_file(), f"{ico_name} is missing")
        require(ico_sizes(ico_path) == ICON_SIZES, f"{ico_name} must contain frames at every expected size")
        require(
            (RESOURCES / (ico_name[:-4] + ".svg")).is_file(),
            f"SVG master for {ico_name} is missing",
        )

    check_icon(LEGACY["macro"], LEGACY["ico"])
    for fmt in FORMATS:
        check_icon(fmt[3], fmt[4])

    # Distinct artwork, plus the approved accent gradients on each SVG master.
    require(
        len({hashlib.sha256((RESOURCES / fmt[4]).read_bytes()).hexdigest() for fmt in FORMATS}) == len(FORMATS),
        "format icons must not be byte-identical",
    )
    for fmt in FORMATS:
        label, _, _, _, ico_name, _, accents = fmt
        svg = read(RESOURCES / (ico_name[:-4] + ".svg"))
        require(f">{label}</text>" in svg, f"{label} lettermark is missing from its SVG master")
        require(
            f'stop-color="{accents[0]}"' in svg and f'stop-color="{accents[1]}"' in svg,
            f"{label} SVG master does not use the approved accent gradient",
        )
    require(">IMG</text>" in read(RESOURCES / LEGACY["svg"]), "legacy IMG fallback master was changed")

    registry = re.search(r"\[Registry\]\s*(.*?)(?:\n\[|\Z)", iss, re.S)
    require(registry is not None, "the [Registry] section is missing")
    lines = [
        line.strip()
        for line in registry.group(1).splitlines()
        if line.strip()
        and not line.strip().startswith(";")
        and not line.strip().startswith("#")
    ]
    require(len(lines) > 0, "the [Registry] section is empty")
    for line in lines:
        require("Tasks: openwith" in line, f"association entry is not gated by openwith: {line}")
        require(
            '"UserChoice"' not in line and "FileExts" not in line,
            f"the installer must not write protected choice values: {line}",
        )
        for extension in EXTENSIONS:
            if f"\\{extension}\\" in line or f'ValueName: "{extension}"' in line:
                require(
                    "OpenWithProgids" in line or "FileAssociations" in line,
                    f"the installer may only offer {extension} through OpenWithProgids/FileAssociations: {line}",
                )

    # Exact registry contract: every expected value and nothing else.
    expected: list[str] = []

    def add_progid(prog_id: str, friendly: str, macro: str) -> None:
        icon_id = resource_ids[macro]
        expected.extend(
            [
                f'Root: HKCU; Subkey: "{{#ClassesRoot}}\\{prog_id}"; ValueType: string; ValueName: ""; ValueData: "{friendly}"; Tasks: openwith',
                f'Root: HKCU; Subkey: "{{#ClassesRoot}}\\{prog_id}\\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{{app}}\\{{#ViewerExe}}"",-{icon_id}"; Tasks: openwith',
                f'Root: HKCU; Subkey: "{{#ClassesRoot}}\\{prog_id}\\shell\\open\\command"; ValueType: string; ValueName: ""; ValueData: """{{app}}\\{{#ViewerExe}}"" ""%1"""; Tasks: openwith',
            ]
        )

    add_progid(LEGACY["prog_id"], LEGACY["friendly"], LEGACY["macro"])
    for label, exts, prog_id, macro, ico_name, friendly, accents in FORMATS:
        add_progid(prog_id, friendly, macro)
        for extension in exts:
            expected.append(
                f'Root: HKCU; Subkey: "{{#ClassesRoot}}\\{extension}\\OpenWithProgids"; ValueType: string; ValueName: "{prog_id}"; ValueData: ""; Tasks: openwith'
            )
            expected.append(
                f'Root: HKCU; Subkey: "{{#CapabilitiesRoot}}\\FileAssociations"; ValueType: string; ValueName: "{extension}"; ValueData: "{prog_id}"; Tasks: openwith'
            )
    expected.extend(
        [
            'Root: HKCU; Subkey: "{#RegisteredApplicationsRoot}"; ValueType: string; ValueName: "LumaLeaf Viewer"; ValueData: "{#CapabilitiesRoot}"; Tasks: openwith',
            'Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationName"; ValueData: "LumaLeaf Viewer"; Tasks: openwith',
            'Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationDescription"; ValueData: "{cm:AppDescription}"; Tasks: openwith',
            'Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "ApplicationIcon"; ValueData: """{app}\\{#ViewerExe}"",0"; Tasks: openwith',
            'Root: HKCU; Subkey: "{#CapabilitiesRoot}"; ValueType: string; ValueName: "InstallPath"; ValueData: "{app}"; Tasks: openwith',
        ]
    )
    missing = [line for line in expected if line not in lines]
    unexpected = [line for line in lines if line not in expected]
    require(not missing, f"missing registry contract line: {missing[:1]}")
    require(not unexpected, f"unexpected registry entry (legacy candidate, wrong icon or ungated value): {unexpected[:1]}")
    require(len(lines) == len(expected), "duplicate registry entries are not allowed")

    # The legacy ProgID must stay registered for old default choices, but must
    # never be offered as a new Open with candidate or FileAssociations value.
    for extension in EXTENSIONS:
        require(
            f'OpenWithProgids"; ValueType: string; ValueName: "{LEGACY["prog_id"]}"' not in iss,
            f"legacy ProgID must not be offered for {extension}",
        )
        require(
            f'ValueName: "{extension}"; ValueData: "{LEGACY["prog_id"]}"' not in iss,
            f"legacy ProgID must not be mapped in FileAssociations for {extension}",
        )

    for expected in (
        "ChangesAssociations=yes",
        "PrivilegesRequired=lowest",
        "ArchitecturesAllowed=x64compatible",
        "ArchitecturesInstallIn64BitMode=x64compatible",
        "AppId={{B9DEC0A7-E021-42D6-9DA1-3444DB23A6A4}",
    ):
        require(expected in iss, f"missing installer contract: {expected}")

    run = re.search(r"\[Run\]\s*(.*?)(?:\n\[|\Z)", iss, re.S)
    require(run is not None, "the [Run] section is missing")
    settings_line = next(
        (line for line in run.group(1).splitlines() if "ms-settings:defaultapps" in line),
        "",
    )
    for token in ("postinstall", "unchecked", "skipifsilent", "Check: OfferDefaultApps"):
        require(token in settings_line, f"finish-page settings link must stay opt-in/silent-safe: missing {token}")
    require(
        "Filename: \"{app}\\{#ViewerExe}\"" in run.group(1) and "skipifsilent" in run.group(1),
        "the Viewer launch entry must remain silent-safe",
    )

    # Ownership-aware cleanup and v0.1.1 migration.
    for expected in (
        "RegDeleteKeyIncludingSubkeys",
        "OwnsAssociation",
        "RemoveOwnedAssociation",
        "CurUninstallStepChanged",
        "InitializeUninstall",
        "MayBeDefault",
        "RemoveLegacyOpenWithCandidates",
        "RemoveProgId",
    ):
        require(expected in iss, f"missing ownership-aware cleanup: {expected}")
    for fmt in FORMATS:
        prog_id = fmt[2]
        require(f"RemoveProgId('{prog_id}')" in iss, f"cleanup does not remove {prog_id}")
        for extension in fmt[1]:
            require(
                f"RemoveOpenWithCandidate('{extension}', '{prog_id}')" in iss,
                f"cleanup does not remove {prog_id} from {extension}",
            )
    for extension in EXTENSIONS:
        require(
            f"RemoveOpenWithCandidate('{extension}', LegacyProgId)" in iss,
            f"cleanup does not remove the legacy Open with candidate for {extension}",
        )
    require("RemoveProgId(LegacyProgId)" in iss, "cleanup does not remove the legacy ProgID")
    require("IsViewerProgId" in iss, "default-app detection does not recognise every Viewer ProgID")
    for prog_id in [LEGACY["prog_id"], *(fmt[2] for fmt in FORMATS)]:
        require(f"'{prog_id}'" in iss, f"default-app detection is missing {prog_id}")
    require(
        "RegDeleteValue(HKCU, AssociationRegisteredApps, AssociationRegisteredName)" in iss,
        "cleanup must remove only Viewer's RegisteredApplications value",
    )
    require(
        "Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\FileExts\\" in iss
        and "UserChoice" in iss,
        "default-app detection should read Explorer UserChoice without writing it",
    )
    curstep = re.search(r"procedure CurStepChanged\(.*?\nend;", iss, re.S)
    require(curstep is not None, "CurStepChanged is missing")
    body = curstep.group(0)
    require("WizardIsTaskSelected('openwith')" in body, "CurStepChanged does not check the openwith task")
    require("RemoveLegacyOpenWithCandidates();" in body, "upgrade does not withdraw legacy Open with candidates")
    require("RemoveOwnedAssociation();" in body, "withdrawing the openwith task does not clean up")
    require(
        "function PrepareToInstall" in iss and "ComparePackedVersion" in iss,
        "installer must refuse an older version over a newer installation",
    )

    print(f"Template checks passed ({CHECKS}).")


if __name__ == "__main__":
    try:
        main()
    except SystemExit as error:
        print(error, file=sys.stderr)
        raise

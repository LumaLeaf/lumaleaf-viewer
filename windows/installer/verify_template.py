#!/usr/bin/env python3
"""Static checks for the Viewer installer association template.

The isolated test build uses the same value names and command layout as the
production build while writing under a throwaway HKCU root. These checks fail
when the two branches drift, when a supported extension loses its Open with or
capabilities entry, or when unconditional registry deletion is reintroduced.
"""

from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
ISS = ROOT / "windows" / "installer" / "viewer.iss"
SCOPE = ROOT / "lib" / "src" / "browser" / "directory_scope.dart"
RESOURCE_H = ROOT / "windows" / "runner" / "resource.h"
RUNNER_RC = ROOT / "windows" / "runner" / "Runner.rc"

PROG_ID = "LumaLeaf.Viewer.Image"
REGISTERED_NAME = "LumaLeaf Viewer"
EXTENSIONS = (".png", ".jpg", ".jpeg", ".qwir", ".qwb")
CHECKS = 0


def require(condition: bool, message: str) -> None:
    global CHECKS
    CHECKS += 1
    if not condition:
        raise SystemExit(f"FAIL: {message}")


def read(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8")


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

    registry = re.search(r"\[Registry\]\s*(.*?)(?:\n\[|\Z)", iss, re.S)
    require(registry is not None, "the [Registry] section is missing")
    lines = [
        line.strip()
        for line in registry.group(1).splitlines()
        if line.strip()
        and not line.strip().startswith(";")
        and not line.strip().startswith("#")
    ]
    require(len(lines) >= 18, "expected the full Viewer association registration")
    for line in lines:
        require("Tasks: openwith" in line, f"association entry is not gated by openwith: {line}")
        require(
            "UserChoice" not in line and "FileExts" not in line,
            f"the installer must not write protected choice values: {line}",
        )
        for extension in EXTENSIONS:
            if f"\\{extension}\\" in line or f'ValueName: "{extension}"' in line:
                require(
                    "OpenWithProgids" in line or "FileAssociations" in line,
                    f"the installer may only offer {extension} through OpenWithProgids/FileAssociations: {line}",
                )

    required_lines = (
        rf'Subkey: "{{#ClassesRoot}}\{PROG_ID}"; ValueType: string; ValueName: ""; ValueData: "Image document"',
        rf'Subkey: "{{#ClassesRoot}}\{PROG_ID}\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{{app}}\{{#ViewerExe}}"",-102"',
        rf'Subkey: "{{#ClassesRoot}}\{PROG_ID}\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{{app}}\{{#ViewerExe}}"" ""%1"""',
        'Subkey: "{#RegisteredApplicationsRoot}"; ValueType: string; ValueName: "LumaLeaf Viewer"',
    )
    for expected in required_lines:
        require(expected in iss, f"missing registry contract: {expected}")
    for extension in EXTENSIONS:
        require(
            rf'Subkey: "{{#ClassesRoot}}\{extension}\OpenWithProgids"; ValueType: string; ValueName: "{PROG_ID}"; ValueData: ""; Tasks: openwith' in iss,
            f"missing OpenWithProgids offer for {extension}",
        )
        require(
            f'Subkey: "{{#CapabilitiesRoot}}\\FileAssociations"; ValueType: string; ValueName: "{extension}"; ValueData: "{PROG_ID}"; Tasks: openwith' in iss,
            f"missing capabilities FileAssociations entry for {extension}",
        )

    for expected in (
        "ChangesAssociations=yes",
        "PrivilegesRequired=lowest",
        "ArchitecturesAllowed=x64compatible",
        "ArchitecturesInstallIn64BitMode=x64compatible",
        "AppId={{B9DEC0A7-E021-42D6-9DA1-3444DB23A6A4}",
    ):
        require(expected in iss, f"missing installer contract: {expected}")

    resource_id = re.search(r"#define\s+IDI_IMAGE_DOCUMENT\s+(\d+)\b", resource_h)
    require(resource_id is not None, "IDI_IMAGE_DOCUMENT is missing from resource.h")
    require(
        re.search(r'IDI_IMAGE_DOCUMENT\s+ICON\s+"resources\\\\image_document\.ico"', runner_rc),
        "the image document icon is not embedded by Runner.rc",
    )
    require(
        any(
            rf"\LumaLeaf.Viewer.Image\DefaultIcon" in line
            and f'ValueData: """{{app}}\\{{#ViewerExe}}"",-{resource_id.group(1)}"' in line
            for line in lines
        ),
        "the associated image documents must select the embedded image document icon",
    )
    require(
        (ROOT / "windows" / "runner" / "resources" / "image_document.ico").is_file(),
        "image_document.ico is missing",
    )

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

    for expected in (
        "RegDeleteKeyIncludingSubkeys",
        "OwnsAssociation",
        "RemoveOwnedAssociation",
        "CurUninstallStepChanged",
        "InitializeUninstall",
        "MayBeDefault",
    ):
        require(expected in iss, f"missing ownership-aware cleanup: {expected}")
    for extension in EXTENSIONS:
        require(
            f"AssociationClasses + '\\{extension}\\OpenWithProgids'" in iss,
            f"cleanup does not remove the Viewer OpenWithProgids value for {extension}",
        )
    require(
        "RegDeleteValue(HKCU, AssociationRegisteredApps, AssociationRegisteredName)" in iss,
        "cleanup must remove only Viewer's RegisteredApplications value",
    )
    require(
        "Software\\Microsoft\\Windows\\CurrentVersion\\Explorer\\FileExts\\" in iss
        and "UserChoice" in iss,
        "default-app detection should read Explorer UserChoice without writing it",
    )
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

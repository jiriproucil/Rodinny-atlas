"""Build a per-user Windows Installer package from a Flutter release directory using WiX 3."""
import argparse
import hashlib
import shutil
import subprocess
import tempfile
import uuid
from pathlib import Path
from xml.etree import ElementTree as ET

AUTHOR = "jiriproucil"
EMAIL = "j.proucil@gmail.com"
NAMESPACE = "http://schemas.microsoft.com/wix/2006/wi"
FAMILY_GUID = uuid.UUID("61de58cb-ee18-40c8-85df-47b093af06d6")
ET.register_namespace("", NAMESPACE)

def element(parent, tag, **attrs):
    return ET.SubElement(parent, "{%s}%s" % (NAMESPACE, tag), attrs)

def identifier(prefix, relative):
    return prefix + hashlib.sha256(relative.lower().encode()).hexdigest()[:26]

def read_build_version():
    pubspec = Path(__file__).resolve().parents[1] / "pubspec.yaml"
    if pubspec.exists():
        for line in pubspec.read_text(encoding="utf-8").splitlines():
            if line.startswith("version:"):
                return line.split(":", 1)[1].strip()
    raise ValueError(f"No version found in {pubspec}")

def read_version():
    return read_build_version().split("+", 1)[0]

# Keep the installer limited to the reviewed runtime. A stale build directory
# can also contain debugging files, local notes or a whole test project.
_RUNTIME = {
    "family_atlas.exe", "NOTICE", "flutter_windows.dll",
    "file_selector_windows_plugin.dll", "flutter_secure_storage_windows_plugin.dll",
    "url_launcher_windows_plugin.dll", "pdfium.dll", "pdfrx_pdfium_gate.dll",
    "sqlite3.dll", "data/app.so", "data/icudtl.dat",
    "agent/bin/atlas.exe", "agent/lib/pdfium.dll", "agent/lib/pdfrx_pdfium_gate.dll",
    "agent/lib/sqlite3.dll",
}
_RUNTIME.update("data/flutter_assets/" + name for name in (
    "AssetManifest.bin", "FontManifest.json", "NativeAssetsManifest.json", "NOTICES.Z",
    "assets/atlas-tree.png", "assets/novotni-1908.png", "assets/pdfium-licenses.txt",
    "assets/fonts/OFL.txt", "assets/fonts/PTSerif-Bold.ttf", "assets/fonts/PTSerif-Regular.ttf",
    "fonts/MaterialIcons-Regular.otf", "packages/material_ui/shaders/ink_sparkle.frag",
    "shaders/ink_sparkle.frag", "shaders/stretch_effect.frag",
))
_OPTIONAL_RUNTIME = {"msvcp140.dll", "vcruntime140.dll", "vcruntime140_1.dll"}

def windows_payload(release):
    files = set()
    allowed_dirs = {p for name in _RUNTIME for p in Path(name).parents}
    entries = sorted(release.rglob("*"), key=lambda p: p.parts)
    for entry in entries:
        relative = entry.relative_to(release)
        if entry.is_symlink() or entry.resolve() != release.resolve() / relative:
            raise ValueError(f"Unexpected link in Windows package: {relative}")
        if entry.is_dir():
            if relative not in allowed_dirs:
                raise ValueError(f"Unexpected directory in Windows package: {relative}")
        else:
            files.add(relative.as_posix())
    missing = _RUNTIME - files
    extra = files - _RUNTIME - _OPTIONAL_RUNTIME
    if missing or extra:
        raise ValueError(f"Windows package differs: missing={sorted(missing)}, extra={sorted(extra)}")
    return entries

def stamp_cli(executable):
    """Add Explorer version information to our freshly built, unsigned Dart CLI."""
    import ctypes as ct
    import struct

    version = read_build_version()
    major, minor, patch, build = map(int, version.replace("+", ".").split("."))
    ms, ls = major << 16 | minor, patch << 16 | build
    fixed = struct.pack("<13I", 0xFEEF04BD, 0x10000, ms, ls, ms, ls,
                        0x3F, 0, 0x40004, 1, 0, 0, 0)

    # VS_VERSION_INFO uses byte lengths for binary values, UTF-16 code units
    # for text, and DWORD alignment between child blocks.
    def align(data):
        return data + bytes(-len(data) % 4)

    def wide(text):
        return (text + "\0").encode("utf-16le")

    def block(key, value=b"", children=(), text=True):
        data = align(bytes(6) + wide(key)) + value
        for child in children:
            data = align(data) + child
        length = len(value) // 2 if text else len(value)
        return struct.pack("<HHH", len(data), length, text) + data[6:]

    fields = {
        "CompanyName": AUTHOR, "Comments": EMAIL,
        "FileDescription": "Family Atlas CLI", "FileVersion": version,
        "InternalName": "atlas", "OriginalFilename": "atlas.exe",
        "LegalCopyright": f"Copyright (C) 2026 {AUTHOR} <{EMAIL}>. All rights reserved.",
        "ProductName": "Family Atlas", "ProductVersion": version,
    }
    table = block("040904e4", children=[block(k, wide(v)) for k, v in fields.items()])
    translation = block("Translation", struct.pack("<HH", 0x409, 1252), text=False)
    info = block("VS_VERSION_INFO", fixed, [
        block("StringFileInfo", children=[table]),
        block("VarFileInfo", children=[translation]),
    ], text=False)

    kernel = ct.WinDLL("kernel32", use_last_error=True)
    begin = kernel.BeginUpdateResourceW
    begin.argtypes, begin.restype = [ct.c_wchar_p, ct.c_int], ct.c_void_p
    update = kernel.UpdateResourceW
    update.argtypes = [ct.c_void_p, ct.c_void_p, ct.c_void_p, ct.c_ushort,
                       ct.c_void_p, ct.c_uint32]
    end = kernel.EndUpdateResourceW
    end.argtypes = [ct.c_void_p, ct.c_int]
    handle = begin(str(executable), False)
    if not handle:
        raise ct.WinError(ct.get_last_error())
    if not update(handle, 16, 1, 0x409, info, len(info)):  # RT_VERSION
        error = ct.get_last_error()
        end(handle, True)
        raise ct.WinError(error)
    if not end(handle, False):
        raise ct.WinError(ct.get_last_error())

def package(release, wix, output):
    if not (release / "family_atlas.exe").exists():
        raise ValueError(f"No Windows executable in {release}")
    project = Path(__file__).resolve().parents[1]
    dart = shutil.which("dart")
    if not dart:
        raise ValueError("Dart SDK is required to build the local Atlas CLI")
    cli_build = project / "build" / "agent-cli"
    subprocess.run([dart, "build", "cli", "--target", "bin/atlas.dart",
                    "--output", str(cli_build)], cwd=project, check=True)
    stamp_cli(cli_build / "bundle" / "bin" / "atlas.exe")
    shutil.copytree(cli_build / "bundle", release / "agent", dirs_exist_ok=True)
    shutil.copy2(project / "NOTICE", release / "NOTICE")
    root = ET.Element("{%s}Wix" % NAMESPACE)
    product = element(root, "Product", Id="*", Name="Rodinný atlas", Language="1029", Codepage="1250",
                      Manufacturer="jiriproucil", Version=read_version(), UpgradeCode=str(FAMILY_GUID))
    element(product, "Package", InstallerVersion="500", SummaryCodepage="1250", Compressed="yes", InstallScope="perUser", Platform="x64")
    element(product, "Property", Id="ARPCONTACT", Value="j.proucil@gmail.com")
    element(product, "MajorUpgrade", DowngradeErrorMessage="A newer Family Atlas is already installed.")
    element(product, "MediaTemplate", EmbedCab="yes", CompressionLevel="high")
    root_dir = element(product, "Directory", Id="TARGETDIR", Name="SourceDir")
    local = element(root_dir, "Directory", Id="LocalAppDataFolder")
    app = element(local, "Directory", Id="INSTALLDIR", Name="Family Atlas")
    menu = element(root_dir, "Directory", Id="ProgramMenuFolder")
    feature = element(product, "Feature", Id="Atlas", Title="Family Atlas", Level="1")
    directories = {Path("."): app}
    for entry in windows_payload(release):
        rel = entry.relative_to(release)
        if entry.is_dir():
            directories[rel] = element(directories[rel.parent], "Directory", Id=identifier("d",rel.as_posix()), Name=entry.name)
            continue
        component_id = identifier("c",rel.as_posix())
        component = element(directories[rel.parent], "Component", Id=component_id, Guid=str(uuid.uuid5(FAMILY_GUID, rel.as_posix().lower())), Win64="yes")
        element(component, "File", Id=identifier("f",rel.as_posix()), Source=str(entry), KeyPath="yes")
        element(feature, "ComponentRef", Id=component_id)
    shortcut = element(menu, "Component", Id="MenuShortcut", Guid=str(uuid.uuid5(FAMILY_GUID, "menu")), Win64="yes")
    element(shortcut, "Shortcut", Id="AtlasLink", Name="Rodinný atlas", Target="[INSTALLDIR]family_atlas.exe", WorkingDirectory="INSTALLDIR")
    element(shortcut,"RegistryValue",Root="HKCU",Key="Software\\Family Atlas\\Installer",Name="Menu",Type="integer",Value="1",KeyPath="yes")
    element(feature, "ComponentRef", Id="MenuShortcut")
    with tempfile.TemporaryDirectory(prefix="atlas-msi-") as work:
        source=Path(work)/"atlas.wxs"
        ET.ElementTree(root).write(source,encoding="utf-8",xml_declaration=True)
        subprocess.run([wix/"candle.exe","-nologo","-arch","x64",str(source)],cwd=work,check=True)
        output.parent.mkdir(parents=True,exist_ok=True)
        subprocess.run([wix/"light.exe","-nologo","-sval","-spdb","-o",str(output),str(Path(work)/"atlas.wixobj")],cwd=work,check=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    for name in ("release","wix","output"): parser.add_argument(name,type=Path)
    args=parser.parse_args()
    package(args.release.resolve(),args.wix.resolve(),args.output.resolve())


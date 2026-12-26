"""Build a per-user Windows Installer package from a Flutter release directory using WiX 3."""
import argparse
import hashlib
import shutil
import subprocess
import tempfile
import uuid
from pathlib import Path
from xml.etree import ElementTree as ET

NAMESPACE = "http://schemas.microsoft.com/wix/2006/wi"
FAMILY_GUID = uuid.UUID("61de58cb-ee18-40c8-85df-47b093af06d6")
ET.register_namespace("", NAMESPACE)

def element(parent, tag, **attrs):
    return ET.SubElement(parent, "{%s}%s" % (NAMESPACE, tag), attrs)

def identifier(prefix, relative):
    return prefix + hashlib.sha256(relative.lower().encode()).hexdigest()[:26]

def read_version():
    pubspec = Path(__file__).resolve().parents[1] / "pubspec.yaml"
    if pubspec.exists():
        for line in pubspec.read_text(encoding="utf-8").splitlines():
            if line.startswith("version:"):
                return line.split(":", 1)[1].strip().split("+", 1)[0]
    raise ValueError(f"No version found in {pubspec}")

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
    for entry in sorted(release.rglob("*"), key=lambda p: p.parts):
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


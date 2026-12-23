"""Copies the addon's shipped files into a WoW Forever AddOns folder.

Usage: python -I tools/install.py ["D:\\WoW\\World of Warcraft\\_forever_\\Interface\\AddOns"]
Without a path it uses the Forever install recorded by the Battle.net installer in the registry.
Only files the TOC lists, plus the TOC, README and LICENSE, are copied; nothing is deleted.
"""
import os
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
NAME = "FSRTimer"


def forever_addons_dir():
    try:
        import winreg
        key = winreg.OpenKey(winreg.HKEY_LOCAL_MACHINE,
                             r"SOFTWARE\WOW6432Node\Blizzard Entertainment\World of Warcraft")
        install = winreg.QueryValueEx(key, "InstallPath")[0]
    except OSError:
        return None
    if "_forever_" not in install:
        return None
    return os.path.join(install, "Interface", "AddOns")


def shipped_files():
    toc = f"{NAME}.toc"
    files = [toc, "README.md", "LICENSE"]
    with open(os.path.join(ROOT, toc), encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line and not line.startswith("#"):
                files.append(line.replace("\\", os.sep))
    return files


def main(argv):
    addons = argv[1] if len(argv) > 1 else forever_addons_dir()
    if not addons or not os.path.isdir(addons):
        print("Could not find the Forever AddOns folder; pass it as an argument.")
        return 2
    dest = os.path.join(addons, NAME)
    for rel in shipped_files():
        target = os.path.join(dest, rel)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        shutil.copy2(os.path.join(ROOT, rel), target)
        print("copied", rel)
    print("installed to", dest)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

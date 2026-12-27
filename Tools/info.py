#!/usr/bin/env python3
import plistlib
import sys
from pathlib import Path
mode, exe, name, destination = sys.argv[1:]
ime = mode == "IME"
bundle = "dev.lilt.inputmethod.English" if ime else "dev.lilt.EnglishPreview.v04"
data = dict(CFBundleDevelopmentRegion="en", CFBundleDisplayName=name, CFBundleExecutable=exe,
            CFBundleIdentifier=bundle, CFBundleName=name,
            CFBundleInfoDictionaryVersion="6.0", CFBundlePackageType="APPL",
            CFBundleShortVersionString="0.4.0", CFBundleVersion="4",
            CFBundleIconFile="Lilt.icns", NSPrincipalClass="NSApplication",
            LSMinimumSystemVersion="14.0", NSHighResolutionCapable=True,
            NSHumanReadableCopyright="Lilt English · 2026", NSAutomaticTerminationSupported=False)
if ime:
    data.update(LSUIElement=True, InputMethodConnectionName=bundle+"_Connection",
                InputMethodServerControllerClass="LiltInputController",
                TISInputSourceID=bundle, TISIntendedLanguage="en",
                tsInputMethodCharacterRepertoireKey=["Latn"], tsInputMethodIconFileKey="LiltTemplate.png")
Path(destination).write_bytes(plistlib.dumps(data))

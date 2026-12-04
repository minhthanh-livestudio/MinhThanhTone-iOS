"""Structural & static verification for MinhThanhTone iOS project."""

from pathlib import Path
import plistlib
import re
import sys
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent


def strip_swift_strings_and_comments(src: str) -> str:
    # Single-pass lexer so // inside "https://..." is NOT treated as a comment!
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        nxt = src[i + 1] if i + 1 < n else ""
        if ch == "/" and nxt == "/":
            i += 2
            while i < n and src[i] != "\n":
                i += 1
        elif ch == "/" and nxt == "*":
            i += 2
            depth = 1
            while i < n and depth > 0:
                if i + 1 < n and src[i] == "/" and src[i + 1] == "*":
                    depth += 1
                    i += 2
                elif i + 1 < n and src[i] == "*" and src[i + 1] == "/":
                    depth -= 1
                    i += 2
                else:
                    i += 1
        elif ch == '"':
            i += 1
            while i < n:
                if src[i] == "\\":
                    i += 2
                    continue
                if src[i] == '"':
                    i += 1
                    break
                i += 1
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def check_balanced_delimiters(path: Path, text: str) -> None:
    cleaned = strip_swift_strings_and_comments(text)
    pairs = {"{": "}", "(": ")", "[": "]"}
    closing = {v: k for k, v in pairs.items()}
    stack: list[str] = []
    for ch in cleaned:
        if ch in pairs:
            stack.append(ch)
        elif ch in closing:
            if not stack or stack[-1] != closing[ch]:
                raise AssertionError(f"Unbalanced '{ch}' in {path}")
            stack.pop()
    if stack:
        raise AssertionError(f"Unclosed {stack} in {path}")


def main() -> None:
    # 1. Info.plist
    plist_path = ROOT / "MinhThanhTone" / "Info.plist"
    assert plist_path.is_file(), "Missing Info.plist"
    with plist_path.open("rb") as f:
        plist = plistlib.load(f)
    assert plist.get("CFBundleDisplayName") == "MT Karaoke Tone", "Unexpected CFBundleDisplayName"
    assert plist.get("UIBackgroundModes") == ["audio"], "UIBackgroundModes must be ['audio']"
    assert "UILaunchScreen" in plist, "Missing UILaunchScreen"
    print("OK: Info.plist valid")

    # 2. AppIcon.png (1024x1024 RGB opaque)
    icon_path = ROOT / "MinhThanhTone" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon.png"
    assert icon_path.is_file(), "Missing AppIcon.png"
    with Image.open(icon_path) as im:
        assert im.size == (1024, 1024), f"AppIcon size must be 1024x1024, got {im.size}"
        assert im.mode == "RGB", f"AppIcon mode must be RGB (no alpha), got {im.mode}"
    print("OK: AppIcon.png valid (1024x1024, RGB)")

    # 3. project.yml & GitHub Actions workflow
    proj_yml = ROOT / "project.yml"
    wf_yml = ROOT / ".github" / "workflows" / "build-ipa.yml"
    assert proj_yml.is_file(), "Missing project.yml"
    assert wf_yml.is_file(), "Missing .github/workflows/build-ipa.yml"
    proj_txt = proj_yml.read_text(encoding="utf-8")
    wf_txt = wf_yml.read_text(encoding="utf-8")
    assert "name: MinhThanhTone" in proj_txt
    assert "-scheme MinhThanhTone" in wf_txt
    assert "MinhThanhTone_unsigned.ipa" in wf_txt
    print("OK: project.yml & build-ipa.yml valid")

    # 4. PitchEngine.js CSP/TrustedTypes guardrails
    js_path = ROOT / "MinhThanhTone" / "Resources" / "PitchEngine.js"
    assert js_path.is_file(), "Missing PitchEngine.js"
    js_txt = js_path.read_text(encoding="utf-8")
    for forbidden in ("innerHTML", "eval(", "new Function("):
        assert forbidden not in js_txt, f"Forbidden CSP pattern '{forbidden}' found in PitchEngine.js"
    print("OK: PitchEngine.js CSP/TrustedTypes clean")

    # 5. Swift files checks (balance, no .allowBluetooth on .playback, no iOS 17-only symbols)
    swift_files = sorted((ROOT / "MinhThanhTone").rglob("*.swift"))
    assert len(swift_files) >= 9, f"Expected >= 9 Swift files, found {len(swift_files)}"
    for sf in swift_files:
        txt = sf.read_text(encoding="utf-8")
        assert txt.strip(), f"Empty Swift file: {sf}"
        check_balanced_delimiters(sf, txt)
        assert ".allowBluetooth" not in txt, f"Forbidden .allowBluetooth option in {sf}"
        assert "@Observable" not in txt, f"iOS 17-only @Observable in {sf}"
        assert "onChange(of:" not in txt, f"Check onChange iOS 16 compatibility in {sf}"
    print(f"OK: {len(swift_files)} Swift files balanced & iOS 16 compatible")

    print("ALL BUNDLE CHECKS PASSED")


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        sys.exit(1)

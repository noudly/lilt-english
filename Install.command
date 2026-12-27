#!/bin/bash
# Optional, per-user installation. Never replace an existing input method.
set -eu
cd "$(dirname "$0")"
src="$PWD/dist/Lilt English.app"
dest="$HOME/Library/Input Methods/Lilt English.app"
if [ ! -d "$src" ]; then
    printf '%s\n' "Run build.command first. 请先运行 build.command。"
    exit 1
fi
if [ -e "$dest" ] || [ -L "$dest" ]; then
    printf '%s\n' "An existing copy was left unchanged. 已有同名输入法，未覆盖。" "$dest"
    exit 1
fi
/usr/bin/codesign --verify --deep --strict "$src"
test "$(/usr/bin/plutil -extract CFBundleIdentifier raw "$src/Contents/Info.plist")" = "dev.lilt.inputmethod.English"
mkdir -p "$HOME/Library/Input Methods"
mkdir "$dest"
/usr/bin/ditto "$src" "$dest"
/usr/bin/codesign --verify --deep --strict "$dest"
printf '%s\n' "Copied to $dest" "请在系统设置 → 键盘 → 文字输入 → 编辑 → ＋ 中添加 Lilt English。" "如果列表里还没有，请保存工作并注销后重新登录。此脚本不会切换输入法。" "System Settings → Keyboard → Text Input → Edit → + → Lilt English." "If the new source is missing, log out and back in after saving your work."

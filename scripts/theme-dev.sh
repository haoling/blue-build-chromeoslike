#!/usr/bin/env bash
# 段階1(VM 内でユーザー設定として見た目を作り込む)用のヘルパー。
# VM の中で、普段のユーザーで実行する。sudo は使わない(全部 ~/.local に入れる)。
#
#   ./scripts/theme-dev.sh deps     ChromeOS-kde と Tela アイコンを ~/.local に入れる
#   ./scripts/theme-dev.sh fix      ChromeOS-kde の直し(ログアウト画面の文字色、メニューの半透明)。deps でも実行される
#   ./scripts/theme-dev.sh link     リポジトリのグローバルテーマ(ライト・ダーク)を ~/.local にリンクする
#   ./scripts/theme-dev.sh apply [dark]  グローバルテーマを適用し、パネル配置もリセットする(省略時はライト)
#   ./scripts/theme-dev.sh auto     ライト/ダークの自動切り替えをこのテーマの組み合わせにする
#   ./scripts/theme-dev.sh dump     今のパネル配置を JS で標準出力に出す
#   ./scripts/theme-dev.sh export   作り込んだ結果を ~/chromeoslike-export-日時.tar.gz にまとめる
#   ./scripts/theme-dev.sh unlink   link を外す
set -euo pipefail

REPO_DIR=$(cd "$(dirname "$0")/.." && pwd)
THEME_ID=jp.fei-yen.chromeoslike
THEME_ID_DARK=jp.fei-yen.chromeoslike-dark
LNF_SRC="$REPO_DIR/files/system/usr/share/plasma/look-and-feel"
LNF_DST="$HOME/.local/share/plasma/look-and-feel"
XDG_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"

# 素材のバージョン(2026-12-06 時点の master の先頭。上げるときはここを書き換える)
CHROMEOS_KDE_REV=f3c111ad412ecd81aecb3592cee2f9c1bf67cc86   # 2025-10-26
TELA_REV=a1fffc5bfab716bd022dd228ee96fe3965cdb33d           # 2026-08-10

die() { echo "エラー: $*" >&2; exit 1; }

fetch() { # fetch <owner/repo> <rev> <展開先>
  local repo=$1 rev=$2 dest=$3
  rm -rf "$dest"; mkdir -p "$dest"
  curl -fsSL "https://github.com/$repo/archive/$rev.tar.gz" | tar -xz -C "$dest" --strip-components=1
}

cmd_deps() {
  local work; work=$(mktemp -d); trap 'rm -rf "$work"' RETURN

  echo "== ChromeOS-kde ($CHROMEOS_KDE_REV) =="
  fetch vinceliuice/ChromeOS-kde "$CHROMEOS_KDE_REV" "$work/chromeos-kde"
  # upstream の install.sh は layout-templates の置き場所を作らないので先に作る
  mkdir -p "$HOME/.local/share/plasma/layout-templates"
  (cd "$work/chromeos-kde" && ./install.sh)
  # 使わないものは消す: upstream のグローバルテーマ(名前が「ChromeOS」)、壁紙、パネルのテンプレート、Kvantum
  rm -rf "$LNF_DST"/com.github.vinceliuice.ChromeOS* \
         "$HOME"/.local/share/wallpapers/ChromeOS* \
         "$HOME"/.local/share/plasma/layout-templates/org.github.desktop.ChromeOSPanel \
         "${XDG_CONFIG}"/Kvantum/ChromeOS*

  fix_complementary
  make_opaque

  echo "== Tela アイコン ($TELA_REV) =="
  fetch vinceliuice/Tela-icon-theme "$TELA_REV" "$work/tela"
  (cd "$work/tela" && ./install.sh)   # 標準色。~/.local/share/icons/Tela{,-light,-dark}

  echo
  echo "入ったもの:"
  ls -d "$HOME"/.local/share/plasma/desktoptheme/ChromeOS* \
        "$HOME"/.local/share/aurorae/themes/ChromeOS* \
        "$HOME"/.local/share/color-schemes/ChromeOS* \
        "$HOME"/.local/share/icons/Tela* 2>/dev/null || true
}

# ChromeOS-kde のライト版は [Colors:Complementary](ログアウト画面など、暗い背景に重ねる部分の色)が
# 「白背景・濃い灰色の文字」になっていて、ログアウト画面の文字が暗い背景に沈んで読めない。
# Breeze と同じく「暗い背景・白い文字」に差し替える(アクセント色は ChromeOS-kde の青のまま)。
COMPLEMENTARY='[Colors:Complementary]
BackgroundAlternate=27,30,32
BackgroundNormal=42,46,50
DecorationFocus=66,133,244
DecorationHover=66,133,244
ForegroundActive=66,133,244
ForegroundInactive=161,169,177
ForegroundLink=138,180,248
ForegroundNegative=218,68,83
ForegroundNeutral=246,116,0
ForegroundNormal=252,252,252
ForegroundPositive=39,174,96
ForegroundVisited=155,89,182'

fix_complementary() {
  local f
  for f in "$HOME/.local/share/color-schemes/ChromeOSLight.colors" \
           "$HOME/.local/share/plasma/desktoptheme/ChromeOS-light/colors"; do
    [[ -f "$f" ]] || continue
    COMPLEMENTARY="$COMPLEMENTARY" python3 - "$f" <<'PY'
import os, re, sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
new = os.environ["COMPLEMENTARY"].strip() + "\n"
pat = re.compile(r"^\[Colors:Complementary\]\n(?:(?!\[).*\n?)*", re.M)
text = pat.sub(lambda m: new + "\n", text, count=1) if pat.search(text) else text.rstrip("\n") + "\n\n" + new
open(path, "w", encoding="utf-8").write(text)
PY
    echo "Complementary の色を直しました: $f"
  done
  # Plasma のテーマのキャッシュを消す(次のログインで作り直される)
  rm -f "$HOME"/.cache/plasma_theme_ChromeOS*.kcache "$HOME"/.cache/plasma-svgelements-ChromeOS* 2>/dev/null || true
}

# ChromeOS-kde のメニューやポップアップ(dialogs/background、tooltip)は背景が 75〜80% の半透明。
# 後ろが透けて読みにくいので、背景の塗り(id="center" と同じ色の部分)を不透明にする。
make_opaque() {
  local t files=()
  for t in ChromeOS ChromeOS-light; do
    local d="$HOME/.local/share/plasma/desktoptheme/$t"
    [[ -d "$d" ]] || continue
    while IFS= read -r -d '' f; do files+=("$f"); done < <(find "$d" \( -path '*dialogs/background.svgz' -o -path '*widgets/tooltip.svg' \) -print0)
  done
  [[ ${#files[@]} -gt 0 ]] || return 0
  python3 -I - "${files[@]}" <<'PY'
import gzip, re, sys
def fix(path):
    gz = path.endswith(".svgz")
    raw = gzip.open(path).read() if gz else open(path, "rb").read()
    d = raw.decode("utf-8")
    m = re.search(r'<(?:rect|path)\b[^>]*\bid="center"[^>]*>', d)
    if not m:
        return 0
    fm = re.search(r'fill:(#[0-9a-fA-F]{6})', m.group(0))
    if not fm:
        return 0
    fill = fm.group(1).lower()
    n = 0
    def rep(t):
        nonlocal n
        tag = t.group(0)
        if ("fill:" + fill) not in tag.lower():
            return tag
        new = re.sub(r'(?<![-\w])opacity:0?\.\d+', 'opacity:1', tag)
        if new != tag:
            n += 1
        return new
    d2 = re.sub(r'<(?:rect|path)\b[^>]*>', rep, d)
    if n:
        data = d2.encode("utf-8")
        if gz:
            with gzip.open(path, "wb") as f: f.write(data)
        else:
            open(path, "wb").write(data)
    return n
for p in sys.argv[1:]:
    n = fix(p)
    if n:
        print("  不透明にしました:", p, f"({n}か所)")
PY
  echo "メニューとツールチップの背景を不透明にしました"
}

cmd_link() {
  local id
  mkdir -p "$LNF_DST"
  for id in "$THEME_ID" "$THEME_ID_DARK"; do
    [[ -d "$LNF_SRC/$id" ]] || die "$LNF_SRC/$id がありません"
    if [[ -e "$LNF_DST/$id" && ! -L "$LNF_DST/$id" ]]; then
      die "$LNF_DST/$id がリンクではない実体として存在します。中身を確認してから消してください"
    fi
    ln -sfn "$LNF_SRC/$id" "$LNF_DST/$id"
    echo "リンクしました: $LNF_DST/$id -> $LNF_SRC/$id"
  done
  echo "(イメージ側の /usr/share/plasma/look-and-feel/ にある同じ ID より、こちらが優先される)"
}

cmd_unlink() {
  local id
  for id in "$THEME_ID" "$THEME_ID_DARK"; do
    [[ -L "$LNF_DST/$id" ]] && rm "$LNF_DST/$id" && echo "外しました: $LNF_DST/$id"
  done
  return 0
}

cmd_apply() {
  local id=$THEME_ID
  [[ "${1:-}" == dark ]] && id=$THEME_ID_DARK
  # -k: 自動切り替えの設定を勝手にオフにしない
  plasma-apply-lookandfeel --apply "$id" --resetLayout --keep-auto 2>/dev/null \
    || plasma-apply-lookandfeel --apply "$id" --resetLayout
}

cmd_auto() {
  local kw
  kw=$(command -v kwriteconfig6 || command -v kwriteconfig5) || die "kwriteconfig6 がありません"
  "$kw" --file kdeglobals --group KDE --key DefaultLightLookAndFeel "$THEME_ID"
  "$kw" --file kdeglobals --group KDE --key DefaultDarkLookAndFeel "$THEME_ID_DARK"
  "$kw" --file kdeglobals --group KDE --key AutomaticLookAndFeel true
  echo "自動切り替え: ライト=$THEME_ID / ダーク=$THEME_ID_DARK(反映はログインし直してから)"
}

cmd_dump() {
  # Plasma 6 の qdbus はディストリによって名前が違う。無ければ busctl + python3 で読む
  local q
  for q in qdbus-qt6 qdbus6 qdbus; do
    if command -v "$q" >/dev/null 2>&1; then
      "$q" org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.dumpCurrentLayoutJS
      return
    fi
  done
  busctl --user --json=short call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell dumpCurrentLayoutJS \
    | python3 -c 'import json,sys; d=json.load(sys.stdin)["data"][0]; sys.stdout.write(bytes(d).decode() if isinstance(d,list) else d)'
}

# kdeglobals などから、見た目に関係するグループだけ抜き出す(ファイル丸ごとはコピーしない)
extract_groups() { # extract_groups <file> <group>...
  local file=$1; shift
  [[ -f "$file" ]] || return 0
  python3 - "$file" "$@" <<'PY'
import sys
path, groups = sys.argv[1], set(sys.argv[2:])
cur, out = None, []
for line in open(path, encoding="utf-8", errors="replace"):
    s = line.rstrip("\n")
    if s.startswith("["):
        cur = s
        if cur in groups:
            if out:
                out.append("")
            out.append(s)
        continue
    if cur in groups and s.strip():
        out.append(s)
print("\n".join(out).strip())
PY
}

cmd_export() {
  local stamp out work
  stamp=$(date +%Y%m%d-%H%M)
  out="$HOME/chromeoslike-export-$stamp.tar.gz"
  work=$(mktemp -d); trap 'rm -rf "$work"' RETURN
  local d="$work/chromeoslike-export-$stamp"; mkdir -p "$d"

  cmd_dump > "$d/layout-dump.js"

  {
    echo "# kdeglobals"
    extract_groups "$XDG_CONFIG/kdeglobals" "[General]" "[KDE]" "[Icons]" "[WM]"
    echo; echo "# plasmarc"
    extract_groups "$XDG_CONFIG/plasmarc" "[Theme]"
    echo; echo "# kcminputrc"
    extract_groups "$XDG_CONFIG/kcminputrc" "[Mouse]"
    echo; echo "# kwinrc"
    extract_groups "$XDG_CONFIG/kwinrc" "[org.kde.kdecoration2]" "[TabBox]" "[Windows]"
    echo; echo "# ksplashrc"
    extract_groups "$XDG_CONFIG/ksplashrc" "[KSplash]"
    # グローバルテーマが入れた値は ~/.config/kdedefaults/ 側に書かれる(ユーザー設定と同じ値なら上には出ない)
    echo; echo "# kdedefaults/kdeglobals"
    extract_groups "$XDG_CONFIG/kdedefaults/kdeglobals" "[General]" "[KDE]" "[Icons]" "[WM]"
    echo; echo "# kdedefaults/plasmarc"
    extract_groups "$XDG_CONFIG/kdedefaults/plasmarc" "[Theme]"
    echo; echo "# kdedefaults/kwinrc"
    extract_groups "$XDG_CONFIG/kdedefaults/kwinrc" "[org.kde.kdecoration2]"
  } > "$d/appearance.ini"

  {
    echo "date: $(date -Iseconds)"
    echo "plasmashell: $(plasmashell --version 2>/dev/null || echo '?')"
    rpm-ostree status --booted 2>/dev/null | sed -n '1,4p' || true
    echo; echo "fonts:"
    fc-match -f '  sans:ja  -> %{family[0]}\n' 'sans-serif:lang=ja' 2>/dev/null || true
    fc-list : family 2>/dev/null | grep -iE 'roboto|noto sans cjk' | sort -u | sed 's/^/  /' || true
  } > "$d/env.txt"

  # ホームディレクトリのパス(ユーザー名)が入っていたら置き換える
  sed -i "s#$HOME#~#g" "$d"/*

  tar -czf "$out" -C "$work" "$(basename "$d")"
  echo "書き出しました: $out"
  echo "中身(送る前に目を通してください):"
  tar -tzf "$out"
}

case "${1:-}" in
  deps)   cmd_deps ;;
  fix|fix-colors) fix_complementary; make_opaque ;;
  link)   cmd_link ;;
  unlink) cmd_unlink ;;
  apply)  cmd_apply "${2:-}" ;;
  auto)   cmd_auto ;;
  dump)   cmd_dump ;;
  export) cmd_export ;;
  *) sed -n '2,13p' "$0"; exit 1 ;;
esac

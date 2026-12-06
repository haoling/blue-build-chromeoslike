#!/usr/bin/env bash
# ChromeOS 風の見た目に必要な素材を入れて、新規ユーザーのデフォルトにするスクリプト。
#
# イメージのビルド時(BlueBuild の script モジュール)は引数なしで呼ばれ、全部やる:
#   chromeoslike-theme.sh            = assets + defaults + favorites + prune(/usr/share と /etc/xdg が対象)
#
# VM で試すとき(docs/theme-image.md)や段階1のヘルパー(scripts/theme-dev.sh)からは個別に呼ぶ:
#   chromeoslike-theme.sh assets [PREFIX]   素材を PREFIX(既定 /usr/share)に入れて、色と不透明の直しをする
#   chromeoslike-theme.sh fix [PREFIX]      直しだけやる(入れ済みの素材に対して)
#   chromeoslike-theme.sh defaults [--no-etc]  グローバルテーマを新規ユーザーのデフォルトにする
#   chromeoslike-theme.sh favorites         ランチャー(Kickoff)のお気に入りの初期値を Chrome 先頭にする
#   chromeoslike-theme.sh prune             使わないグローバルテーマを消す
#   chromeoslike-theme.sh check [PREFIX]    入ったかどうかを一覧する
set -euo pipefail

# 素材のバージョン(コミットで固定。上げるときはここを書き換える)
CHROMEOS_KDE_REV=f3c111ad412ecd81aecb3592cee2f9c1bf67cc86   # vinceliuice/ChromeOS-kde 2025-10-26(GPL-3.0)
TELA_REV=a1fffc5bfab716bd022dd228ee96fe3965cdb33d           # vinceliuice/Tela-icon-theme 2026-08-10(GPL-3.0)

THEME_ID=jp.fei-yen.chromeoslike
THEME_ID_DARK=jp.fei-yen.chromeoslike-dark

# 消すグローバルテーマ(Breeze = org.kde.breeze.desktop はフォールバック先なので残す)
PRUNE_LNF=(
  org.kde.breezedark.desktop
  org.kde.breezetwilight.desktop
  org.fedoraproject.fedora.desktop
  org.fedoraproject.fedoralight.desktop
  org.fedoraproject.fedoradark.desktop
)

# ランチャー(Kickoff)のお気に入りの初期値。上から順に並ぶ。
# ブラウザは preferred://browser(既定のブラウザ = 今は Firefox)ではなく Chrome を名指しする。
FAVORITES=(
  com.google.Chrome.desktop
  com.parsecgaming.parsec.desktop
  io.github.nozwock.Packet.desktop
  org.kde.dolphin.desktop
  systemsettings.desktop
)

die() { echo "エラー: $*" >&2; exit 1; }

fetch() { # fetch <owner/repo> <rev> <展開先>
  local repo=$1 rev=$2 dest=$3
  mkdir -p "$dest"
  echo "取得: https://github.com/$repo/archive/$rev.tar.gz"
  curl -fsSL --retry 3 "https://github.com/$repo/archive/$rev.tar.gz" | tar -xz -C "$dest" --strip-components=1
}

# ---------------------------------------------------------------- assets
cmd_assets() {
  local prefix=${1:-/usr/share} work
  work=$(mktemp -d)
  # shellcheck disable=SC2064
  trap "rm -rf '$work'" RETURN

  echo "== ChromeOS-kde ($CHROMEOS_KDE_REV) -> $prefix =="
  fetch vinceliuice/ChromeOS-kde "$CHROMEOS_KDE_REV" "$work/chromeos-kde"
  local src="$work/chromeos-kde"
  # upstream の install.sh は使わず、要るものだけコピーする。
  # 入れないもの: upstream のグローバルテーマ(名前が「ChromeOS」)、壁紙、パネルのテンプレート、Kvantum、SDDM
  mkdir -p "$prefix/aurorae/themes" "$prefix/color-schemes" "$prefix/plasma/desktoptheme"
  local t
  for t in ChromeOS ChromeOS-dark ChromeOS-light; do
    rm -rf "${prefix:?}/aurorae/themes/$t"
    cp -r "$src/aurorae/$t" "$prefix/aurorae/themes/"
  done
  cp "$src"/color-schemes/ChromeOS{,Dark,Light}.colors "$prefix/color-schemes/"
  for t in ChromeOS ChromeOS-light; do
    rm -rf "${prefix:?}/plasma/desktoptheme/$t"
    cp -r "$src/plasma/desktoptheme/$t" "$prefix/plasma/desktoptheme/"
  done
  # upstream の install.sh と同じく、Plasma スタイルにも配色を入れる
  cp "$src/color-schemes/ChromeOSDark.colors"  "$prefix/plasma/desktoptheme/ChromeOS/colors"
  cp "$src/color-schemes/ChromeOSLight.colors" "$prefix/plasma/desktoptheme/ChromeOS-light/colors"
  mkdir -p "$prefix/licenses/ChromeOS-kde"
  cp "$src/LICENSE" "$prefix/licenses/ChromeOS-kde/LICENSE"

  cmd_fix "$prefix"

  echo "== Tela アイコン ($TELA_REV) -> $prefix/icons =="
  fetch vinceliuice/Tela-icon-theme "$TELA_REV" "$work/tela"
  mkdir -p "$prefix/icons"
  # 標準色の Tela / Tela-light / Tela-dark。install.sh の最後の gtk-update-icon-cache は
  # 無い環境だと失敗するので、終了コードではなく中身ができたかで判定する
  (cd "$work/tela" && ./install.sh -d "$prefix/icons" standard) || true
  for t in Tela Tela-light Tela-dark; do
    [[ -f "$prefix/icons/$t/index.theme" ]] || die "$prefix/icons/$t が入っていません"
  done
  mkdir -p "$prefix/licenses/Tela-icon-theme"
  cp "$work/tela/COPYING" "$prefix/licenses/Tela-icon-theme/COPYING" 2>/dev/null \
    || cp "$work/tela/LICENSE" "$prefix/licenses/Tela-icon-theme/LICENSE" 2>/dev/null || true

  cmd_check "$prefix"
}

# ---------------------------------------------------------------- fix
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
  local prefix=$1 f
  for f in "$prefix/color-schemes/ChromeOSLight.colors" \
           "$prefix/plasma/desktoptheme/ChromeOS-light/colors"; do
    [[ -f "$f" ]] || continue
    COMPLEMENTARY="$COMPLEMENTARY" python3 -I - "$f" <<'PY'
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
}

# ChromeOS-kde のメニューやポップアップ(dialogs/background、tooltip)は背景が 75〜80% の半透明。
# 後ろが透けて読みにくいので、背景の塗り(id="center" と同じ色の部分)を不透明にする。
make_opaque() {
  local prefix=$1 t files=()
  for t in ChromeOS ChromeOS-light; do
    local d="$prefix/plasma/desktoptheme/$t"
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

cmd_fix() {
  local prefix=${1:-/usr/share}
  fix_complementary "$prefix"
  make_opaque "$prefix"
}

# ---------------------------------------------------------------- defaults
# set_key <file> <section> <key> <value>: ini の該当セクションのキーだけ書き換える(他は触らない)
set_key() {
  local file=$1 sec=$2 key=$3 val=$4 tmp
  mkdir -p "$(dirname "$file")"
  [[ -f "$file" ]] || : > "$file"
  tmp=$(mktemp)
  awk -v sec="[$sec]" -v key="$key" -v val="$val" '
    function emit() { print key "=" val; done = 1 }
    function flush() { printf "%s", blanks; blanks = "" }
    /^[ \t]*$/ { blanks = blanks $0 "\n"; next }   # 空行はため込んで、セクション末尾に足すときはその前に出す
    /^\[/ {
      if (insec && !done) emit()
      flush()
      insec = ($0 == sec)
      print; next
    }
    insec && $0 ~ "^[ \t]*" key "[ \t]*=" { flush(); if (!done) emit(); next }
    { flush(); print }
    END {
      if (!done) {
        if (!insec) { if (NR > 0) print ""; print sec }
        emit()
      }
      flush()
    }
  ' "$file" > "$tmp"
  cat "$tmp" > "$file"; rm -f "$tmp"
}

# Plasma は初回ログイン時に kdeglobals の [KDE] を読んで、どのグローバルテーマを
# ~/.config/kdedefaults/ に展開するかを決める(plasma-workspace の startplasma.cpp)。
# AutomaticLookAndFeel=true のときは時間帯でライト/ダークのどちらかになる。
set_lnf_keys() {
  local f=$1
  set_key "$f" KDE LookAndFeelPackage "$THEME_ID"
  set_key "$f" KDE DefaultLightLookAndFeel "$THEME_ID"
  set_key "$f" KDE DefaultDarkLookAndFeel "$THEME_ID_DARK"
  set_key "$f" KDE AutomaticLookAndFeel true
  echo "デフォルトのグローバルテーマを設定しました: $f"
}

cmd_defaults() {
  local with_etc=1 f
  [[ "${1:-}" == --no-etc ]] && with_etc=0
  # Fedora の kde-settings は自分のプロファイル(下の xdg/)も XDG_CONFIG_DIRS に足している。
  # VM(2026-12-06)では /etc/xdg の方が前で、/etc/xdg/kdeglobals が勝つ。
  # 環境によって順番が逆になるという話もあるので、念のためプロファイル側にも同じキーを書く。
  for f in /usr/share/kde-settings/kde-profile/default/xdg/kdeglobals \
           /usr/share/kde-settings/kde-profile/default/share/xdg/kdeglobals; do
    [[ -f "$f" ]] && set_lnf_keys "$f"
  done
  if [[ $with_etc == 1 ]]; then
    set_lnf_keys /etc/xdg/kdeglobals
  else
    echo "(/etc/xdg/kdeglobals は触りませんでした)"
  fi
}

# ---------------------------------------------------------------- favorites
# Kickoff は初回表示のとき、kicker-extra-favoritesrc の [General] を読んでお気に入りを作る
# (plasma-workspace applets/kicker/kastatsfavoritesmodel.cpp の portOldFavorites)。
#   お気に入り = Prepend + (IgnoreDefaults=true なら無し、false ならウィジェットの既定値) + Append
# Fedora は自分のプロファイル側にこのファイルを置いていて、先頭が Firefox になる。
# /etc/xdg の方が優先される(theme-image.md の XDG_CONFIG_DIRS)ので、そこに 3つのキーを全部書く。
# Universal Blue の Aurora / Bazzite も同じファイルで同じことをしている。
# 一度お気に入りが作られたユーザーには効かない(新規ユーザーだけ)。
set_favorites_keys() {
  local f=$1 list
  list=$(IFS=';'; echo "${FAVORITES[*]}")
  set_key "$f" General Prepend "$list"
  set_key "$f" General Append ""
  set_key "$f" General IgnoreDefaults true
  echo "ランチャーのお気に入りの初期値を設定しました: $f"
}

cmd_favorites() {
  local f
  for f in /usr/share/kde-settings/kde-profile/default/xdg/kicker-extra-favoritesrc \
           /usr/share/kde-settings/kde-profile/default/share/xdg/kicker-extra-favoritesrc; do
    [[ -f "$f" ]] && set_favorites_keys "$f"
  done
  set_favorites_keys /etc/xdg/kicker-extra-favoritesrc
}

# ---------------------------------------------------------------- prune
cmd_prune() {
  local d=/usr/share/plasma/look-and-feel id
  for id in "${PRUNE_LNF[@]}"; do
    if [[ -e "$d/$id" ]]; then
      rm -rf "${d:?}/$id"
      echo "消しました: $d/$id"
    fi
  done
  [[ -d "$d/org.kde.breeze.desktop" ]] || echo "注意: $d/org.kde.breeze.desktop がありません(フォールバック先)" >&2
  echo "残ったグローバルテーマ:"; ls -1 "$d" | sed 's/^/  /'
}

# ---------------------------------------------------------------- check
cmd_check() {
  local prefix=${1:-/usr/share} p ok=1
  for p in aurorae/themes/ChromeOS aurorae/themes/ChromeOS-light aurorae/themes/ChromeOS-dark \
           color-schemes/ChromeOSLight.colors color-schemes/ChromeOSDark.colors \
           plasma/desktoptheme/ChromeOS plasma/desktoptheme/ChromeOS-light \
           icons/Tela icons/Tela-light icons/Tela-dark; do
    if [[ -e "$prefix/$p" ]]; then echo "  OK  $prefix/$p"; else echo "  なし $prefix/$p"; ok=0; fi
  done
  [[ $ok == 1 ]]
}

case "${1:-all}" in
  all)      cmd_assets /usr/share; cmd_defaults; cmd_favorites; cmd_prune ;;
  assets)   cmd_assets "${2:-/usr/share}" ;;
  fix)      cmd_fix "${2:-/usr/share}" ;;
  defaults) cmd_defaults "${2:-}" ;;
  favorites) cmd_favorites ;;
  prune)    cmd_prune ;;
  check)    cmd_check "${2:-/usr/share}" ;;
  *) sed -n '2,14p' "$0"; exit 1 ;;
esac

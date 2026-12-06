#!/usr/bin/env bash
# 使い心地の既定値(新規ユーザー向け)を /etc/xdg に書くスクリプト。
#
# イメージのビルド時(BlueBuild の script モジュール)は引数なしで呼ばれ、全部やる:
#   chromeoslike-desktop.sh            = browser + input + plymouth
#
# VM で試すとき(docs/input.md)は個別にも呼べる:
#   chromeoslike-desktop.sh browser    Chrome(Flatpak)を既定のブラウザにする
#   chromeoslike-desktop.sh input      KDE の仮想キーボードを Fcitx 5 にする
#   chromeoslike-desktop.sh plymouth   起動画面を「メーカーのロゴ + くるくる」だけにする(Fedora のロゴを消す)
#   chromeoslike-desktop.sh check      今の設定を表示する
#
# どれも「キーだけ書き換える」ので、ファイルにある他の設定は消さない。
# /etc/xdg はユーザーの ~/.config より弱いので、ユーザーが自分で変えたらそちらが勝つ。
set -euo pipefail

CHROME_DESKTOP=com.google.Chrome.desktop
# Chrome に開かせる種類。KDE の「既定のアプリ」で選ぶと http/https が書かれる(plasma-workspace
# kcms/componentchooser/components/componentchooserbrowser.cpp)。HTML ファイルも Chrome で開く
BROWSER_MIME=(
  x-scheme-handler/http
  x-scheme-handler/https
  text/html
  application/xhtml+xml
)
FCITX_DESKTOP=/usr/share/applications/org.fcitx.Fcitx5.desktop

# set_key <file> <section> <key> <value>: ini の該当セクションのキーだけ書き換える
# (chromeoslike-theme.sh と同じもの。スクリプトは1本ずつ実行されるので複製している)
set_key() {
  local file=$1 sec=$2 key=$3 val=$4 tmp
  mkdir -p "$(dirname "$file")"
  [[ -f "$file" ]] || : > "$file"
  tmp=$(mktemp)
  awk -v sec="[$sec]" -v key="$key" -v val="$val" '
    function emit() { print key "=" val; done = 1 }
    function flush() { printf "%s", blanks; blanks = "" }
    /^[ \t]*$/ { blanks = blanks $0 "\n"; next }
    /^\[/ {
      if (insec && !done) emit()
      flush()
      insec = ($0 == sec)
      print; next
    }
    insec && index($0, key "=") == 1 { flush(); if (!done) emit(); next }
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

# ---------------------------------------------------------------- browser
# 既定のアプリは XDG の mimeapps.list で決まる。探す順は
#   ~/.config → /etc/xdg → (Fedora の kde-profile)→ /usr/share/applications(kde-mimeapps.list など)
# なので /etc/xdg/mimeapps.list に書けば、Fedora / KDE の初期値(Firefox)より優先される。
cmd_browser() {
  local f=/etc/xdg/mimeapps.list m
  for m in "${BROWSER_MIME[@]}"; do
    set_key "$f" "Default Applications" "$m" "$CHROME_DESKTOP;"
  done
  # 古い KDE の仕組み(kdeglobals の BrowserApplication)を見るアプリ向けに、こちらにも書く
  set_key /etc/xdg/kdeglobals General BrowserApplication "$CHROME_DESKTOP"
  echo "既定のブラウザを Chrome にしました: $f, /etc/xdg/kdeglobals"
}

# ---------------------------------------------------------------- input
# KDE Wayland では、入力メソッドは KWin が起動する(システム設定 → キーボード → 仮想キーボード)。
# KWin は kwinrc の [Wayland] InputMethod に書かれた .desktop の Exec を起動する
# (kwin src/main_wayland.cpp の refreshSettings)。
cmd_input() {
  if [[ ! -f $FCITX_DESKTOP ]]; then
    echo "注意: $FCITX_DESKTOP がありません(fcitx5 が入っていない?)。設定だけ書きます" >&2
  fi
  set_key /etc/xdg/kwinrc Wayland InputMethod "$FCITX_DESKTOP"
  echo "仮想キーボードを Fcitx 5 にしました: /etc/xdg/kwinrc"
}

# ---------------------------------------------------------------- plymouth
# Fedora の起動画面は Plymouth の bgrt テーマ: 真ん中にパソコンのメーカーのロゴ(UEFI の BGRT)、
# その下にくるくる、一番下に Fedora のロゴ(spinner テーマの watermark.png)。
# bgrt をコピーして、画像の置き場所だけ自分のディレクトリに向けた chromeoslike テーマを作り、
# watermark.png を入れないことで Fedora のロゴだけ消す(two-step は watermark が無くても動く)。
# 起動画面は initramfs に入るので、レシピの initramfs モジュールで作り直す必要がある。
PLY_THEMES=/usr/share/plymouth/themes
cmd_plymouth() {
  local src=$PLY_THEMES/bgrt/bgrt.plymouth dst=$PLY_THEMES/chromeoslike imgdir
  [[ -f $src ]] || { echo "注意: $src がありません。起動画面はそのまま" >&2; return 0; }
  imgdir=$(sed -n 's/^ImageDir=//p' "$src" | head -1)
  [[ -d $imgdir ]] || imgdir=$PLY_THEMES/spinner
  rm -rf "$dst"; mkdir -p "$dst"
  cp -a "$imgdir"/*.png "$dst"/
  rm -f "$dst/watermark.png"
  sed -e 's/^Name=.*/Name=ChromeOS-like/' \
      -e 's/^Description=.*/Description=Firmware logo and spinner, without the distribution logo/' \
      -e "s#^ImageDir=.*#ImageDir=$dst#" \
      "$src" > "$dst/chromeoslike.plymouth"
  plymouth-set-default-theme chromeoslike
  echo "起動画面のテーマ: $(plymouth-set-default-theme)($dst)"
}

# ---------------------------------------------------------------- check
cmd_check() {
  local f
  for f in /etc/xdg/mimeapps.list /etc/xdg/kwinrc /etc/xdg/fcitx5/profile \
           /etc/environment.d/90-fcitx5.conf \
           /etc/skel/.var/app/com.google.Chrome/config/chrome-flags.conf \
           /usr/lib/plasmalogin/plasmalogin.conf.d/50-chromeoslike.conf; do
    echo "== $f"
    if [[ -f $f ]]; then sed 's/^/  /' "$f"; else echo "  (なし)"; fi
  done
  echo "== 起動画面のテーマ"
  echo "  $(plymouth-set-default-theme 2>&1)"
  echo "== /etc/xdg/kdeglobals の BrowserApplication"
  grep -n '^BrowserApplication' /etc/xdg/kdeglobals 2>/dev/null | sed 's/^/  /' || echo "  (なし)"
  echo "== パッケージ"
  rpm -q fcitx5 fcitx5-mozc fcitx5-gtk fcitx5-qt fcitx5-configtool kcm-fcitx5 fcitx5-autostart qt5-qtbase 2>&1 | sed 's/^/  /' || true
}

case "${1:-all}" in
  all)     cmd_browser; cmd_input; cmd_plymouth ;;
  browser) cmd_browser ;;
  input)   cmd_input ;;
  plymouth) cmd_plymouth ;;
  check)   cmd_check ;;
  *) sed -n '2,11p' "$0"; exit 1 ;;
esac

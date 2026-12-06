#!/usr/bin/env bash
# 使い心地の既定値(新規ユーザー向け)を /etc/xdg に書くスクリプト。
#
# イメージのビルド時(BlueBuild の script モジュール)は引数なしで呼ばれ、全部やる:
#   chromeoslike-desktop.sh            = browser + input
#
# VM で試すとき(docs/input.md)は個別にも呼べる:
#   chromeoslike-desktop.sh browser    Chrome(Flatpak)を既定のブラウザにする
#   chromeoslike-desktop.sh input      KDE の仮想キーボードを Fcitx 5 にする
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

# ---------------------------------------------------------------- check
cmd_check() {
  local f
  for f in /etc/xdg/mimeapps.list /etc/xdg/kwinrc /etc/xdg/fcitx5/profile \
           /etc/environment.d/90-fcitx5.conf \
           /etc/skel/.var/app/com.google.Chrome/config/chrome-flags.conf; do
    echo "== $f"
    if [[ -f $f ]]; then sed 's/^/  /' "$f"; else echo "  (なし)"; fi
  done
  echo "== /etc/xdg/kdeglobals の BrowserApplication"
  grep -n '^BrowserApplication' /etc/xdg/kdeglobals 2>/dev/null | sed 's/^/  /' || echo "  (なし)"
  echo "== パッケージ"
  rpm -q fcitx5 fcitx5-mozc fcitx5-gtk fcitx5-qt6 fcitx5-configtool kcm-fcitx5 fcitx5-autostart qt5-qtbase 2>&1 | sed 's/^/  /' || true
}

case "${1:-all}" in
  all)     cmd_browser; cmd_input ;;
  browser) cmd_browser ;;
  input)   cmd_input ;;
  check)   cmd_check ;;
  *) sed -n '2,11p' "$0"; exit 1 ;;
esac

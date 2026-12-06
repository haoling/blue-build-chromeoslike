# 日本語入力・既定のブラウザ・シャットダウン(使い心地の区切り)

ブランチ `claude/project-thread-enycps` で入れるもの。小さな改善をまとめて1つの PR にして、VM で1つずつ確かめてからマージする。

## 入れるもの

| 項目 | どこで | 中身 |
|---|---|---|
| Fcitx5 + Mozc | `recipes/recipe.yml`(dnf) | fcitx5 / fcitx5-mozc / fcitx5-gtk / fcitx5-qt / fcitx5-configtool / kcm-fcitx5。弱い依存は入れない。全部で 83個 197MiB(ダウンロード 64MiB)。fcitx5-mozc が libQt5Gui / libQt5Widgets を直接必要とし、qt5-qtbase-gui があると plasma-integration が plasma-integration-qt5 → kf5-* 一式を引くので、Qt5/KF5 は避けられない(VM で dnf --exclude して確認) |
| 仮想キーボード = Fcitx 5 | `files/scripts/chromeoslike-desktop.sh input` | `/etc/xdg/kwinrc` `[Wayland] InputMethod=/usr/share/applications/org.fcitx.Fcitx5.desktop` |
| 入力メソッドの初期値 | `files/system/etc/xdg/fcitx5/profile` | 日本語キーボード + Mozc(既定は Mozc) |
| XWayland アプリ用 | `files/system/etc/environment.d/90-fcitx5.conf` | `XMODIFIERS=@im=fcitx`(GTK_IM_MODULE / QT_IM_MODULE は設定しない) |
| Chrome の Wayland IME | `files/system/etc/skel/.var/app/com.google.Chrome/config/chrome-flags.conf` | `--enable-wayland-ime`(新規ユーザーだけ) |
| 既定のブラウザ = Chrome | `files/scripts/chromeoslike-desktop.sh browser` | `/etc/xdg/mimeapps.list` の http / https / text/html / xhtml と `/etc/xdg/kdeglobals` `[General] BrowserApplication` |
| Firefox を外す | `recipes/recipe.yml`(dnf remove) | firefox / firefox-langpacks(kinoite-main:45 に 161.0 が入っていた、VM で確認) |
| ログイン画面の壁紙 | `files/system/usr/lib/plasmalogin/plasmalogin.conf.d/50-chromeoslike.conf` | Plasma Login Manager(Fedora 44 から SDDM の代わり。QML テーマ不可)の壁紙を単色 48,52,56 に |
| 起動画面 | `chromeoslike-desktop.sh plymouth` + recipe の `initramfs` | bgrt をコピーして watermark.png(Fedora のロゴ)だけ外した `chromeoslike` テーマ。initramfs を作り直す |
| シャットダウン高速化(ユーザー側) | `files/system/etc/systemd/user.conf.d/10-fast-shutdown.conf` | `DefaultTimeoutStopSec=5s`(システム側は前から入っている) |

`NetworkManager-wait-online.service` の無効化とシステム側の `DefaultTimeoutStopSec=5s` は最初のレシピから入っている。

## 調べたこと(2026-12-06)

- Fcitx5 はレイヤリング(RPM)にした。Flatpak 版(org.fcitx.Fcitx5 + Addon.Mozc)もあるが、XWayland アプリ用のモジュール(fcitx5-gtk / fcitx5-qt)はどのみちホスト側に要り、設定画面もシステム設定に入らない
- KDE Wayland では「システム設定 → キーボード → 仮想キーボード」で Fcitx 5 を選ぶのが正式な起動方法。KWin は `kwinrc` の `[Wayland] InputMethod` の .desktop の Exec を起動する(kwin `src/main_wayland.cpp`)
- Fcitx 5 は `profile` を `~/.config/fcitx5` → `$XDG_CONFIG_DIRS/fcitx5`(= `/etc/xdg/fcitx5`)の順に探す(fcitx5 `standardpaths_p_unix.cpp`)。無いと既定のグループを作るが、Wayland ではキーボード配列を調べられず `us` になる(`instance.cpp` buildDefaultGroup)ので、jp を書いておく
- fcitx 公式 wiki: KDE Wayland では GTK_IM_MODULE / QT_IM_MODULE を設定しない、XMODIFIERS だけ設定する。Chromium は `--enable-wayland-ime`。KWin では text-input v3 に問題があるので v1(既定)推奨
- Plasma 6 の「既定のアプリ」はブラウザを `mimeapps.list` の `x-scheme-handler/http` と `https` で保存する(plasma-workspace `componentchooserbrowser.cpp`)。`/etc/xdg/mimeapps.list` は `/usr/share/applications/kde-mimeapps.list` より優先される

## 未確認

- Fedora 45 で `kcm-fcitx5` というパッケージ名で合っているか(VM で `dnf info` して確認する)
- Flatpak の Chrome が Wayland で動いているか(`chrome://gpu` の「Ozone platform」)
- 既存ユーザーには効かないもの: `chrome-flags.conf`(skel)、`fcitx5/profile`(ユーザーが一度設定を保存した後)

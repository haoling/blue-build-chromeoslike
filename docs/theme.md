# 段階1: VM の中でパネルとテーマを作り込む

VM(`A2` / `B2` のスナップショットの状態)の中で、**ユーザー設定として**見た目を作り込み、結果をグローバルテーマ `jp.fei-yen.chromeoslike` にまとめるまでの手順。
ここでは `/usr` も `/etc` も触らない。全部 `~/.local` と `~/.config` の中で完結するので、失敗してもユーザー設定を消せば戻る。

情報は 2026-12-06 時点で確認したもの。確認できていないところは「未確認」と書いてある。

- Fedora 45 の KDE は **Plasma 6.8**([Fedora Magazine](https://fedoramagazine.org/whats-new-in-fedora-kde-plasma-desktop-45/))
- 素材: [vinceliuice/ChromeOS-kde](https://github.com/vinceliuice/ChromeOS-kde)(GPL-3.0、最終更新 2025-10-26)、[Tela アイコン](https://github.com/vinceliuice/Tela-icon-theme)(GPL-3.0、最終更新 2026-08-10)
- 目標の見た目は、今使っている ChromeOS Flex の画面(2026-12-06 のスクショ)

## 目標の配置

```
[ランチャー] ……………… [Chrome][Parsec][起動中のアプリ](中央寄せ)……………… [トレイ][12月6日 9:15]
```

| 場所 | ChromeOS Flex | Plasma で使うもの |
|---|---|---|
| 左端 | ランチャー(丸ボタン → 左下に検索付きのアプリ一覧) | アプリケーションランチャー(Kickoff)をグリッド表示で。アイコンは Google のロゴにしない |
| 中央 | 固定アプリ + 起動中のアプリ | アイコンのみのタスクマネージャーを左右のパネルスペーサーで挟む。Chrome と Parsec を固定 |
| 右端 | IME(JA)・日付・時刻・Wi-Fi・電池 | システムトレイ + デジタル時計(日付を横に) |
| 全体 | 画面の端から端まで、浮いていない、明るい半透明 | 下パネル、幅いっぱい、フローティングなし、ChromeOS-kde のライト版 |

リポジトリの叩き台(`files/system/usr/share/plasma/look-and-feel/jp.fei-yen.chromeoslike/`)は、この配置を最初から作るようにしてある。

## 0. 準備

VM を `A2`(または `B2`)から起動してログインし、Konsole で:

```bash
plasmashell --version                 # 6.8.x のはず。6.8.1 以上だと手順4の「新しいグローバルテーマとして保存」のパネル関係のバグが直っている
fc-list : family | grep -iE 'roboto|noto sans cjk' | sort -u
fc-match 'sans-serif:lang=ja'         # Noto Sans CJK JP になっていれば日本語はOK
```

Roboto は、このブランチがマージされてイメージがビルドされるまでは入っていない(`google-roboto-fonts` をレシピに足した)。無くても手順1〜3は進められる。マージ後に `sudo bootc upgrade` → 再起動で入る。

リポジトリ(このテーマや手順のファイル一式)を VM の中にダウンロードする(= clone)。
Windows と VM の間ではコピペが効かないことがある(Guest Additions がイメージに入っているか未確認)ので、VM の中の Chrome で claude.ai やこのファイルを開いてコピペすると楽。
ターミナルは、左下のランチャーで「Konsole」を検索して開く。


```bash
cd ~
git clone -b claude/project-thread-6rxbpo https://github.com/haoling/blue-build-chromeoslike.git
cd blue-build-chromeoslike
```

`git` が無いと言われたら(kinoite-main に入っているかは未確認)、代わりに:

```bash
mkdir -p ~/blue-build-chromeoslike && cd ~/blue-build-chromeoslike
curl -fsSL https://github.com/haoling/blue-build-chromeoslike/archive/refs/heads/claude/project-thread-6rxbpo.tar.gz | tar -xz --strip-components=1
```

GitHub へのログインは要らない(public なので読むだけならトークン不要)。VM に GitHub のトークンを置かないでおく。

## 1. 素材を入れて、叩き台を当てる

```bash
./scripts/theme-dev.sh deps    # ChromeOS-kde と Tela を ~/.local に入れる(バージョンはスクリプト内で固定)
./scripts/theme-dev.sh link    # 自作テーマを ~/.local/share/plasma/look-and-feel/ にリンク
./scripts/theme-dev.sh apply   # 適用。パネルも叩き台の配置に作り直される
```

- `apply` は `plasma-apply-lookandfeel --apply jp.fei-yen.chromeoslike --resetLayout`。今のパネルは消えて叩き台の配置になる
- `link` はシンボリックリンクなので、リポジトリのファイルを書き換えて `apply` し直せばすぐ試せる
- ChromeOS-kde の `install.sh` は upstream のグローバルテーマ(「ChromeOS」という名前のもの)と壁紙も `~/.local` に入れる。VM で試す分には問題ないけど、**イメージには入れない**(名前の決まりと、壁紙の出どころが確認できていないため)
- ChromeOS-kde のライト版は、ログアウト画面など暗い背景に重ねる部分(Complementary)の文字が濃い灰色で読めない。`deps` の中で Breeze と同じ「暗い背景・白い文字」に直している(`./scripts/theme-dev.sh fix` で単独でも実行できる。メニューの半透明もここで直す)。イメージに入れるときも同じ直しが要る
- 叩き台の `contents/defaults` は Kvantum を使わない設定(`widgetStyle=Breeze`)。Kvantum を入れるかは未決なので、まず無しで見る

確認ポイント: 下に幅いっぱいのパネル、左にランチャー、中央に Chrome と Parsec、右にトレイと「12月6日 9:15」形式の時計。効いていない項目があったらメモしておく(Plasma 6.8 で全部効くかは未確認)。

📸 **`T1 叩き台適用 シェルフ+ChromeOS-kde`** — ここから GUI で調整していく

## 2. パネルを GUI で調整する

パネルを右クリック →「パネルを編集」で調整する。ChromeOS Flex と見比べながら:

- [ ] 高さ(ChromeOS は 1080p で 48px 前後に見える)
- [ ] フローティングしない、幅いっぱい、自動で隠さない
- [ ] ランチャー: アイコン(丸っぽいもの。Google のロゴは使わない)、グリッド表示、検索欄が上に来るか
  - 合わなければ「アプリケーションダッシュボード」(全画面)や「アプリケーションメニュー」(Kicker)に差し替えて比べる
- [ ] タスクマネージャー: Chrome と Parsec が固定されているか、起動中のアプリが中央に並ぶか、アイコンの間隔
- [ ] システムトレイ: 常に表示するアイコン(ネットワーク・音量・電池・入力メソッド)と、隠すもの
- [ ] 時計: 日付の位置と書式(`M月d日`)、24時間表示、秒なし

いい感じになったらシャットダウン。

📸 **`T2 パネル調整済み`**

## 3. 見た目を GUI で調整する

「システム設定」→「色とテーマ」/「テキストとフォント」で:

- [ ] カラースキーム: `ChromeOSLight` / `ChromeOS` / `ChromeOSDark` を比べる(スクショに合わせて叩き台は Light)
- [ ] Plasma スタイル: `ChromeOS-light` / `ChromeOS`
- [ ] ウィンドウの装飾: ChromeOS-kde の Aurorae(ボタンは右に最小化・最大化・閉じる)
- [ ] アイコン: `Tela` / `Tela-light` / `Tela-dark`
- [ ] フォント: 「全般」を `Roboto` にする案と `Noto Sans CJK JP` にする案を比べる。Roboto にした場合、日本語は fontconfig が Noto Sans CJK JP で補う(はず。表示を見て確認)
- [ ] 壁紙: Plasma 標準のものか単色。ChromeOS 純正の壁紙は使わない
- [ ] (Wayland)スケーリング: VM と実機(13.3 インチ FHD)で違うので、ここでは決めない

いい感じになったらシャットダウン。

📸 **`T3 見た目調整済み`**

## 4. 書き出す

```bash
cd ~/blue-build-chromeoslike
./scripts/theme-dev.sh export
```

`~/chromeoslike-export-日時.tar.gz` ができる。中身は:

| ファイル | 中身 |
|---|---|
| `layout-dump.js` | `dumpCurrentLayoutJS` で書き出したパネル配置 |
| `appearance.ini` | `kdeglobals` などから**見た目に関係するグループだけ**抜き出したもの(ファイル丸ごとではない) |
| `env.txt` | Plasma のバージョン、イメージのダイジェスト、フォントの確認結果 |

ホームディレクトリのパスは `~` に置き換えてある。送る前に `tar -xzf` で開いて、自宅のホスト名やパスワードっぽいものが入っていないか目を通す。

送り方: VM の中の Chrome で claude.ai を開き、このスレッドにファイルを添付するのが一番手軽(VM とホストのファイル共有が要らない)。
受け取ったら、整理して `contents/layouts/org.kde.plasma.desktop-layout.js` と `contents/defaults` に反映する PR を作る。

### 別のやり方: 「新しいグローバルテーマとして保存」(任意)

Plasma 6.6 から、「システム設定」→「グローバルテーマ」で今の設定を新しいグローバルテーマとして保存できる([linuxiac の記事](https://linuxiac.com/kde-plasma-6-6-lets-users-create-custom-global-themes/))。
保存先は `~/.local/share/plasma/look-and-feel/<付けた名前>/`。パネルの高さや幅が保存されない不具合があったけど、[6.7.0 と 6.8.1 で直っている](https://bugs.kde.org/show_bug.cgi?id=520489)。トレイのアイコン設定がリセットされる件は[別のバグ](https://bugs.kde.org/show_bug.cgi?id=520513)(状況は未確認)。
フォントは保存されない(ソースで確認)ので、`export` の結果と見比べる材料として使う。名前は `chromeoslike-test` など、本番の ID とかぶらないものにする。

📸 **`T4 書き出し済み 段階1完了`** — 段階2(`sudo bootc usr-overlay` → `sync.sh`)の出発点

## 5. ライト版とダーク版、自動切り替え

グローバルテーマは2つある。パネルの配置は同じで、色だけ違う。

| ID | 表示名 | 配色 | Plasma スタイル | アイコン | タイトルバー |
|---|---|---|---|---|---|
| `jp.fei-yen.chromeoslike` | ChromeOS-like | ChromeOSLight | ChromeOS-light(明るいシェルフ) | Tela | ChromeOS-light |
| `jp.fei-yen.chromeoslike-dark` | ChromeOS-like Dark | ChromeOSDark | ChromeOS(暗いシェルフ) | Tela-dark | ChromeOS-dark |

ChromeOS は、ライトモードではシェルフも明るく、ダークモードではシェルフも暗い。それに合わせて組み合わせた。

```bash
git pull
./scripts/theme-dev.sh deps        # もう一度実行すると、upstream の「ChromeOS」グローバルテーマと壁紙を消す
./scripts/theme-dev.sh link        # ライト・ダークの両方をリンク
./scripts/theme-dev.sh apply dark  # ダーク版を見る(パネルも作り直される)
./scripts/theme-dev.sh apply       # ライト版に戻す
./scripts/theme-dev.sh auto        # 自動切り替え(昼=ライト、夜=ダーク)をこの2つにする。ログインし直すと反映
```

### 選択肢を「ChromeOS-like」の2つに絞る

「システム設定」→「グローバルテーマ」に並ぶのは、`/usr/share/plasma/look-and-feel/` と `~/.local/share/plasma/look-and-feel/` の中身。

- `~/.local` にある upstream のもの(`com.github.vinceliuice.ChromeOS*`)は `deps` で消える
- `/usr` にあるもの(Breeze ダーク、Breeze トワイライトなど)はイメージ側で消す。段階3でレシピに入れる
- **Breeze(`org.kde.breeze.desktop`)だけは消せない。** Plasma は、グローバルテーマに入っていない部品(起動スプラッシュなど)を Breeze から借りる作りになっているため(plasma-workspace のソースで確認)。なので一覧は「ChromeOS-like」「ChromeOS-like Dark」「Breeze」の3つになる見込み

VM(2026-12-06)で `/usr/share/plasma/look-and-feel/` に入っていたもの:

| ID | どうする |
|---|---|
| `jp.fei-yen.chromeoslike` | 残す(このリポジトリのもの) |
| `org.kde.breeze.desktop` | 残す(フォールバック先) |
| `org.kde.breezedark.desktop` / `org.kde.breezetwilight.desktop` | 段階3で消す |
| `org.fedoraproject.fedora.desktop` / `fedoralight` / `fedoradark` | 段階3で消す。どのパッケージが入れているかは未確認(`rpm -qf` で調べてから、パッケージごと外すかファイルを消すか決める) |

### メニューの半透明をやめる

ChromeOS-kde のメニューやポップアップ(ランチャー、トレイ、時計のカレンダーなど)の背景は 75〜80% の半透明で、後ろのウィンドウが透けて読みにくい。
`deps`(または `./scripts/theme-dev.sh fix`)で、背景の塗りを不透明にしている。シェルフ(パネル)自体は半透明のまま。

## 戻し方

- 叩き台を当てる前に戻す: スナップショット `A2` / `B2` に戻す
- スナップショットを使わずに: `./scripts/theme-dev.sh unlink`(ライト・ダークの両方を外す) → 「システム設定」→「グローバルテーマ」で Breeze を選んで「デスクトップとウィンドウのレイアウト」にもチェックを入れて適用

## 段階2に向けて(まだやらない)

- ChromeOS-kde と Tela をイメージにどう入れるか(ビルド時に固定コミットを取ってきて入れる案が有力)。upstream のテーマ名に「ChromeOS」が入っているので、イメージに入れるときに表示名を変えるかも含めて決める
- フォント設定は `contents/defaults` の `[kdeglobals][General] font=` で配れる(グローバルテーマの適用時にフォントも読まれることをソースで確認)
- `/etc/xdg/kdeglobals` の `[KDE] LookAndFeelPackage=jp.fei-yen.chromeoslike` でデフォルトにする

# 段階2: テーマをイメージのデフォルトにする(VM で確かめる)

段階1で作ったグローバルテーマ `jp.fei-yen.chromeoslike`(ライト / ダーク)を、**新しく作ったユーザーが最初にログインした時点で** ChromeOS 風になっているようにする。
イメージを作り直す前に、VM の `/usr` を一時的に書き込み可にして(`bootc usr-overlay`)、イメージに入るのと同じ状態を作って確かめる。

情報は 2026-12-06 時点で確認したもの。確認できていないところは「未確認」と書いてある。

## イメージで何をしているか

ビルド時に `files/scripts/chromeoslike-theme.sh`(レシピの `type: script`)が次のことをやる。VM での確認も同じスクリプトを使う。

| やること | 中身 |
|---|---|
| 素材を入れる(`assets`) | [ChromeOS-kde](https://github.com/vinceliuice/ChromeOS-kde) の配色・Plasma スタイル・ウィンドウ装飾と、[Tela アイコン](https://github.com/vinceliuice/Tela-icon-theme)(標準色の Tela / Tela-light / Tela-dark)を `/usr/share` に入れる。どちらも**コミットで固定**(スクリプトの先頭)。upstream のグローバルテーマ(名前が「ChromeOS」)・壁紙・Kvantum・SDDM テーマは入れない |
| 直す(`fix`、`assets` の中で実行) | ライト版のログアウト画面の文字色(Complementary)を Breeze 風に、メニューとツールチップの背景を不透明に。段階1の `theme-dev.sh fix` と同じ直し |
| デフォルトにする(`defaults`) | `kdeglobals` の `[KDE]` に `LookAndFeelPackage=jp.fei-yen.chromeoslike`、`DefaultLightLookAndFeel` / `DefaultDarkLookAndFeel`、`AutomaticLookAndFeel=true` を書く |
| ランチャーのお気に入り(`favorites`) | `/etc/xdg/kicker-extra-favoritesrc` に Chrome・Parsec・Packet・Dolphin・システム設定の順で書く(`IgnoreDefaults=true`)。Fedora の初期値は先頭が Firefox。新規ユーザーにだけ効く |
| 消す(`prune`) | Breeze ダーク・Breeze トワイライト・Fedora の3つ(`org.fedoraproject.fedora*.desktop`)。Breeze はフォールバック先なので残す |

### なぜこれで初回ログインの見た目が変わるのか

Plasma はログインのたびに(`startplasma`)、`kdeglobals` の `[KDE] LookAndFeelPackage` を読んで、そのグローバルテーマの `contents/defaults` を `~/.config/kdedefaults/` に展開する。パネルの配置も、まだ設定が無いユーザーなら同じグローバルテーマの `layout.js` から作られる。
`AutomaticLookAndFeel=true` のときは、時間帯でライト(`DefaultLightLookAndFeel`)とダーク(`DefaultDarkLookAndFeel`)のどちらかが選ばれる。ただし初回ログインはまだ切り替えの記録(`~/.local/state/lookandfeelautoswitcherstaterc`)が無いので、まず `LookAndFeelPackage`(ライト版)がパネル配置ごと当たり、夜ならログイン後に自動切り替えがダーク版に変える。
(plasma-workspace の [startplasma.cpp](https://github.com/KDE/plasma-workspace/blob/master/startkde/startplasma.cpp) で確認。master のソースなので、Plasma 6.8 でも同じかは未確認だけど、この仕組み自体は 5.x の頃からある)

`kdeglobals` は `/etc/xdg/kdeglobals` に書く。Fedora の `kde-settings` も自分のプロファイル(`/usr/share/kde-settings/kde-profile/default/xdg/`)に `kdeglobals` を持っていて、`XDG_CONFIG_DIRS` に足している。VM(2026-12-06)では `XDG_CONFIG_DIRS=~/.config/kdedefaults:/etc/xdg:/usr/share/kde-settings/kde-profile/default/xdg` で、`/etc/xdg` が先なのでこちらが勝つ。プロファイルの方が先になる環境もあるという話([tunaOS のスクリプトのコメント](https://github.com/tuna-os/tunaOS/blob/3db883e615f6ac3d7d5e8a827065a8ed3a93a1e4/build_scripts/desktop/kde-set-look-and-feel.sh))があるので、念のためプロファイル側にも同じキーを書いている。

### Fedora のグローバルテーマはどのパッケージか

`org.fedoraproject.fedora*.desktop` の3つは `plasma-lookandfeel-fedora`(plasma-workspace のサブパッケージ)が入れている(VM で `rpm -qf` で確認、6.8.4-1.fc45)。今はディレクトリだけ消している。パッケージごと外せるかは、他のパッケージが依存していないか未確認なので見送り。
Breeze・Breeze ダーク・Breeze トワイライトは `plasma-workspace`(Plasma 本体)なので、ダーク / トワイライトはディレクトリだけ消す。

## 手順

スナップショットの名前は [vm.md](vm.md#スナップショットの名前の付け方) の決まりの続き(`T5`〜)。

### 0. 出発点

`T4 書き出し済み 段階1完了`(なければ `A2` / `B2`)から起動して、いつものユーザーでログインする。

リポジトリを、このブランチの内容にする。段階1で clone した `~/blue-build-chromeoslike` がある場合:

```bash
cd ~/blue-build-chromeoslike
git fetch origin claude/project-thread-jxplwp
git switch claude/project-thread-jxplwp
git log --oneline -3          # 一番上が「段階2: ...」のコミットならOK
```

`git switch` で「ローカルの変更が上書きされる」と言われたら、段階1で手を入れたファイルが残っている。`git status` で何が変わっているか見て、要らなければ `git restore .` で捨ててからもう一度。

clone していない、または `git` が無い場合は、ダウンロードして展開する:

```bash
rm -rf ~/blue-build-chromeoslike-s2 && mkdir -p ~/blue-build-chromeoslike-s2 && cd ~/blue-build-chromeoslike-s2
curl -fsSL https://github.com/haoling/blue-build-chromeoslike/archive/refs/heads/claude/project-thread-jxplwp.tar.gz | tar -xz --strip-components=1
```

(以下、`~/blue-build-chromeoslike` のところはこのフォルダに読み替える)

いったんシャットダウンする。

📸 **`T5 段階2 反映前`** — 手順1〜4は全部ここに戻せば元通りになる

### 1. /usr を一時的に書き込み可にする

起動して、いつものユーザーでログインし、Konsole で:

```bash
sudo bootc usr-overlay
findmnt -no OPTIONS /usr      # 先頭が rw になっていればOK
```

- `usr-overlay` で `/usr` に加えた変更は**再起動すると消える**。なので手順4が終わるまで再起動しない(ログアウトは大丈夫)
- `/etc` と `/var`(ユーザーのホームも)への変更は再起動しても**残る**。手順5でスナップショットに戻して片付ける

### 2. イメージと同じ状態を作る

```bash
cd ~/blue-build-chromeoslike

# どのパッケージが持っているか、消す前に見ておく(結果をメモしておくと次に役立つ)
rpm -qf /usr/share/plasma/look-and-feel/* 2>&1 | sort | uniq -c
ls /usr/share/kde-settings/kde-profile/default/xdg/ 2>&1
echo "$XDG_CONFIG_DIRS"

# テーマ(ライト・ダーク)と /etc の設定ファイルを置く
./sync.sh

# 素材を入れる → デフォルトにする → 要らないテーマを消す(ビルド時と同じ。ネットに繋がっている必要がある)
sudo ./files/scripts/chromeoslike-theme.sh
```

最後に「残ったグローバルテーマ:」として次の3つが並べばOK:

```
  jp.fei-yen.chromeoslike
  jp.fei-yen.chromeoslike-dark
  org.kde.breeze.desktop
```

`sync.sh` を実行すると、いつものユーザーのパネルが一瞬消えて戻る(plasmashell の再起動)。いつものユーザーは段階1の設定が残っているので、見た目は変わらなくて正常。

### 3. テスト用ユーザーを作る

```bash
sudo useradd -m -c "Theme Test" themetest
sudo passwd themetest           # パスワードを2回。テスト用なので簡単なものでいい(このユーザーは手順5で消える)
```

- `themetest` は管理者(wheel)にしない。見た目の確認だけなので sudo は要らない
- Flatpak の Chrome と Parsec はシステム全体に入っているので、テスト用ユーザーからも見える

### 4. テスト用ユーザーで初回ログインする

左下のランチャー →「電源」→「ログアウト」(**再起動・シャットダウンはしない**。`/usr` の変更が消える)。
ログイン画面で `themetest` を選んでログインする。

確認すること:

- [ ] 画面下に幅いっぱいのシェルフ。左にランチャー、中央に Chrome と Parsec、右にトレイと時計(「12月6日」+「9:15」の形)
- [ ] 色: まずライト版(明るいシェルフ)になる。夜だと、少しするとダーク版(暗いシェルフ)に切り替わるはず(位置情報が無いときに何時で切り替わるかは未確認)
- [ ] アイコンが Tela(ランチャーやファイルマネージャー Dolphin を開いて見る)
- [ ] ウィンドウのタイトルバーが ChromeOS-kde のもの(ボタンが右に「最小化・最大化・閉じる」)
- [ ] ランチャー・トレイ・時計のカレンダーを開いたとき、背景が透けない
- [ ] ログアウト画面(ランチャー →「電源」→「ログアウト」を押して出る確認画面)の文字が読める。**押したら「キャンセル」で戻る**
- [ ] 「システム設定」→「色とテーマ」→「グローバルテーマ」の一覧が「ChromeOS-like」「ChromeOS-like Dark」「Breeze」の3つ
- [ ] 同じ画面の「ライト/ダークの自動切り替え」が ChromeOS-like / ChromeOS-like Dark になっている
- [ ] 日本語が豆腐(□)にならずに表示される
- [ ] ランチャーを開いたときのお気に入りが Chrome・Parsec・Packet・Dolphin・システム設定の順(Firefox が無い)

Konsole で、どのテーマが当たったかを確認する:

```bash
kreadconfig6 --group KDE --key LookAndFeelPackage     # jp.fei-yen.chromeoslike(ダークに切り替わった後なら -dark)
cat ~/.config/kdedefaults/package; echo                # 初回ログインで展開されたテーマの ID
kreadconfig6 --group Icons --key Theme                 # Tela(ダークなら Tela-dark)
```

ダーク版とライト版の両方を見たいときは、「システム設定」→「グローバルテーマ」でもう片方を選んで適用する(「デスクトップとウィンドウのレイアウト」にもチェックを入れるとシェルフも作り直される)。

効いていない項目があったら、スクショか上の3行の結果を送ってほしい。

### 5. 片付ける

確認が終わったら、ログアウトしてシャットダウンし、VirtualBox で **`T5 段階2 反映前` に戻す**。
テスト用ユーザー、`/etc/xdg/kdeglobals`、`sync.sh` が置いた `/etc` のファイルもまとめて消える。

スナップショットを使わずに片付けるなら(いつものユーザーでログインし直してから):

```bash
sudo userdel -r themetest
sudo rm /etc/xdg/kdeglobals     # 残すと、本番のイメージに入った同じファイルより優先されてしまう
sudo reboot                     # /usr の変更はこれで消える
```

## マージした後(本番のイメージで確認)

1. このブランチを main にマージすると、Actions でイメージがビルド・署名される(30分くらい)
2. VM を `T5` から起動して `sudo bootc upgrade` → 再起動
3. 手順3・4と同じようにテスト用ユーザーで確認する(今度は `usr-overlay` も `sync.sh` も要らない)
4. 問題なければシャットダウンして 📸 **`T6 段階2 イメージで確認済み`**

いつものユーザーは段階1で `~/.local/share` に素材とテーマのリンクを入れているので、そちらが優先される(中身は同じなので見た目は変わらない)。イメージの方を使うように揃えたいときは:

```bash
cd ~/blue-build-chromeoslike
./scripts/theme-dev.sh unlink
rm -rf ~/.local/share/aurorae/themes/ChromeOS* ~/.local/share/color-schemes/ChromeOS*.colors \
       ~/.local/share/plasma/desktoptheme/ChromeOS* ~/.local/share/icons/Tela*
```

まっさらなインストールでも確かめたいときは、`B1 vmdk 初回起動前` に戻すか、新しいイメージで vmdk を作り直す([vm.md](vm.md))。

## 素材のバージョンを上げるとき

`files/scripts/chromeoslike-theme.sh` の先頭の `CHROMEOS_KDE_REV` / `TELA_REV` を新しいコミットに書き換える。段階1のヘルパー(`scripts/theme-dev.sh deps`)も同じスクリプトを呼ぶので、書き換えるのは1か所でいい。
ChromeOS-kde のファイル構成が変わると直し(`fix`)が効かなくなることがあるので、上げたら VM で手順4の確認をやり直す。

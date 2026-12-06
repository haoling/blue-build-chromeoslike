# イメージ更新のダウンロードを軽くする

`sudo bootc upgrade` が毎回 2GB 近くを落とし直していて遅い問題の対策と、効果の確かめ方。
2026-12-06 時点の情報。確認できていないところは「未確認」と書いてある。

## 何が起きていたか

`scripts/layer-diff.py` で ghcr のマニフェストを比べた結果(2026-12-06 実測):

| 比べたもの | 増えたレイヤー | 増えた量 |
|---|---|---|
| ublue `kinoite-main` 45-20261204 → 20261205 | 71 / 259 | 1.47 GiB |
| ublue `kinoite-main` 45-20261205 → 20261206 | 67 / 259 | 1.48 GiB |
| このイメージ 20261205 → 20261206(ベース更新あり) | 77 / 269 | 1.80 GiB |
| このイメージ 同じベースで別コミット(79d2ac7 → d520ca3) | 9 / 268 | 0.28 GiB |

- VM の表示「layers needed: 77 (1.9 GB)」と一致する(GB と GiB の違いだけ)
- ベースの ublue `kinoite-main` 自体が **毎日 1.4〜1.9 GiB 入れ替わっている**。特に 786 MiB と 285 MiB の大きなレイヤーが毎日変わる
- その上に BlueBuild が積むレイヤー(dnf・flatpak・files など)も、中身が同じでも毎回作り直されて 0.28 GiB ほど増える
- つまり「ベースが毎日変わる × こっちのレイヤーも毎回変わる」で、ほぼ毎回 2GB 近くになる

## 対策: build-chunked-oci で分け直す

`.github/workflows/build.yml` の BlueBuild アクションに `build_chunked_oci: true` を入れた。

- ビルドの最後に `rpm-ostree compose build-chunked-oci` で、イメージ全体を **RPM パッケージ単位のレイヤー** に分け直す
- BlueBuild はこのとき **前回 push したイメージを基準(baseline)にする**(BlueBuild CLI のソースで確認。`rechunk_clear_plan` を付けない限り)。中身が変わっていないパッケージは同じレイヤーになるので、VM は落とし直さなくてよくなる
- レイヤー数の上限はアクションの `max_layers`(既定 128)。今は既定のまま
- `rechunk: true`(hhd-dev/rechunk)は BlueBuild 側で「将来廃止予定」と書かれているので使わない。`chunkah: true` という別の方法もあるが、BlueBuild のソースを見た限り前回ビルドを基準にする処理は build-chunked-oci 側にしか無かったので、こっちを選んだ

### 期待できること・できないこと

- **期待**: 毎回の更新が「実際に更新されたパッケージ + 変わったファイル」くらいまで減る。どのくらい減るかは **未確認**(下の手順で測る)
- **最初の 1 回は逆に重い**: 分け方がガラッと変わるので、切り替え後の最初の `bootc upgrade` はほぼ全部(4GB 前後)を落とす。2 回目以降で効果が出る
- 本当にパッケージが大量に更新された日は、それなりに落ちる(Fedora のリリース直後は更新が多い)
- ghcr の回線速度(282 KiB/s など)自体は変わらない。減るのは量だけ
- ビルド時間とビルド時のディスク使用量は増える(BlueBuild の説明より)。`maximize_build_space: true` はそのまま
- 未確認: ublue のベースの 786 MiB のレイヤーの中身。RPM 以外のファイル(initramfs など)が毎日作り直されているなら、そこは分け直しても毎回変わる可能性がある

## 対策2: ベースを日付タグで固定する

`recipes/recipe.yml` の `image-version` を `45` から `45-20261206` のような **日付タグ** に変えた。

- ublue の `kinoite-main` には Aurora の `stable` のような週1更新のタグが無い(2026-12-06 に ghcr で確認: `stable` / `stable-daily` は 404。あるのは `45`、`latest`、`gts`、`45-YYYYMMDD`)
- 日付タグなら、こっちがタグを上げるまでベースは変わらない。毎日の定期ビルドで変わるのは自分のレイヤーだけになる(build-chunked-oci と組み合わせると、ほぼ増えないはず。未確認)
- その代わり **ベースのセキュリティ更新は、タグを上げるまで入らない**。週1回くらいを目安に上げる
- イメージのタグ(`latest`、`45`、`20261207-45` など)は今までどおり。BlueBuild はベースの OS バージョンのラベルからタグを作るので、`image-version` の書き方には影響されない(BlueBuild CLI のソースで確認)
- 日付タグがいつまで ghcr に残るかは未確認(2026-12-06 時点で 11-13 のタグは残っていた)。消えたタグのままだとビルドが失敗するので、そうなったら新しい日付に上げる

### ベースを上げる手順

1. タグ一覧を見る: https://github.com/ublue-os/main/pkgs/container/kinoite-main(`45-YYYYMMDD` で、同じ日に `.1` などが付くこともある。一番新しいものを選ぶ)
2. どれくらい重くなるか先に見たいなら:
   ```bash
   python3 scripts/layer-diff.py --repo ublue-os/kinoite-main 45-20261206 45-<新しい日付>
   ```
3. `recipes/recipe.yml` の `image-version:` を書き換えて、ブランチ → PR → main にマージ

## 効果の確かめ方

### 1. マニフェストで比べる(どこからでも、すぐ)

Python 3 があればどこでも動く(VM の中でも、WSL でも)。マニフェストしか読まないので軽い。

```bash
# タグの一覧は https://github.com/haoling/blue-build-chromeoslike/pkgs/container/chromeoslike で見られる
python3 scripts/layer-diff.py <古いタグ> <新しいタグ>
```

日付タグ(例 `20261207`)かコミットタグ(例 `abc1234-45`)を古い順に並べる。3 つ以上並べると順番に比べる。

見るところ:

| タイミング | 期待する結果 |
|---|---|
| このPRのマージ前の最後のビルド → マージ後の最初のビルド | ほぼ全部が増える(分け方が変わるので正常) |
| マージ後のビルド → 翌日の定期ビルド(ベースは同じ日付のまま) | **増えた分がほぼ 0**(数十 MiB 程度)なら効果あり |
| ベースの日付を上げた前後のビルド | ベースの入れ替わり量(上の手順2の数字)より小さければ chunked も効いている |
| 参考: 同じ日の ublue `kinoite-main` | `--repo ublue-os/kinoite-main 45-<前日> 45-<当日>`。ベースの入れ替わり量の目安 |

レイヤー数は 128 前後になるはず(`max_layers` の既定。未確認)。

### 2. VM で実際に測る

`sudo bootc upgrade` の最初に出る行をメモしておく:

```
layers already present: 192; layers needed: 77 (1.9 GB)
```

📸 スナップショットを取るなら、マージ後の最初の upgrade の **前** に `U1 chunked化前(最後の通常イメージ)`。重い 1 回目が終わったら `U2 chunked 1回目完了` を取っておくと、2 回目以降を何度でも測り直せる。

- マージ後 1 回目: `layers needed` がほぼ全部になる(正常)
- 翌日以降: `layers needed` のサイズが 1.9 GB よりはっきり小さければ効果あり

### うまくいかなかったら

- ビルドが失敗する/容量不足: `build_chunked_oci: true` の行を消せば元に戻る(消した直後の 1 回はまた全部落とす)
- 効果が薄い: `max_layers` を増やす(例 `max_layers: 192`)と分け方が細かくなる。上限の目安は未確認
- 分け方をリセットしたい: 一度だけ `rechunk_clear_plan: true` を付けてビルドする

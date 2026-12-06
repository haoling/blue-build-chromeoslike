# jp.fei-yen.chromeoslike(仮)

ChromeOS-like グローバルテーマ。表示名は「ChromeOS-like」。

- `metadata.json`
- `contents/layouts/org.kde.plasma.desktop-layout.js`: 画面下シェルフの配置(左ランチャー/中央にタスクマネージャー(Chrome・Parsec 固定)/右にトレイと時計)
- `contents/defaults`: 色・Plasma スタイル・アイコンなど。ChromeOS-kde と Tela を参照している

今は叩き台。段階1(リポジトリの docs/theme.md)で VM から書き出した結果で更新する。
ChromeOS-kde と Tela はまだイメージに入っていないので、イメージ単体でこのテーマを当てても色やアイコンは Breeze のまま(未確認)。
デフォルト化は `/etc/xdg/kdeglobals` の `[KDE] LookAndFeelPackage=` で行う(素材をイメージに入れてから)。

「ChromeOS」の名前・Google ロゴ・純正壁紙は入れないこと。

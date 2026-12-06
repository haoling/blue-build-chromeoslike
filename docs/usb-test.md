# 実機(LIFEBOOK U938/S)テストの記録と、内蔵 SSD に入れるときの手順

2026-12-06 に USB SSD で実機テストした結果。確認できていないところは「未確認」と書いてある。

## 実機の構成(2026-12-06 確認)

| 項目 | 結果 |
|---|---|
| CPU | Intel Core i5-7300U(第7世代 Kaby Lake。プロジェクト方針の「第8世代」は誤り) |
| GPU | HD Graphics 620(i915) |
| メモリ | 8GB(オンボード 4GB + SO-DIMM 4GB、DDR4-2133) |
| 内蔵 SSD | NVMe 128GB(ChromeOS Flex が入っている) |
| 有線 LAN | Intel I219-LM(e1000e) |
| 無線 LAN / BT | Intel Wireless-AC 8265(iwlwifi)/ Intel 8087:0a2b |
| 指紋センサー | Validity VFS0050(138a:0050、なぞるタイプ)→ **fprintd で使える** |
| LTE | Sierra Wireless EM7430(1199:9077)→ USB で見えている。動作は未確認 |
| カメラ | Chicony FJ Camera(04f2:b5e6) |
| TPM | TPM 2.0(Intel PTT)。**カーネル引数が要る**(下記) |
| BIOS | InsydeH2O。セキュアブートは無効の状態だった |

## 動作確認

- Wi-Fi、音、スリープ復帰、明るさキー、機内モードキー、外部モニタ切り替えキー: すべて正常
- Chrome(Flatpak): `chrome://gpu` で Video Decode = Hardware accelerated(H.264 / VP9 / HEVC)、Ozone = wayland
- Parsec(Flatpak): 動作・パフォーマンス良好
- `org.freedesktop.Platform.VAAPI.Intel` は Flatpak が**自動で入れた**(レシピに書かなくてよい)
- 8BitDo Lite 2(Bluetooth): D モードだと左右トリガーと右スティックが同じボタンに化ける(hid-generic)。**S モード**(Switch、hid-nintendo)で再ペアリングすると正常
- 指紋: 画面ロック解除と sudo は OK。ログイン画面(Plasma Login Manager)では使えない

## TPM が使えない問題と対処

症状: 起動のたびに `timed out for /dev/tpm0` で約45秒×2 待たされ、`/dev/tpm0` が無い。

```
tpm_crb_acpi MSFT0101:00: error -EBUSY: can't request region for resource [mem 0x9cf6e000-0x9cf6e02f]
```

原因: ファームウェアが TPM の制御領域 `0x9cf6e000` を **ACPI NVS(`0x9a77f000-0x9cf7efff`)の中**に置いている。
Linux(x86)は起動直後に ACPI NVS を「使用中」として登録するので、TPM ドライバが同じ場所を取れない(Windows では動く)。

対処: その 4KB だけを ACPI NVS(4)から予約領域(2)に変えるカーネル引数。予約領域は後から登録されて「使用中」にならないので、ドライバが使える。

```bash
sudo rpm-ostree kargs --append='memmap=4K%0x9cf6e000-4+2'
```

- 実機で `/dev/tpm0`・`/dev/tpmrm0` が出て、エラーが消えたのを確認(カーネル 7.3.7-300.fc45)
- **BIOS 固有の値なのでイメージには入れない**。BIOS を更新したら `dmesg | grep MSFT0101` で場所が変わっていないか確認する
- 休止状態(ハイバネート)は使わない前提(その 4KB がハイバネートで保存されなくなるため)
- TPM が直るまでの一時しのぎとして `systemd.tpm2_wait=0` を入れていた時期がある。TPM が動いたら外す(入れたままだと TPM での解除を待たなくなる)

起動時間: TPM 待ちあり 2分9秒 → 解消後 1分25秒(USB SSD。loader 23秒・userspace 30秒は USB の遅さが大きいはず、内蔵で再測定)

## インストールのやり方(試した結果)

- `bootc install to-disk` は使わない: 暗号化は `--block-setup tpm2-luks` だけで、実行したマシンの TPM に結びつく。パスフレーズの指定もできない(bootc 1.17.1 の man bootc-filesystem-encryption)
- VirtualBox の USB パススルー(RTL9210 の USB-NVMe ケース)でインストールしたら、「オブジェクトの書き込み」で1時間半以上止まった。SSD の SMART は正常だったので、パススルー側の問題と判断
- **実機で Kinoite 45 の ISO から起動してインストール**するのが速くて確実(仮想 DVD になる外付けや、Fedora Media Writer で書いた USB メモリ)。インストーラー(Anaconda WebUI)で暗号化オン
- 素の Kinoite は Flathub が無効/絞り込み付き。使うなら:
  ```bash
  sudo flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
  sudo flatpak remote-modify --no-filter --enable flathub
  ```

## ディスク暗号化の解除方式(決定)

- **TPM + PIN**(2026-12-06 はおりん決定)。スリープ復帰は指紋、ログインはパスワード
- 起動時の指紋は不可(initramfs で指紋リーダーを使う仕組みが無い)
- 素の Kinoite 45 の initramfs にも libtss2 が入っていて、TPM 解除はそのまま使える。ublue の kinoite-main には `ujust setup-luks-tpm-unlock`(`ublue-os-luks`)もある

## 内蔵 SSD に入れるとき(本番)

内蔵 SSD は 128GB なので USB SSD(477GB)の丸ごと複製はできない → **内蔵にインストールし直して、ホームを rsync で移す**。
ChromeOS Flex は消える(リカバリ USB は Chrome 拡張でいつでも作れる、中に重要なデータは無い: はおりん)。**内蔵 SSD に書き込む直前に必ず確認を取る。**

1. (任意)BIOS でセキュアブートを有効にしてから入れる。TPM の結びつけ(PCR 7)はセキュアブートの状態を見るので、後から変えると登録し直しになる
2. ISO から起動 → インストール先に **NVMe 128GB だけ**を選ぶ → 暗号化オン
3. 起動後、マシン固有の設定:
   ```bash
   sudo rpm-ostree kargs --append='memmap=4K%0x9cf6e000-4+2'
   sudo rpm-ostree rebase ostree-unverified-registry:ghcr.io/haoling/chromeoslike:latest
   systemctl reboot
   sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/haoling/chromeoslike:latest
   systemctl reboot
   ```
4. TPM + PIN(`ujust setup-luks-tpm-unlock` で PIN を y、または直接):
   ```bash
   LUKS=/dev/disk/by-uuid/<rd.luks.uuid の luks- を除いた値>
   sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7+14 --tpm2-with-pin=yes "$LUKS"
   ```
5. 指紋:
   ```bash
   sudo authselect enable-feature with-fingerprint
   fprintd-enroll
   ```
6. ホームの移行(USB SSD から、ログアウト状態で `rsync -aAXH --numeric-ids`。同じユーザー名・UID)
7. 最後に BIOS: 管理者用パスワード、取外し可能なディスクからの起動「使用しない」、起動メニュー「使用しない」

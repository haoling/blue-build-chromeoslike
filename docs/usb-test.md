# USB SSD で実機テスト(LIFEBOOK U938/S)

`ghcr.io/haoling/chromeoslike` を **USB SSD** に暗号化付きで入れて、LIFEBOOK を F12 で起動して確かめる。
**内蔵 SSD(ChromeOS Flex)には一切書き込まない。** 2026-12-06 時点で調べた情報。確認できていないところは「未確認」と書いてある。

## やり方の選択と理由

| 案 | 結果 |
|---|---|
| `bootc install to-disk` を VM から USB に | 不採用。暗号化は `--block-setup tpm2-luks` しかなく、**インストールしたマシンの TPM** に結びつく(VM でやると実機で開けない)。パスワード(パスフレーズ)を付けるオプションは無い(bootc の issue #477 / #1329 がまだ開いている、bootc 1.17.1 の man bootc-filesystem-encryption) |
| `bootc install to-disk` を実機のライブ USB から | 不採用。USB メモリがもう1本要るうえ、内蔵 SSD が見える状態でディスクを書き換えることになる |
| **Kinoite 45 の ISO を「ディスク無しの VM」で起動し、USB SSD だけをパススルーしてインストール → 実機で乗り換え** | **採用**。VM には USB SSD しか見えないので内蔵 SSD も VM の仮想ディスクも消しようがない。インストーラーの「暗号化」でパスフレーズ付き LUKS になる。TPM+PIN は実機で後から足せる(VM の手順 A と同じ流れ) |

- VirtualBox は 7.0 から USB 3.0(xHCI)が本体に入っている(Extension Pack 不要)
- Fedora 45 の Atomic Desktops の ISO は新しいインストーラー(Anaconda WebUI)
- TPM+PIN: ベースの ublue kinoite-main に `ublue-os-luks` が入っていて、
  - initramfs に `tpm2-tss` が最初から入る(`/usr/lib/dracut/dracut.conf.d/90-ublue-luks.conf`、イメージのビルド時に dracut を作り直している)
  - `ujust setup-luks-tpm-unlock` で TPM 登録(PCR 7+14、PIN あり/なしを聞かれる)、`ujust remove-luks-tpm-unlock` で解除
  - 中身は `systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7+14 [--tpm2-with-pin=yes]`。カーネル引数の `rd.luks.uuid` が要る(インストーラーが付ける)
  - パスフレーズの鍵スロットは残るので、TPM がダメでもパスフレーズで開く

## 用意するもの

- USB SSD(64GB 以上推奨。**中身は全部消える**)
- Fedora Kinoite 45 の ISO(VM の手順 A で使ったもの)
- Windows の VirtualBox 7.2

## 1. USB SSD を確かめる(Windows)

PowerShell(管理者でなくてよい)で:

```powershell
Get-Disk | Format-Table Number, FriendlyName, BusType, @{n='SizeGB';e={[math]::Round($_.Size/1GB)}}, PartitionStyle
```

`BusType` が `USB` で、型番・容量が USB SSD と一致する行を確認する。型番(FriendlyName)を控える。

## 2. インストール専用の VM を作る(ディスク無し)

既存の VM(T8 のある VM)は使わない。仮想ディスクがあると、インストール先の候補に2台出てしまうため。

| 項目 | 設定 |
|---|---|
| 名前 | `usb-installer` |
| タイプ | Linux / Fedora (64-bit) |
| EFI | 有効 |
| メモリ / CPU | 4096MB / 2〜4 |
| **ハードディスク** | **「仮想ハードディスクを追加しない」** |
| 光学ドライブ | Kinoite 45 の ISO |
| **USB** | **USB 3.0(xHCI)コントローラー**、USB デバイスフィルターに USB SSD を追加(＋ボタンで一覧から選ぶ) |
| ネットワーク | NAT |

## 3. インストール

1. VM を起動。メニューの「デバイス → USB」で USB SSD にチェックが付いていることを確認(フィルターで自動で付くはず)
2. インストーラーでキーボードは **日本語**
3. インストール先: 表示されるディスクが **1台だけ**で、型番・容量が手順1と同じことを確認 →「ディスク全体を使う」
4. 「**暗号化**」をオンにしてパスフレーズを決める
   - 起動時の入力はキー配列の違いでずれることがあるので、**英小文字と数字だけ**にしておくと安全
   - 紙などに控える(忘れると USB SSD は開けない)
5. ユーザー作成: 最終的に使うのと **同じユーザー名** にする(後で内蔵 SSD に移すときのため)
6. 終わったら VM をシャットダウン。USB SSD を抜く(VirtualBox の VM はこれで役目終わり。USB からの起動は VirtualBox ではできないので試さない)

## 4. 実機で起動

1. LIFEBOOK の電源を入れて **F2** で BIOS へ(F2 で入れなければ起動直後の画面の表示に従う)。次を見てメモ(変えなくてよい):
   - USB からの起動が許可されているか
   - TPM(セキュリティチップ)が有効か
   - セキュアブートが有効か
   - 「高速起動(Fast Boot)」が有効だと USB が出ないことがある。出ないときだけオフにする
2. USB SSD を挿して電源 → **F12** → USB SSD(UEFI の項目)を選ぶ
3. パスフレーズを聞かれたら入力 → ログイン
4. Konsole で、**USB SSD から起動していること**を確認。これの結果を送って:

   ```bash
   lsblk -o NAME,TRAN,SIZE,MODEL,FSTYPE,MOUNTPOINTS
   ```

   `/sysroot`(または `/`)が `usb` の行の下にあって、`nvme0n1` には何もマウントされていなければOK

## 5. このイメージに乗り換える(VM の手順 A と同じ)

有線 LAN(I219LM)か Wi-Fi をつないでから:

```bash
sudo rpm-ostree rebase ostree-unverified-registry:ghcr.io/haoling/chromeoslike:latest
systemctl reboot
```

再起動後(パスフレーズを入れて)、署名検証付きに切り替え:

```bash
sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/haoling/chromeoslike:latest
systemctl reboot
```

ログイン後、Flatpak(Chrome / Parsec / Packet)が入り終わるまで待つ(通知が出る)。

## 6. 確認(結果を送ってほしいもの)

```bash
echo "== cpu";     lscpu | grep 'Model name'
echo "== mem";     free -h
echo "== slots";   sudo dmidecode -t memory | grep -E '^\s+(Size|Locator|Speed):'
echo "== pci";     lspci -k | grep -A3 -Ei 'network|ethernet|vga'
echo "== vainfo";  vainfo 2>&1 | head -40
echo "== flatpak"; flatpak list --columns=application,branch,installation
echo "== image";   rpm-ostree status | head -6
echo "== sb";      mokutil --sb-state
echo "== tpm";     systemd-cryptenroll --tpm2-device=list
echo "== luks";    tr ' ' '\n' < /proc/cmdline | grep rd.luks
```

画面で確認するもの:

- Chrome で `chrome://gpu` の「Video Decode」が Hardware accelerated か
- YouTube などで動画を流して `sudo intel_gpu_top`(無ければ省略)や CPU 使用率が上がりすぎないか
- Parsec でつないで、設定の Decoder が何になっているか、カクつき・遅延
- Wi-Fi、音、明るさキー、スリープ→復帰、日本語入力

### VAAPI.Intel が自動で入らなかったら

```bash
flatpak info com.google.Chrome | grep -i runtime        # 例 org.freedesktop.Platform/x86_64/25.08 → ブランチは 25.08
flatpak install flathub org.freedesktop.Platform.VAAPI.Intel//<上のブランチ>
```

## 7. 暗号化の解除方式を試す

いまは **起動時パスフレーズ**。この状態で起動・シャットダウンの手間を見ておく。

### TPM + PIN を試す

```bash
ujust setup-luks-tpm-unlock
```

- 1つ目の確認(AMD の注意書き。Intel なので関係ない)→ `y`
- 「PIN を設定するか」→ `y` → PIN を2回 → 最後に今のパスフレーズ
- `systemctl reboot` → 起動時に PIN を聞かれれば成功

PIN を間違え続けると TPM がロックされることがある。そのときもパスフレーズで開ける(パスフレーズ入力に切り替わるまで何度か失敗させる必要があるかも。未確認)。

### 元に戻す / TPM のみを試す

```bash
ujust remove-luks-tpm-unlock      # TPM の登録を消す(パスフレーズだけに戻る)
ujust setup-luks-tpm-unlock       # PIN を聞かれたら n → TPM のみ(持ち歩く PC なので非推奨)
```

### 注意(未確認)

- PCR 7(セキュアブートの状態)に結びつくので、BIOS でセキュアブートの設定を変えると TPM で開かなくなる → パスフレーズで開けてから登録し直す
- ChromeOS Flex が TPM の所有権を取っていて、登録がエラーになる可能性がある。その場合 BIOS で TPM をクリアすると Flex 側に影響が出るかもしれないので、**クリアはしないで相談**
- `ujust` のスクリプトは `rd.luks.uuid` がカーネル引数に無いと止まる(手順6の `== luks` の行で確認)

## 後で

- 内蔵 SSD に入れるときは、TPM の登録はディスクごとなのでやり直し
- 内蔵 SSD に入れる前に ChromeOS Flex のリカバリ USB を作る

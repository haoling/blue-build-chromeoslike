# VM でイメージを起動する

`ghcr.io/haoling/chromeoslike` を VM で動かすまでの手順。メインは **Windows + VirtualBox**。Linux + virt-manager の場合は末尾の付録へ。
コマンドは 2026-12 時点で確認した情報をもとにしている。確認できていないところは「未確認」と書いてある。

やり方は2つ。最初は **A** がおすすめ(Windows だけで完結する)。

| | A. Kinoite の ISO を入れて乗り換え | B. ディスクイメージを直接作る |
|---|---|---|
| 必要なもの | Fedora Kinoite 45 の ISO | Linux 環境(WSL2 など)に podman と sudo |
| 初回の見た目 | 一度素の Kinoite で起動してから切り替わる | 最初からこのイメージで起動 |
| 向いている用途 | まず動かす | 「まっさらから入れて初回ログイン」の確認、段階3のローカルビルド確認 |

---

## 共通: VirtualBox の VM 設定

VirtualBox は 7.2 系の最新を使う(2026-06 時点で 7.2.10 が出ている。それ以降の版は未確認)。

| 項目 | 設定 | メモ |
|---|---|---|
| タイプ / バージョン | Linux / Fedora (64-bit) | |
| **EFI** | **有効**(システム → マザーボード →「EFI を有効化」) | 必須。後から切り替えると起動しなくなるので最初に |
| セキュアブート | 最初はオフ | Fedora の shim は署名済みなので後で試してもよい |
| CPU | 4 | |
| メモリ | 4096 MB | 実機の最小構成(4GB)に寄せる。重ければ 6〜8GB に |
| ディスク | VDI、可変サイズ、64GB | 仮想ディスクなので Windows のディスクには影響しない |
| ストレージコントローラー | SATA(AHCI)か NVMe | どちらでも可 |
| ディスプレイ | グラフィックコントローラー **VMSVGA**、ビデオメモリ 128MB | |
| 3D アクセラレーション | まずはオフ | オンにすると表示が崩れる報告がある。動いてから試す |
| ネットワーク | NAT | |

注意点:

- Windows で **Hyper-V / WSL2 / メモリ整合性(コア分離)** が有効だと、VirtualBox は Hyper-V 経由で動いて遅くなる(ステータスバーに亀のアイコン)。動くけど重いと感じたらこれを疑う
- Guest Additions:Fedora のカーネルには VirtualBox 用のドライバ(vboxguest など)が入っている。画面サイズの自動調整やクリップボード共有のためのユーザー側のツール(`virtualbox-guest-additions`)がこのイメージに入っているかは未確認。起動後に `rpm -q virtualbox-guest-additions` で確認する。ChromeOS 風に作り込むのが目的なので、無くても進められる

### スナップショットの名前の付け方

手順の途中に 📸 の印でスナップショットを取るタイミングと名前を書いてある。名前は「**記号+番号 段階 状態**」にして、一覧(VirtualBox では取った順のツリー表示)を見ただけでどの段階か分かるようにしている。

- 記号:`A` = 手順A、`B` = 手順B、`T` = 段階1・2(見た目の作り込み)
- 説明欄には日付と、`rpm-ostree status` の先頭行に出るイメージのダイジェスト(`sha256:` の最初の12文字くらい)を書いておくと、どのビルドだったか後から分かる
- スナップショットは **VM をシャットダウンしてから** 取る(起動中でも取れるけど、メモリの中身まで保存されて重くなる)

---

## A. Kinoite の ISO を入れて、このイメージに乗り換える

1. Fedora Kinoite 45 の ISO を公式サイトからダウンロード: <https://fedoraproject.org/atomic-desktops/kinoite/download>
2. 上の設定で VM を作り、光学ドライブに ISO をセットしてインストール(インストール先は VM の仮想ディスクだけ)
3. インストールが終わったら ISO を外して再起動し、一度ログインできることを確かめてシャットダウン

   📸 **`A1 kinoite45 インストール直後`** — 素の Kinoite。乗り換えに失敗したらここからやり直す

4. 起動してログインしたらターミナル(Konsole)で乗り換え。**1回目は署名なし**(まだ公開鍵とポリシーが入っていないため)

   ```bash
   sudo rpm-ostree rebase ostree-unverified-registry:ghcr.io/haoling/chromeoslike:latest
   systemctl reboot
   ```

5. 再起動後、イメージに入ったポリシーと公開鍵を確認してから、**署名検証付き**に切り替える

   ```bash
   ls /etc/pki/containers/                            # haoling_chromeoslike.pub があるはず(ファイル名は未確認、*.pub があればOK)
   grep -A6 'ghcr.io/haoling/chromeoslike' /etc/containers/policy.json   # sigstoreSigned になっていればOK

   sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/haoling/chromeoslike:latest
   systemctl reboot
   ```

   (`bootc` で同じことをするなら `sudo bootc switch --enforce-container-sigpolicy ghcr.io/haoling/chromeoslike:latest`)

6. 後述の「確認」へ。全部OKで、Flatpak(Chrome / Parsec / Packet)が入り終わったらシャットダウン

   📸 **`A2 chromeoslike 署名付き 確認済み`** — 段階1・2の出発点。試行錯誤で壊したらここに戻る

---

## B. ディスクイメージを直接作って起動する

`scripts/build-qcow2.sh` は Linux 上の podman で [bootc-image-builder](https://github.com/osbuild/bootc-image-builder) を動かす。Windows では WSL2 の中で動かすことになるけど、**WSL2 の中で privileged コンテナ + ループデバイスがちゃんと動くかは未確認**。うまくいかなければ A でいく。

```bash
# WSL2(Fedora か Ubuntu)の中で
git clone https://github.com/haoling/blue-build-chromeoslike.git
cd blue-build-chromeoslike
TYPE=vmdk ./scripts/build-qcow2.sh                                 # ghcr.io の最新ビルドから
# TYPE=vmdk ./scripts/build-qcow2.sh localhost/chromeoslike:latest # 段階3: ローカルビルドから
```

- オプション(`--rootfs btrfs`、`--use-librepo=True`)は Universal Blue の image-template と同じ
- ユーザー名とパスワードを聞かれる。パスワードはハッシュにして一時ファイルに書き、終わったら消す。リポジトリには残らない
- ディスクサイズは `disk_config/disk.toml`(ルート 40GiB)
- 出力は `output/vmdk/disk.vmdk`(git 管理外)。Windows 側からは `\\wsl$\<ディストリ名>\...` で見える

> bootc-image-builder は upstream で非推奨になり、`image-builder` CLI に統合中([お知らせ](https://osbuild.org/docs/bootc/deprecation-notice/))。今の `quay.io/centos-bootc/bootc-image-builder` は互換のエントリポイントで動き続ける予定なので、ひとまずこれを使う

### VM を作る

1. `disk.vmdk` を Windows 側の VM 用フォルダにコピー
2. VirtualBox で新規 VM を作るとき、ハードディスクは「既存の仮想ハードディスクファイルを使用する」で `disk.vmdk` を選ぶ
3. EFI を有効にして、ほかは上の設定どおり。**まだ起動しない**

   📸 **`B1 vmdk 初回起動前`** — まっさらな状態。「初回ログインの見た目」を何度も確かめたいときはここに戻す。説明欄にはビルド元(`ghcr.io` か `localhost`)も書いておく

### 署名検証付きに切り替える

この方法で入れたシステムは、作ったときのイメージ参照(署名検証なし)を追いかけている。イメージにはもうポリシーと公開鍵が入っているので、初回起動後すぐ切り替えられる。

```bash
rpm-ostree status                       # 今の参照を確認
sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/haoling/chromeoslike:latest
systemctl reboot
```

ローカルビルド(`localhost/...`)から作った場合も、同じコマンドで ghcr.io の署名付きイメージに戻せる。

後述の「確認」が全部OKで、Flatpak が入り終わったらシャットダウン

📸 **`B2 chromeoslike 署名付き 確認済み`** — 段階1・2の出発点

---

## 確認

```bash
rpm-ostree status    # ● の行が ostree-image-signed:docker://ghcr.io/haoling/chromeoslike:latest になっていること
bootc status
flatpak list --app   # Chrome / Parsec / Packet(初回起動後、バックグラウンドで入るので少し待つ)
systemctl is-enabled NetworkManager-wait-online.service   # disabled
systemctl show -p DefaultTimeoutStopUSec                  # 5s
```

更新は `sudo rpm-ostree upgrade`(または `sudo bootc upgrade`)、戻すときは `sudo rpm-ostree rollback`。

VM では Intel の HW デコード(VAAPI)と Parsec の本番確認はできない。それは USB SSD での実機テストでやる。
`org.freedesktop.Platform.VAAPI.Intel` は Intel GPU があるときだけ自動で入る想定なので、VM で入っていなくても正常。実機では `flatpak list --runtime | grep VAAPI` で入っているか確認する。

## 次(段階1・2)

- 見た目の試行錯誤は VM 内でユーザー設定として直接いじる
- システムデフォルトとして効くかは `sudo bootc usr-overlay` → `./sync.sh`
- VM で `/etc` を変えたところは `sudo ostree admin config-diff` で洗い出す

見た目が一区切りついたら、その都度シャットダウンして取っておく。番号は通し番号で増やしていく。

- 📸 **`T1 パネル配置 下シェルフ`** のように「T+番号 何をした状態か」。例:`T2 テーマ適用 ChromeOS-kde`、`T3 usr-overlay sync.sh 反映前`
- `sudo bootc usr-overlay` で `/usr` をいじる前は必ず1つ取る(usr-overlay の変更は再起動で消えるけど、`/etc` への変更は残るので)
- 古くなった `T` のスナップショットは、レイアウトを書き出してリポジトリに反映したら消してOK(スナップショットが増えるとディスクを食う)

---

## 付録: Linux + virt-manager の場合

VM 設定は UEFI(OVMF)、Q35、CPU 4(`host-passthrough`)、メモリ 4096MiB、virtio ディスク 40GB 以上、NAT(virtio)、ビデオ Virtio。手順 A はそのまま使える。手順 B は `TYPE=qcow2`(デフォルト)で作って、次のように取り込む。

```bash
./scripts/build-qcow2.sh
sudo cp output/qcow2/disk.qcow2 /var/lib/libvirt/images/chromeoslike.qcow2
sudo virt-install \
  --name chromeoslike \
  --memory 4096 --vcpus 4 --cpu host-passthrough \
  --osinfo detect=on,require=off \
  --boot uefi \
  --import \
  --disk /var/lib/libvirt/images/chromeoslike.qcow2,bus=virtio \
  --network network=default,model=virtio \
  --video virtio \
  --graphics spice \
  --noautoconsole
virt-manager --connect qemu:///system --show-domain-console chromeoslike
```

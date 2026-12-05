# VM でイメージを起動する(virt-manager / UEFI)

`ghcr.io/haoling/chromeoslike` を VM で動かすまでの手順。ホストは Linux(libvirt + virt-manager)を想定。
コマンドは 2026-12 時点で確認した情報をもとにしている。確認できていないところは「未確認」と書いてある。

やり方は2つ。最初は **A** がおすすめ(ツールの相性問題がほぼない)。

| | A. Kinoite の ISO を入れて乗り換え | B. qcow2 を直接作る |
|---|---|---|
| 必要なもの | Fedora Kinoite 45 の ISO | ホストに podman と sudo |
| 初回の見た目 | 一度素の Kinoite で起動してから切り替わる | 最初からこのイメージで起動 |
| 向いている用途 | まず動かす | 「まっさらから入れて初回ログイン」の確認、段階3のローカルビルド確認 |

---

## 共通: VM の設定

| 項目 | 設定 | メモ |
|---|---|---|
| ファームウェア | **UEFI**(OVMF) | 作成時に「インストール前に設定をカスタマイズ」→ 概要 → ファームウェア。作ったあとは変えられない |
| チップセット | Q35 | |
| CPU | 4 コア、`host-passthrough` | |
| メモリ | 4096 MiB | 実機の最小構成(4GB)に寄せる。重ければ 6〜8GB に |
| ディスク | virtio、40GB 以上 | |
| ネットワーク | NAT(default)、virtio | |
| ビデオ | **Virtio** | Plasma(Wayland)は QXL より Virtio が安定。3D アクセラレーションはローカルで Spice + OpenGL を使えるときだけ(任意) |

Secure Boot は最初は切っておく(`OVMF_CODE.fd` 系を選ぶ)。Fedora の shim は署名済みなので後で試してもよい。

---

## A. Kinoite の ISO を入れて、このイメージに乗り換える

1. Fedora Kinoite 45 の ISO を公式サイトからダウンロード: <https://fedoraproject.org/atomic-desktops/kinoite/download>
2. virt-manager で「ローカルのインストールメディア」→ ISO を指定 → 上の設定で VM を作ってインストール(ディスクは VM の仮想ディスクだけなので、ホストのディスクには影響しない)
3. 起動してログインしたら、ターミナル(Konsole)で乗り換え。**1回目は署名なし**(まだ公開鍵とポリシーが入っていないため)

   ```bash
   sudo rpm-ostree rebase ostree-unverified-registry:ghcr.io/haoling/chromeoslike:latest
   systemctl reboot
   ```

4. 再起動後、イメージに入ったポリシーと公開鍵を確認してから、**署名検証付き**に切り替える

   ```bash
   ls /etc/pki/containers/                            # haoling_chromeoslike.pub があるはず(ファイル名は未確認、*.pub があればOK)
   grep -A6 'ghcr.io/haoling/chromeoslike' /etc/containers/policy.json   # sigstoreSigned になっていればOK

   sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/haoling/chromeoslike:latest
   systemctl reboot
   ```

   (`bootc` で同じことをするなら `sudo bootc switch --enforce-container-sigpolicy ghcr.io/haoling/chromeoslike:latest`)

5. 後述の「確認」へ

---

## B. qcow2 を直接作って起動する

ホストに podman・openssl・sudo が必要。

```bash
git clone https://github.com/haoling/blue-build-chromeoslike.git
cd blue-build-chromeoslike
./scripts/build-qcow2.sh                                 # ghcr.io の最新ビルドから
# ./scripts/build-qcow2.sh localhost/chromeoslike:latest # 段階3: ローカルビルドから
```

- 中身は [bootc-image-builder](https://github.com/osbuild/bootc-image-builder) を `sudo podman run` で動かしているだけ。オプション(`--rootfs btrfs`、`--use-librepo=True`)は Universal Blue の image-template と同じ
- ユーザー名とパスワードを聞かれる。パスワードはハッシュにして一時ファイルに書き、終わったら消す。リポジトリには残らない
- ディスクサイズは `disk_config/disk.toml`(ルート 40GiB)
- 出力は `output/qcow2/disk.qcow2`(git 管理外)

> bootc-image-builder は upstream で非推奨になり、`image-builder` CLI に統合中([お知らせ](https://osbuild.org/docs/bootc/deprecation-notice/))。今の `quay.io/centos-bootc/bootc-image-builder` は互換のエントリポイントで動き続ける予定なので、ひとまずこれを使う。動かなくなったら `image-builder build --bootc-ref ... qcow2` に移す(移行後のユーザー設定の渡し方は未確認)

### VM を作る

virt-manager なら「既存のディスクイメージをインポート」→ `disk.qcow2` を指定 → 上の設定(UEFI を忘れずに)。

コマンドでやるなら:

```bash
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

### 署名検証付きに切り替える

この方法で入れたシステムは、作ったときのイメージ参照(署名検証なし)を追いかけている。イメージにはもうポリシーと公開鍵が入っているので、初回起動後すぐ切り替えられる。

```bash
rpm-ostree status                       # 今の参照を確認
sudo rpm-ostree rebase ostree-image-signed:docker://ghcr.io/haoling/chromeoslike:latest
systemctl reboot
```

ローカルビルド(`localhost/...`)から作った場合も、同じコマンドで ghcr.io の署名付きイメージに戻せる。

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

## 次(段階1・2)

- 見た目の試行錯誤は VM 内でユーザー設定として直接いじる
- システムデフォルトとして効くかは `sudo bootc usr-overlay` → `./sync.sh`
- VM で `/etc` を変えたところは `sudo ostree admin config-diff` で洗い出す

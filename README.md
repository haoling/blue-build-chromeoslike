# ChromeOS-like Fedora Kinoite &nbsp; [![bluebuild build badge](https://github.com/haoling/blue-build-chromeoslike/actions/workflows/build.yml/badge.svg)](https://github.com/haoling/blue-build-chromeoslike/actions/workflows/build.yml)

Universal Blue の kinoite-main (Fedora 45) をベースにした、ChromeOS 風の見た目と使い心地を目指す個人用 OS イメージ。[BlueBuild](https://blue-build.org/) でビルドしています。

- イメージ: `ghcr.io/haoling/chromeoslike`
- アプリは原則 Flatpak(Chrome / Parsec / Packet)
- 「ChromeOS」は Google LLC の商標です。このプロジェクトは Google とは関係ありません

## 開発メモ

- VM で起動する手順: [docs/vm.md](docs/vm.md)(qcow2 は `scripts/build-qcow2.sh`)
- 見た目の作り込み(段階1): [docs/theme.md](docs/theme.md)(`scripts/theme-dev.sh`)
- `sync.sh`: VM で `sudo bootc usr-overlay` したあと、`files/system/` を `/` に反映して plasmashell を再起動する(`DRY_RUN=1 ./sync.sh` で差分だけ確認)
- ビルドは main へのマージ時・毎日の定期実行・手動実行のみ

## Installation

> [!WARNING]  
> [This is an experimental feature](https://www.fedoraproject.org/wiki/Changes/OstreeNativeContainerStable), try at your own discretion.

To rebase an existing atomic Fedora installation to the latest build:

- First rebase to the unsigned image, to get the proper signing keys and policies installed:
  ```
  bootc switch ghcr.io/haoling/chromeoslike:latest
  ```
- Reboot to complete the rebase:
  ```
  systemctl reboot
  ```
- Then rebase to the signed image, like so:
  ```
  bootc switch --enforce-container-sigpolicy ghcr.io/haoling/chromeoslike:latest
  ```
- Reboot again to complete the installation
  ```
  systemctl reboot
  ```

The `latest` tag will automatically point to the latest build. That build will still always use the Fedora version specified in `recipe.yml`, so you won't get accidentally updated to the next major version.

## ISO

If build on Fedora Atomic, you can generate an offline ISO with the instructions available [here](https://blue-build.org/how-to/generate-iso/#_top). These ISOs cannot unfortunately be distributed on GitHub for free due to large sizes, so for public projects something else has to be used for hosting.

## Verification

These images are signed with [Sigstore](https://www.sigstore.dev/)'s [cosign](https://github.com/sigstore/cosign). You can verify the signature by downloading the `cosign.pub` file from this repo and running the following command:

```bash
cosign verify --key cosign.pub ghcr.io/haoling/chromeoslike
```

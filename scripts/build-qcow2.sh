#!/usr/bin/env bash
# bootc イメージから VM 用のディスクイメージを作る(Linux / WSL2 + podman 用)
#
#   ./scripts/build-qcow2.sh                                 # ghcr.io の最新ビルドから qcow2 を作る
#   TYPE=vmdk ./scripts/build-qcow2.sh                       # VirtualBox 用に vmdk を作る
#   ./scripts/build-qcow2.sh localhost/chromeoslike:latest   # ローカルビルドから作る
#
# - 作業用ユーザー(wheel 所属)を対話で聞いて、ハッシュ化したパスワードだけを
#   一時ファイルに書く。一時ファイルは終了時に消す。リポジトリには何も残らない
# - 出力: ./output/<TYPE>/disk.<TYPE>
# - 書き込むのは ./output と root の podman ストレージだけ(ディスクやパーティションには触らない)
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="${1:-ghcr.io/haoling/chromeoslike:latest}"
BIB_IMAGE="${BIB_IMAGE:-quay.io/centos-bootc/bootc-image-builder:latest}"
TYPE="${TYPE:-qcow2}"       # qcow2(virt-manager) / vmdk(VirtualBox) / raw
ROOTFS="${ROOTFS:-btrfs}"   # Fedora Atomic Desktop は btrfs が標準

for cmd in podman openssl sudo; do
  command -v "$cmd" >/dev/null || { echo "$cmd が見つかりません" >&2; exit 1; }
done
if [[ $EUID -eq 0 ]]; then
  echo "root ではなく普通のユーザーで実行してください(必要なところだけ sudo します)" >&2
  exit 1
fi

read -rp "VM のユーザー名 [${USER}]: " VM_USER
VM_USER="${VM_USER:-$USER}"
read -rsp "パスワード: " PW1; echo
read -rsp "パスワード(確認): " PW2; echo
[[ -n "$PW1" && "$PW1" == "$PW2" ]] || { echo "パスワードが空か、一致しません" >&2; exit 1; }
PW_HASH="$(printf '%s' "$PW1" | openssl passwd -6 -stdin)"
unset PW1 PW2

SSH_KEY_LINE=""
read -rp "SSH 公開鍵のパス(不要なら空 Enter): " SSH_KEY_PATH
if [[ -n "$SSH_KEY_PATH" ]]; then
  SSH_KEY_PATH="${SSH_KEY_PATH/#\~/$HOME}"
  [[ "$SSH_KEY_PATH" == *.pub ]] || { echo "公開鍵(.pub)を指定してください" >&2; exit 1; }
  SSH_KEY_LINE="key = \"$(tr -d '\n' < "$SSH_KEY_PATH")\""
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
CONFIG="$WORK/config.toml"
umask 077
{
  cat disk_config/disk.toml
  echo
  echo '[[customizations.user]]'
  echo "name = \"${VM_USER}\""
  echo "password = \"${PW_HASH}\""
  [[ -n "$SSH_KEY_LINE" ]] && echo "$SSH_KEY_LINE"
  echo 'groups = ["wheel"]'
} > "$CONFIG"

# bootc-image-builder は root の podman ストレージからイメージを読む
if [[ "$IMAGE" == localhost/* ]]; then
  if ! sudo podman image exists "$IMAGE"; then
    echo "root のストレージに $IMAGE がありません。ユーザー側からコピーします"
    podman image scp "$IMAGE" root@localhost::
  fi
else
  sudo podman pull "$IMAGE"
fi

mkdir -p output
sudo podman run --rm -it --privileged --pull=newer --net=host \
  --security-opt label=type:unconfined_t \
  -v "$CONFIG":/config.toml:ro \
  -v "$PWD/output":/output \
  -v /var/lib/containers/storage:/var/lib/containers/storage \
  "$BIB_IMAGE" \
  --type "$TYPE" \
  --rootfs "$ROOTFS" \
  --use-librepo=True \
  "$IMAGE"

sudo chown -R "$(id -u):$(id -g)" output
echo
echo "できた: $(ls "$PWD/output/$TYPE"/disk.* 2>/dev/null || echo "$PWD/output/$TYPE/")"

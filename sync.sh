#!/usr/bin/env bash
# 段階2用:files/system/ を / に反映して plasmashell を再起動する(VM専用)
# 事前に `sudo bootc usr-overlay` で /usr を一時的に書き込み可にしておくこと。
# usr-overlay の変更は再起動で消える。/etc への変更は残るので注意。
set -euo pipefail
cd "$(dirname "$0")"

if ! findmnt -no OPTIONS /usr | grep -qw rw; then
  echo "/usr が読み取り専用です。先に 'sudo bootc usr-overlay' を実行してください" >&2
  exit 1
fi

# --dry-run で差分を見てから本番、にしたい場合は DRY_RUN=1 ./sync.sh
# -O: ディレクトリの時刻は合わせない(/ は読み取り専用なので "failed to set times on /." になる)
RSYNC_OPTS=(-rlptv -O --no-owner --no-group)
[[ "${DRY_RUN:-0}" == 1 ]] && RSYNC_OPTS+=(--dry-run)

# files/system/ をまるごと / に送ると、/ 自体の権限を合わせようとして
# "failed to set permissions on /." で止まる(bootc の / は読み取り専用)。
# なので一段下(etc/ や usr/)ごとに送る
for d in files/system/*/; do
  name=$(basename "$d")
  sudo rsync "${RSYNC_OPTS[@]}" "$d" "/$name/"
done

if [[ "${DRY_RUN:-0}" != 1 ]]; then
  systemctl --user restart plasma-plasmashell.service || true
fi

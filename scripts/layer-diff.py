#!/usr/bin/env python3
"""ghcr.io のイメージ同士で「更新でダウンロードされる量」を見積もる。

並べたイメージ(タグか sha256:... のダイジェスト)を順に比べて、
後のイメージにあって前のイメージにないレイヤーの数と合計サイズを出す。
bootc upgrade が表示する「layers needed: N (サイズ)」とほぼ同じ考え方
(VM にもっと古いレイヤーが残っていれば、実際はこれより少し減ることがある)。

使い方:
  python3 scripts/layer-diff.py 20261205 20261206
  python3 scripts/layer-diff.py --repo ublue-os/kinoite-main 45-20261205 45-20261206

依存は Python 3 の標準ライブラリだけ。公開イメージを匿名で読むのでログイン不要。
マニフェストしか取らないので、通信量は数百 KB 程度。
"""
import argparse
import json
import urllib.request

ACCEPT = ",".join([
    "application/vnd.oci.image.index.v1+json",
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.list.v2+json",
    "application/vnd.docker.distribution.manifest.v2+json",
])


def token(repo):
    url = f"https://ghcr.io/token?scope=repository:{repo}:pull"
    with urllib.request.urlopen(url) as r:
        return json.load(r)["token"]


def manifest(repo, ref, tok, arch="amd64"):
    req = urllib.request.Request(
        f"https://ghcr.io/v2/{repo}/manifests/{ref}",
        headers={"Authorization": f"Bearer {tok}", "Accept": ACCEPT},
    )
    with urllib.request.urlopen(req) as r:
        m = json.load(r)
    if "manifests" in m:  # マルチアーキのインデックスなら amd64 を選ぶ
        digest = next(x["digest"] for x in m["manifests"]
                      if x.get("platform", {}).get("architecture") == arch)
        return manifest(repo, digest, tok, arch)
    return m


def gib(n):
    return f"{n / 2**30:.2f} GiB"


def main():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--repo", default="haoling/chromeoslike")
    p.add_argument("refs", nargs="+", help="古い順に並べたタグかダイジェスト")
    a = p.parse_args()

    tok = token(a.repo)
    prev = None
    for ref in a.refs:
        layers = manifest(a.repo, ref, tok)["layers"]
        total = sum(l["size"] for l in layers)
        biggest = max(l["size"] for l in layers)
        line = f"{ref}: {len(layers)} レイヤー / {gib(total)}(最大 {biggest / 2**20:.0f} MiB)"
        if prev is not None:
            old = {l["digest"] for l in prev}
            new = [l for l in layers if l["digest"] not in old]
            line += f" | 前から増えた分: {len(new)} レイヤー / {gib(sum(l['size'] for l in new))}"
        print(line)
        prev = layers


if __name__ == "__main__":
    main()

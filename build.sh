#!/usr/bin/env bash
# Build the New API frontend with the "interface skin" appearance axis.
#
# Fetches the official QuantumNous/new-api source at a release tag, applies
# patches/frontend-<tag>.patch, then installs dependencies, type-checks, tests
# and builds inside the exact oven/bun image (with digest) pinned by the
# official Dockerfile. Nothing is installed on the host besides git and docker.
#
# 用法 / Usage:
#   ./build.sh <输出目录> [官方标签]
#   ./build.sh ./dist                  # 默认标签 v1.0.0-rc.52
#
# 环境变量 / Environment:
#   FULL_TESTS=1   额外运行前端全量 Vitest（约 1.5 分钟）/ also run the full frontend test suite
#   KEEP_WORK=1    保留临时目录与构建容器以便排查 / keep the temp dir and build container
#
# 输出 / Output: <输出目录>/index.html、<输出目录>/static/…、<输出目录>/.build-meta
# 输出目录已存在时整体替换（新旧 chunk 混放会导致白屏）。

set -euo pipefail

readonly DEFAULT_TAG='v1.0.0-rc.52'
readonly UPSTREAM='https://github.com/QuantumNous/new-api.git'

info() { printf '[INFO] %s\n' "$*"; }
ok() { printf '[OK] %s\n' "$*"; }
err() { printf '[ERROR] %s\n' "$*" >&2; }

if [[ $# -lt 1 || $# -gt 2 ]]; then
  sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
fi
OUT=$1
TAG=${2:-$DEFAULT_TAG}

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PATCH="${HERE}/patches/frontend-${TAG}.patch"
[[ -f $PATCH ]] || { err "找不到补丁 ${PATCH}"; exit 1; }
for cmd in git docker tar; do
  command -v "$cmd" >/dev/null 2>&1 || { err "缺少命令：${cmd}"; exit 1; }
done
docker info >/dev/null 2>&1 || { err "无法连接 Docker 守护进程"; exit 1; }

sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
PATCH_SHA=$(sha256 "$PATCH")

WORK=$(mktemp -d "${TMPDIR:-/tmp}/new-api-site-skins.XXXXXX")
CONTAINER="new-api-site-skins-build-$$"
cleanup() {
  if [[ -n ${KEEP_WORK:-} ]]; then
    info "保留：${WORK}，容器 ${CONTAINER}"
  else
    docker rm -f "$CONTAINER" >/dev/null 2>&1 || true
    rm -rf "$WORK"
  fi
}
trap cleanup EXIT

info "获取官方源码 ${TAG}"
git clone -q --depth 1 --branch "$TAG" "$UPSTREAM" "${WORK}/src"
COMMIT=$(git -C "${WORK}/src" rev-parse HEAD)
info "官方提交 ${COMMIT}"

info "应用补丁 $(basename "$PATCH")（SHA-256 ${PATCH_SHA}）"
git -C "${WORK}/src" apply --check "$PATCH"
git -C "${WORK}/src" apply "$PATCH"

# 与官方 Dockerfile 第一阶段相同的镜像（含摘要）
IMAGE=$(sed -n 's/^FROM \(oven\/bun:[^ ]*\) AS builder$/\1/p' "${WORK}/src/Dockerfile")
[[ -n $IMAGE ]] || { err "没能从官方 Dockerfile 读出 bun 镜像"; exit 1; }
info "构建镜像 ${IMAGE}"

TAR_CREATE=(tar)
if tar --version 2>/dev/null | grep -q bsdtar; then
  TAR_CREATE+=(--no-xattrs --no-mac-metadata)
fi

docker create --name "$CONTAINER" -w /build/web "$IMAGE" sleep infinity >/dev/null
docker start "$CONTAINER" >/dev/null
# web/ 与 VERSION 是前端构建的全部输入；全量测试还需要仓库根的 pkg/billingexpr/testdata
COPYFILE_DISABLE=1 "${TAR_CREATE[@]}" -C "${WORK}/src" -cf - web VERSION pkg/billingexpr/testdata |
  docker exec -i "$CONTAINER" sh -c 'mkdir -p /build && tar -C /build -xf -'

run() { # 名称 命令
  local name=$1; shift
  info "$name"
  if ! docker exec "$CONTAINER" sh -c "$*" >"${WORK}/step.log" 2>&1; then
    tail -30 "${WORK}/step.log" >&2
    err "${name} 失败"
    exit 1
  fi
}

run "安装依赖（bun install --frozen-lockfile）" 'bun install --frozen-lockfile'
run "类型检查（tsc -b）" 'bunx tsc -b --pretty false'
run "外观相关测试" 'bunx vitest run src/context/__tests__'
if [[ -n ${FULL_TESTS:-} ]]; then
  run "前端全量测试" 'bunx vitest run'
  grep -E 'Test Files|Tests ' "${WORK}/step.log" || true
fi
# shellcheck disable=SC2016 # $(cat …) 要在容器内展开
run "构建前端" 'DISABLE_ESLINT_PLUGIN=true VITE_REACT_APP_VERSION=$(cat /build/VERSION) bun run build'

mkdir -p "${WORK}/dist"
docker exec "$CONTAINER" tar -C /build/web/dist -cf - . | tar -C "${WORK}/dist" -xf -
[[ -f "${WORK}/dist/index.html" && -d "${WORK}/dist/static" ]] || { err "产物缺少 index.html 或 static/"; exit 1; }
grep -q 'data-theme-skin' "${WORK}/dist/static/css/"*.css || { err "产物 CSS 中没有 data-theme-skin"; exit 1; }
{
  printf 'tag=%s\n' "$TAG"
  printf 'commit=%s\n' "$COMMIT"
  printf 'patch=%s\n' "$PATCH_SHA"
  printf 'image=%s\n' "$IMAGE"
  printf 'built=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
} >"${WORK}/dist/.build-meta"

if [[ -e $OUT ]]; then
  [[ -f "${OUT}/index.html" || -d "${OUT}/static" ]] || { err "输出目录 ${OUT} 已存在且不像构建产物，换一个目录"; exit 1; }
  rm -rf "${OUT:?}"
fi
mkdir -p "$(dirname "$OUT")"
cp -R "${WORK}/dist" "$OUT"
ok "已输出到 ${OUT}/（主包 $(grep -o 'index\.[0-9a-f]*\.js' "${OUT}/index.html" | head -1)）"

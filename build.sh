#!/usr/bin/env bash
# 构建带「界面风格」参数轴的 New API 前端。
#
# 获取官方标签并核对登记的上游提交，应用 patches/frontend-<标签>.patch，
# 在官方 Dockerfile 固定摘要的 bun 镜像内安装依赖、类型检查、测试并构建。
# 输出符合 release/schema.json 的 JSON 发布清单，逐文件记录 SHA-256。
# 宿主机依赖 git、docker、tar、python3 和 sha256sum 或 shasum。
#
# 用法：
#   ./build.sh <输出目录> [官方标签]
#   ./build.sh ./dist                  # 默认标签 v1.0.0-rc.52
#
# 环境变量：
#   FULL_TESTS=1   额外运行前端全量 Vitest（约 1.5 分钟）
#   KEEP_WORK=1    保留临时目录与构建容器以便排查
#
# 输出： <输出目录>/index.html、<输出目录>/static/…、<输出目录>/.build-meta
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
[[ $TAG =~ ^[a-zA-Z0-9._-]+$ ]] || { err "标签格式无效"; exit 2; }
# 与登记的官方提交绑定；标签被移动或新标签未登记时拒绝构建。
case $TAG in
  v1.0.0-rc.52) EXPECTED_COMMIT=04dfcbb7128982d78b63a2ecb15f6d20c7305f44 ;;
  *) err "标签 ${TAG} 未登记预期提交，拒绝构建；先登记它对应的上游提交"; exit 1 ;;
esac

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
MANIFEST="${HERE}/release/manifest.py"
LOCK="${HERE}/.cache/site-theme-build.lock"
command -v python3 >/dev/null 2>&1 || { err "缺少命令：python3"; exit 1; }
LOCK=$(python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$LOCK")
if [[ ${_SITE_THEME_BUILD_LOCK:-} != "$LOCK" ]]; then
  exec python3 "$MANIFEST" lock-run "$LOCK" bash "${BASH_SOURCE[0]}" "$@"
fi
OUT=$(python3 -c 'import os,sys; print(os.path.abspath(sys.argv[1]))' "$OUT")
PATCH="${HERE}/patches/frontend-${TAG}.patch"
[[ -f $PATCH ]] || { err "找不到补丁 ${PATCH}"; exit 1; }
for cmd in git docker tar; do
  command -v "$cmd" >/dev/null 2>&1 || { err "缺少命令：${cmd}"; exit 1; }
done
if ! command -v sha256sum >/dev/null 2>&1 && ! command -v shasum >/dev/null 2>&1; then
  err "缺少命令：sha256sum 或 shasum"
  exit 1
fi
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
if [[ $COMMIT != "$EXPECTED_COMMIT" ]]; then
  err "标签 ${TAG} 指向 ${COMMIT}，与登记的 ${EXPECTED_COMMIT} 不符，拒绝构建"
  exit 1
fi
ok "源码提交核对通过：${COMMIT}"

info "应用补丁 $(basename "$PATCH")（SHA-256 ${PATCH_SHA}）"
git -C "${WORK}/src" apply --check "$PATCH"
git -C "${WORK}/src" apply "$PATCH"

# 与官方 Dockerfile 第一阶段相同的镜像（含摘要）
IMAGE=$(sed -n 's/^FROM \(oven\/bun:[^ ]*\) AS builder$/\1/p' "${WORK}/src/Dockerfile")
[[ $IMAGE =~ ^oven/bun:[^[:space:]]+@sha256:[a-f0-9]{64}$ ]] || {
  err "没能从官方 Dockerfile 读出固定摘要的 bun 镜像"
  exit 1
}
LOCK_SHA=$(sha256 "${WORK}/src/web/bun.lock")
INPUTS=$(python3 "$MANIFEST" inputs "$TAG" "$COMMIT" "$PATCH_SHA" "$IMAGE" "$LOCK_SHA" "${BASH_SOURCE[0]}")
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
run "类型检查（tsc -b）" 'bunx tsc -b --force --pretty false'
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
# 所有必要检查通过才生成 passed 清单；文件清单不含 .build-meta 自身。
python3 "$MANIFEST" write "${WORK}/dist" "$INPUTS" passed
# 持锁在目标父目录暂存并整体替换，失败时恢复旧产物。
python3 "$MANIFEST" publish "${WORK}/dist" "$OUT"

ok "已输出到 ${OUT}/（主包 $(grep -o 'index\.[0-9a-f]*\.js' "${OUT}/index.html" | head -1)）"

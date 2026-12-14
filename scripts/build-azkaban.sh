#!/usr/bin/env bash
# 从 Azkaban 3.84.4 官方源码包构建 azkaban-solo-server 分发包
# 产物: packages/azkaban-solo-server-3.84.4.tar.gz
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG="$ROOT/packages"
WORK="$ROOT/build/azkaban"
SRC="$WORK/src"
RUNNER="$WORK/runner"
GRADLE_HOME="$WORK/gradle-4.6"
CACHE="$WORK/gradle-home"
OUT="$PKG/azkaban-solo-server-3.84.4.tar.gz"
BUILDER_IMAGE="${AZKABAN_BUILDER_IMAGE:-bigdata/eclipse-temurin:8-jdk}"

if [ -s "$OUT" ] && [ "${FORCE:-0}" != "1" ]; then
  echo "[跳过] $OUT 已存在"
  exit 0
fi
for f in azkaban-3.84.4-source.tar.gz gradle-4.6-all.zip; do
  [ -s "$PKG/$f" ] || { echo "缺少 $PKG/$f，请先运行 scripts/download-packages.sh"; exit 1; }
done

# 若本地没有构建镜像，则通过 Docker 镜像代理拉取 eclipse-temurin:8-jdk
if ! docker image inspect "$BUILDER_IMAGE" >/dev/null 2>&1; then
  for src in gh-proxy.org/docker/library/eclipse-temurin:8-jdk eclipse-temurin:8-jdk; do
    if timeout 300 docker pull "$src"; then
      docker tag "$src" "$BUILDER_IMAGE"
      break
    fi
  done
fi
docker image inspect "$BUILDER_IMAGE" >/dev/null 2>&1 || { echo "无法获取构建镜像 $BUILDER_IMAGE"; exit 1; }

rm -rf "$SRC" "$GRADLE_HOME"
mkdir -p "$SRC" "$RUNNER" "$GRADLE_HOME" "$CACHE"
# 解压源码包到独立的空目录
tar -xzf "$PKG/azkaban-3.84.4-source.tar.gz" -C "$SRC" --strip-components=1
# 解压 Gradle 4.6（JDK8 兼容）
unzip -q -o "$PKG/gradle-4.6-all.zip" -d "$WORK"
[ -x "$GRADLE_HOME/bin/gradle" ] || { echo "Gradle 解压失败"; exit 1; }
# 打补丁（版本号固定 3.84.4，去掉非必要插件）
python3 -I "$ROOT/scripts/patch-azkaban.py" "$SRC/build.gradle" "$SRC/azkaban-web-server/build.gradle"

echo "[构建] Azkaban 3.84.4 solo-server（首次构建需下载 Gradle 依赖，约 5-15 分钟）..."
PROXY_ARGS=()
if [ -n "${HTTPS_PROXY:-}" ]; then
  phost="$(echo "$HTTPS_PROXY" | sed -E 's#^[a-z]+://##; s#:.*##')"
  pport="$(echo "$HTTPS_PROXY" | sed -E 's#.*:##')"
  PROXY_ARGS=(-e GRADLE_OPTS="-Dhttp.proxyHost=$phost -Dhttp.proxyPort=$pport -Dhttps.proxyHost=$phost -Dhttps.proxyPort=$pport")
fi
# 构建脚本的工作目录是空目录 /runner，源码通过 -p 参数传入；源码在容器内复制一份再编译
docker run --rm --network host \
  -e GRADLE_USER_HOME=/gradle-home \
  "${PROXY_ARGS[@]}" \
  -v "$SRC:/src:ro" \
  -v "$PKG:/packages:ro" \
  -v "$RUNNER:/runner" \
  -v "$GRADLE_HOME:/opt/gradle-4.6:ro" \
  -v "$ROOT/scripts/azkaban-init.gradle:/tmp/init.gradle:ro" \
  -v "$CACHE:/gradle-home" \
  -w /runner \
  "$BUILDER_IMAGE" \
  bash -c 'set -euo pipefail
    rm -rf /runner/work /runner/azkaban-solo-server-3.84.4.tar.gz
    cp -a /src /runner/work
    chmod -R u+w /runner/work
    mkdir -p /opt/node && tar -xzf /packages/node-v8.10.0-linux-x64.tar.gz -C /opt/node --strip-components=1
    export PATH=/opt/node/bin:$PATH
    export NPM_CONFIG_REGISTRY=https://mirrors.huaweicloud.com/repository/npm/
    /opt/gradle-4.6/bin/gradle --no-daemon -I /tmp/init.gradle -p /runner/work :azkaban-solo-server:installDist
    tar -czf /runner/azkaban-solo-server-3.84.4.tar.gz -C /runner/work/azkaban-solo-server/build/install azkaban-solo-server' \
  > "$WORK/build.log" 2>&1 || { echo "Azkaban 构建失败，日志末尾："; tail -40 "$WORK/build.log"; exit 1; }

cp -f "$RUNNER/azkaban-solo-server-3.84.4.tar.gz" "$OUT"
echo "[完成] $OUT ($(du -h "$OUT" | cut -f1))"

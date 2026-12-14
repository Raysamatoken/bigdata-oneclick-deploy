#!/usr/bin/env bash
# 楚怡杯大数据应用开发赛项 —— Docker 一键部署脚本
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

if [ -f "$ROOT/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$ROOT/.env"
  set +a
fi
IMAGE_NAME="${IMAGE_NAME:-bigdata-node:3.0}"
BASE_IMAGE="${BASE_IMAGE:-bigdata/centos7:7.9.2009}"
BUILDER_IMAGE="${AZKABAN_BUILDER_IMAGE:-bigdata/eclipse-temurin:8-jdk}"
HEALTH_TIMEOUT="${HEALTH_TIMEOUT:-900}"

log()  { printf '\033[1;32m[deploy]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[deploy]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[deploy]\033[0m %s\n' "$*" >&2; exit 1; }

need_cmd() { command -v "$1" >/dev/null 2>&1 || die "缺少命令: $1"; }
compose() { docker compose -f "$ROOT/docker-compose.yml" "$@"; }

check_prereq() {
  need_cmd docker
  need_cmd curl
  docker info >/dev/null 2>&1 || die "无法访问 Docker 守护进程（请确认当前用户在 docker 组）"
  docker compose version >/dev/null 2>&1 || die "缺少 docker compose 插件"
  local avail
  avail="$(df -BG --output=avail "$ROOT" | tail -1 | tr -dc '0-9')"
  if [ "${avail:-0}" -lt 25 ]; then
    warn "当前磁盘可用约 ${avail}GB，构建镜像并保存安装包建议至少预留 25GB"
  fi
}

ensure_base_image() {
  if docker image inspect "$BASE_IMAGE" >/dev/null 2>&1; then return 0; fi
  log "拉取 CentOS 7 基础镜像（优先 Docker 镜像代理）..."
  local src
  for src in \
    "gh-proxy.org/docker/centos:7.9.2009" \
    "docker.m.daocloud.io/library/centos:7.9.2009" \
    "docker.1ms.run/library/centos:7.9.2009" \
    "docker.io/library/centos:7.9.2009"; do
    log "  docker pull $src"
    if timeout 240 docker pull "$src"; then
      docker tag "$src" "$BASE_IMAGE"
      return 0
    fi
    warn "  从 $src 拉取失败/超时，尝试下一个源"
  done
  die "无法拉取 CentOS 7 基础镜像"
}

ensure_builder_image() {
  if docker image inspect "$BUILDER_IMAGE" >/dev/null 2>&1; then return 0; fi
  log "拉取 Azkaban 构建镜像 eclipse-temurin:8-jdk ..."
  local src
  for src in "gh-proxy.org/docker/library/eclipse-temurin:8-jdk" "eclipse-temurin:8-jdk"; do
    if timeout 240 docker pull "$src"; then
      docker tag "$src" "$BUILDER_IMAGE"
      return 0
    fi
  done
  die "无法拉取 eclipse-temurin:8-jdk 构建镜像"
}

ensure_packages() {
  log "检查/下载组件安装包（华为云镜像，已存在的会跳过）..."
  bash "$ROOT/scripts/download-packages.sh"
}

ensure_node_image() {
  local force="${1:-0}"
  if [ "$force" != "1" ] && docker image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
    log "节点镜像 $IMAGE_NAME 已存在（如需重建请执行 ./deploy.sh build --force）"
    return 0
  fi
  ensure_packages
  ensure_builder_image
  log "构建 Azkaban 3.84.4 solo-server（已构建则跳过）..."
  bash "$ROOT/scripts/build-azkaban.sh"
  ensure_base_image
  log "构建节点镜像 $IMAGE_NAME（解压并集成全部大数据组件，通常需要 3-6 分钟）..."
  DOCKER_BUILDKIT=0 docker build \
    --build-arg "BASE_IMAGE=$BASE_IMAGE" \
    -t "$IMAGE_NAME" "$ROOT"
  log "节点镜像构建完成"
}

wait_healthy() {
  log "等待三个节点启动完成（首次启动需要 2-5 分钟：ZK -> HDFS -> YARN/Kafka -> Hive/HBase/...）..."
  local deadline=$((SECONDS + HEALTH_TIMEOUT)) last=""
  while [ $SECONDS -lt $deadline ]; do
    local line="" all_ok=1
    local c st
    for c in master slave1 slave2; do
      st="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "bigdata-$c" 2>/dev/null || echo missing)"
      line="$line ${c}=${st}"
      [ "$st" = "healthy" ] || all_ok=0
    done
    if [ "$line" != "$last" ]; then
      log "节点健康状态:$line"
      last="$line"
    fi
    if [ $all_ok -eq 1 ]; then
      log "全部节点已就绪"
      return 0
    fi
    sleep 5
  done
  warn "等待超时（${HEALTH_TIMEOUT}s）。诊断命令："
  warn "  docker logs --tail 100 bigdata-master"
  warn "  docker exec -it bigdata-master bash"
  return 1
}

cmd_up() {
  local do_verify=1
  while [ $# -gt 0 ]; do
    case "$1" in
      --skip-verify) do_verify=0 ;;
      --rebuild) FORCE_REBUILD=1 ;;
      *) die "未知参数: $1" ;;
    esac
    shift
  done
  check_prereq
  ensure_packages
  ensure_builder_image
  ensure_node_image "${FORCE_REBUILD:-0}"
  ensure_base_image
  log "启动三节点集群容器（master / slave1 / slave2）..."
  compose up -d
  if ! wait_healthy; then
    die "集群启动未在限定时间内完成，请查看日志后重试 ./deploy.sh status 或 ./deploy.sh logs"
  fi
  if [ "$do_verify" -eq 1 ]; then
    log "执行可用性验证..."
    bash "$ROOT/scripts/verify.sh" || { warn "部分验证项未通过，详见上方输出"; exit 1; }
  fi
  log "部署完成！常用入口见 ./deploy.sh help 或 README.md"
}

cmd_build() {
  local force=0
  [ "${1:-}" = "--force" ] && force=1
  check_prereq
  ensure_node_image "$force"
  log "镜像构建完成: $IMAGE_NAME"
}

cmd_start()  { check_prereq; compose start; wait_healthy; }
cmd_stop()   { check_prereq; log "停止集群容器（保留数据卷与容器）..."; compose stop; }
cmd_down()   { check_prereq; log "移除集群容器与网络（保留数据卷）..."; compose down; }
cmd_destroy() {
  check_prereq
  local yes=0 arg
  for arg in "$@"; do
    case "$arg" in --yes|-y) yes=1 ;; esac
  done
  if [ "$yes" -ne 1 ]; then
    read -r -p "将删除三个容器、网络以及全部数据卷（HDFS/MySQL/ClickHouse 等数据都会丢失），确认? [y/N] " ans
    [ "$ans" = "y" ] || [ "$ans" = "Y" ] || { log "已取消"; exit 0; }
  fi
  compose down -v --remove-orphans
  log "已删除集群容器、网络与数据卷"
}

cmd_status() {
  check_prereq
  log "容器状态:"
  compose ps
  local n
  for n in master slave1 slave2; do
    if docker ps --format '{{.Names}}' | grep -qx "bigdata-$n"; then
      echo "--- bigdata-$n 端口状态 ---"
      docker exec "bigdata-$n" bash /opt/bigdata-deploy/scripts/services.sh status 2>/dev/null || true
    fi
  done
}

cmd_logs() {
  check_prereq
  if [ $# -gt 0 ]; then compose logs -f --tail=200 "$1"; else compose logs -f --tail=100; fi
}

cmd_exec() {
  check_prereq
  local node="${1:-master}"
  shift || true
  case "$node" in master|slave1|slave2) ;; *) die "节点必须是 master / slave1 / slave2" ;; esac
  if [ $# -gt 0 ]; then
    docker exec -it "bigdata-$node" "$@"
  else
    docker exec -it "bigdata-$node" bash -l
  fi
}

cmd_verify() { bash "$ROOT/scripts/verify.sh"; }

cmd_help() {
  cat <<'USAGE'
楚怡杯大数据应用开发赛项 Docker 一键部署脚本

用法: ./deploy.sh <命令> [参数]

命令:
  up [--skip-verify] [--rebuild]   一键部署（下载安装包 -> 构建镜像 -> 启动三节点集群 -> 验证）
  build [--force]                  只准备安装包/构建镜像
  verify                           对已运行的集群做组件可用性验证
  status                           查看容器与各节点端口状态
  logs [master|slave1|slave2]      查看容器日志
  exec <master|slave1|slave2> [cmd] 进入节点容器（默认 bash）
  start                            启动已停止的集群容器
  stop                             停止集群容器（保留容器与数据）
  down                             删除容器与网络（保留数据卷）
  destroy [--yes]                  彻底删除容器、网络与数据卷
  help                             显示本帮助

SSH 登录（密码均为 123456）:
  ssh -p 2222 root@127.0.0.1   # master
  ssh -p 2223 root@127.0.0.1   # slave1
  ssh -p 2224 root@127.0.0.1   # slave2
USAGE
}

case "${1:-up}" in
  up)      shift; cmd_up "$@" ;;
  build)   shift; cmd_build "$@" ;;
  verify)  shift; cmd_verify ;;
  status)  shift; cmd_status ;;
  logs)    shift; cmd_logs "$@" ;;
  exec)    shift; cmd_exec "$@" ;;
  start)   shift; cmd_start ;;
  stop)    shift; cmd_stop ;;
  down)    shift; cmd_down ;;
  destroy) shift; cmd_destroy "$@" ;;
  help|-h|--help) cmd_help ;;
  *) die "未知命令: $1（执行 ./deploy.sh help 查看帮助）" ;;
esac

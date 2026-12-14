#!/bin/bash
# 容器内通用函数库

log() {
  echo "[$(date '+%F %T')] [${NODE_HOST:-unknown}] $*"
}

# 读取 /etc/profile 中的环境变量（/etc/profile.d/bigdata.sh）
load_env() {
  set +u
  # shellcheck disable=SC1091
  source /etc/profile >/dev/null 2>&1 || true
  set -u
}

# 当前节点容器固定 IPv4 地址（与 docker-compose.yml 保持一致）
node_ip() {
  case "${NODE_HOST:-$(hostname)}" in
    master) echo 172.30.0.10 ;;
    slave1) echo 172.30.0.11 ;;
    slave2) echo 172.30.0.12 ;;
    *) getent ahostsv4 "$(hostname)" | awk 'NR==1{print $1}' ;;
  esac
}

# 判断本机端口是否已监听（连接本节点的 IPv4 地址，兼容仅绑定节点 IP 的服务）
port_open() {
  local port="$1" ip
  ip="$(node_ip)"
  timeout 2 bash -c "exec 3<>/dev/tcp/${ip}/${port}" >/dev/null 2>&1
}

# 等待本机/远端端口可连接: wait_for_port <host> <port> <timeout_seconds>
wait_for_port() {
  local host="$1" port="$2" tmo="${3:-120}"
  local deadline=$((SECONDS + tmo))
  while [ $SECONDS -lt $deadline ]; do
    if timeout 2 bash -c "exec 3<>/dev/tcp/${host}/${port}" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  log "等待端口超时: ${host}:${port} (${tmo}s)"
  return 1
}

wait_for_http() {
  local url="$1" tmo="${2:-120}"
  local deadline=$((SECONDS + tmo))
  while [ $SECONDS -lt $deadline ]; do
    if curl -fsS --max-time 3 "$url" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  log "等待 HTTP 服务超时: ${url} (${tmo}s)"
  return 1
}

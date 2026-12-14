#!/bin/bash
# 容器主进程：启动 SSH -> 首次配置渲染 -> 按角色启动集群服务 -> 保活
set -uo pipefail
NODE_HOST="$(hostname)"
. /opt/bigdata-deploy/scripts/lib.sh

on_term() {
  log "收到停止信号，开始停止服务..."
  /opt/bigdata-deploy/scripts/services.sh stop-all || true
  exit 0
}
trap on_term TERM INT

rm -f /run/bigdata-ready
mkdir -p /data/logs /data/run /var/run/sshd

# 启动 SSH 服务（竞赛样题要求可通过 SSH 登录容器）
/usr/sbin/sshd

# 首次启动时渲染配置文件（写入容器可写层，重启容器不覆盖已配置内容）
/opt/bigdata-deploy/scripts/bootstrap.sh configure

# 按节点角色启动组件（顺序：ZK -> MySQL/HDFS -> YARN/Kafka -> Hive/HBase/...）
/opt/bigdata-deploy/scripts/services.sh start-all

# 保活并响应停止信号
while true; do
  sleep 30 &
  wait $! || true
done

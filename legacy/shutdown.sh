#!/bin/bash
# =============================================================================
# 脚本名称: shutdown.sh
# 功能描述: 一键停止所有大数据服务
# 运行方式: sudo bash shutdown.sh
# =============================================================================

set -euo pipefail

# 日志函数
log_info() {
    echo "[INFO] [$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

log_error() {
    echo "[ERROR] [$(date '+%Y-%m-%d %H:%M:%S')] $*" >&2
}

log_warn() {
    echo "[WARN] [$(date '+%Y-%m-%d %H:%M:%S')] $*"
}

# 环境变量（与 install_bigdata.sh 保持一致）
INSTALL_DIR="/opt/bigdata"
HADOOP_VERSION="3.1.3"
HIVE_VERSION="3.1.2"
HBASE_VERSION="2.2.7"
ZOOKEEPER_VERSION="3.6.4"
KAFKA_VERSION="3.2.3"
FLINK_VERSION="1.15.4"

HADOOP_HOME="${INSTALL_DIR}/hadoop-${HADOOP_VERSION}"
HIVE_HOME="${INSTALL_DIR}/apache-hive-${HIVE_VERSION}-bin"
HBASE_HOME="${INSTALL_DIR}/hbase-${HBASE_VERSION}"
ZOOKEEPER_HOME="${INSTALL_DIR}/apache-zookeeper-${ZOOKEEPER_VERSION}-bin"
KAFKA_HOME="${INSTALL_DIR}/kafka_2.12-${KAFKA_VERSION}"
FLINK_HOME="${INSTALL_DIR}/flink-${FLINK_VERSION}"
JAVA_HOME="/usr/lib/jvm/temurin-8-jdk-amd64"
MYSQL_CONTAINER_NAME="mysql57"

# 检查端口是否已占用
check_port() {
    local port="$1"
    if ss -tlnp | grep -q ":${port} "; then
        return 0
    fi
    return 1
}

# 检查 root 权限
if [ "$(id -u)" -ne 0 ]; then
    log_error "请使用 root 权限运行: sudo bash $0"
    exit 1
fi

echo "============================================================"
echo "  一键停止大数据服务"
echo "  停止顺序: Flink -> Kafka -> HBase -> Hive -> YARN -> HDFS -> MySQL -> ZooKeeper"
echo "============================================================"
echo ""

# 设置环境变量
export JAVA_HOME="$JAVA_HOME"
export HADOOP_HOME="$HADOOP_HOME"
export HIVE_HOME="$HIVE_HOME"
export HBASE_HOME="$HBASE_HOME"
export ZOOKEEPER_HOME="$ZOOKEEPER_HOME"
export KAFKA_HOME="$KAFKA_HOME"
export FLINK_HOME="$FLINK_HOME"
export HADOOP_CONF_DIR="${HADOOP_HOME}/etc/hadoop"
export PATH="${JAVA_HOME}/bin:${HADOOP_HOME}/bin:${HADOOP_HOME}/sbin:${HIVE_HOME}/bin:${HBASE_HOME}/bin:${ZOOKEEPER_HOME}/bin:${KAFKA_HOME}/bin:${FLINK_HOME}/bin:${PATH}"

# source /etc/profile 2>/dev/null || true

# 1. 停止 Flink
log_info "[1/8] 停止 Flink..."
if check_port 8081; then
    "${FLINK_HOME}/bin/stop-cluster.sh" 2>/dev/null || true
    log_info "Flink 已停止"
else
    log_info "Flink 未在运行，跳过"
fi

# 2. 停止 Kafka
log_info "[2/8] 停止 Kafka..."
if check_port 9092; then
    "${KAFKA_HOME}/bin/kafka-server-stop.sh" 2>/dev/null || true
    sleep 3
    # 如果 kafka-server-stop.sh 失败，尝试 kill
    if check_port 9092; then
        pkill -f "kafka.Kafka" 2>/dev/null || true
        sleep 2
    fi
    log_info "Kafka 已停止"
else
    log_info "Kafka 未在运行，跳过"
fi

# 3. 停止 HBase
log_info "[3/8] 停止 HBase..."
if check_port 16010; then
    "${HBASE_HOME}/bin/stop-hbase.sh" 2>/dev/null || true
    sleep 5
    log_info "HBase 已停止"
else
    log_info "HBase 未在运行，跳过"
fi

# 4. 停止 Hive Metastore
log_info "[4/8] 停止 Hive Metastore..."
HIVE_PID=$(pgrep -f "HiveMetaStore" 2>/dev/null || true)
if [ -n "$HIVE_PID" ]; then
    kill "$HIVE_PID" 2>/dev/null || true
    sleep 3
    # 强制 kill 如果还在运行
    if pgrep -f "HiveMetaStore" >/dev/null 2>&1; then
        kill -9 "$HIVE_PID" 2>/dev/null || true
    fi
    log_info "Hive Metastore 已停止"
else
    log_info "Hive Metastore 未在运行，跳过"
fi

# 5. 停止 YARN
log_info "[5/8] 停止 YARN..."
if check_port 8088; then
    stop-yarn.sh 2>/dev/null || true
    sleep 3
    log_info "YARN 已停止"
else
    log_info "YARN 未在运行，跳过"
fi

# 6. 停止 HDFS
log_info "[6/8] 停止 HDFS..."
if check_port 9870; then
    stop-dfs.sh 2>/dev/null || true
    sleep 3
    log_info "HDFS 已停止"
else
    log_info "HDFS 未在运行，跳过"
fi

# 7. 停止 MySQL
log_info "[7/8] 停止 MySQL..."
if systemctl is-active --quiet mysql; then
    sudo systemctl stop mysql 2>/dev/null || true
    log_info "MySQL 已停止"
else
    log_info "MySQL 未在运行，跳过"
fi

# 8. 停止 ZooKeeper
log_info "[8/8] 停止 ZooKeeper..."
if check_port 2181; then
    "${ZOOKEEPER_HOME}/bin/zkServer.sh" stop 2>/dev/null || true
    sleep 3
    log_info "ZooKeeper 已停止"
else
    log_info "ZooKeeper 未在运行，跳过"
fi

echo ""
echo "============================================================"
echo "  所有服务已停止！"
echo "============================================================"
echo ""
echo "  服务状态:"
echo "    ZooKeeper:            $(check_port 2181 && echo '仍在运行' || echo '已停止')"
echo "    MySQL:              $(systemctl is-active mysql 2>/dev/null && echo '仍在运行' || echo '已停止')"
echo "    HDFS NameNode:        $(check_port 9870 && echo '仍在运行' || echo '已停止')"
echo "    YARN ResourceManager: $(check_port 8088 && echo '仍在运行' || echo '已停止')"
echo "    Hive Metastore:       $(pgrep -f HiveMetaStore >/dev/null 2>&1 && echo '仍在运行' || echo '已停止')"
echo "    HBase Master:         $(check_port 16010 && echo '仍在运行' || echo '已停止')"
echo "    Kafka Broker:         $(check_port 9092 && echo '仍在运行' || echo '已停止')"
echo "    Flink Dashboard:      $(check_port 8081 && echo '仍在运行' || echo '已停止')"
echo "============================================================"

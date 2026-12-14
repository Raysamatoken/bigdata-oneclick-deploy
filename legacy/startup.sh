#!/bin/bash
# =============================================================================
# 脚本名称: startup.sh
# 功能描述: 一键启动所有大数据服务
# 运行方式: sudo bash startup.sh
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
HOSTNAME_BIGDATA="bigdata-node1"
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

# 等待端口就绪
wait_for_port() {
    local port="$1"
    local service="$2"
    local max_wait="${3:-60}"
    local waited=0

    while [ $waited -lt $max_wait ]; do
        if check_port "$port"; then
            log_info "$service (端口 $port) 已就绪"
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done

    log_warn "$service (端口 $port) 在 ${max_wait} 秒内未就绪，请手动检查"
    return 1
}

# 检查 root 权限
if [ "$(id -u)" -ne 0 ]; then
    log_error "请使用 root 权限运行: sudo bash $0"
    exit 1
fi

echo "============================================================"
echo "  一键启动大数据服务"
echo "  启动顺序: ZooKeeper -> MySQL -> HDFS -> YARN -> Hive -> HBase -> Kafka -> Flink"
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

# 1. 启动 ZooKeeper
log_info "[1/8] 启动 ZooKeeper..."
if check_port 2181; then
    log_info "ZooKeeper 已在运行 (端口 2181)，跳过"
else
    "${ZOOKEEPER_HOME}/bin/zkServer.sh" start
    sleep 3
    if check_port 2181; then
        log_info "ZooKeeper 启动成功"
    else
        log_warn "ZooKeeper 启动可能失败，请检查日志"
    fi
fi

# 2. 启动 MySQL
log_info "[2/8] 启动 MySQL..."
if systemctl is-active --quiet mysql; then
    log_info "MySQL 已在运行，跳过"
else
    sudo systemctl start mysql 2>/dev/null || true
    sleep 3
    if systemctl is-active --quiet mysql; then
        log_info "MySQL 启动成功"
    else
        log_error "MySQL 启动失败"
        exit 1
    fi
fi

# 3. 启动 HDFS
log_info "[3/8] 启动 HDFS..."
if check_port 9870; then
    log_info "HDFS NameNode 已在运行 (端口 9870)，跳过"
else
    start-dfs.sh
    sleep 5
    wait_for_port 9870 "HDFS NameNode" 30
fi

# 4. 启动 YARN
log_info "[4/8] 启动 YARN..."
if check_port 8088; then
    log_info "YARN ResourceManager 已在运行 (端口 8088)，跳过"
else
    start-yarn.sh
    sleep 5
    wait_for_port 8088 "YARN ResourceManager" 30
fi

# 5. 启动 Hive Metastore
log_info "[5/8] 启动 Hive Metastore..."
if check_port 9083; then
    log_info "Hive Metastore 已在运行 (端口 9083)，跳过"
else
    nohup "${HIVE_HOME}/bin/hive" --service metastore > /tmp/hive-metastore.log 2>&1 &
    sleep 10
    wait_for_port 9083 "Hive Metastore" 60
fi

# 6. 启动 HBase
log_info "[6/8] 启动 HBase..."
if check_port 16010; then
    log_info "HBase Master 已在运行 (端口 16010)，跳过"
else
    "${HBASE_HOME}/bin/start-hbase.sh"
    sleep 5
    wait_for_port 16010 "HBase Master" 30
fi

# 7. 启动 Kafka
log_info "[7/8] 启动 Kafka..."
if check_port 9092; then
    log_info "Kafka Broker 已在运行 (端口 9092)，跳过"
else
    nohup "${KAFKA_HOME}/bin/kafka-server-start.sh" -daemon "${KAFKA_HOME}/config/server.properties"
    sleep 5
    wait_for_port 9092 "Kafka Broker" 30
fi

# 8. 启动 Flink
log_info "[8/8] 启动 Flink..."
if check_port 8081; then
    log_info "Flink JobManager 已在运行 (端口 8081)，跳过"
else
    "${FLINK_HOME}/bin/start-cluster.sh"
    sleep 5
    wait_for_port 8081 "Flink Dashboard" 30
fi

echo ""
echo "============================================================"
echo "  所有服务启动完成！"
echo "============================================================"
echo ""
echo "  运行中的服务:"
echo "    ZooKeeper:            $(check_port 2181 && echo '运行中' || echo '未运行')  (端口 2181)"
echo "    MySQL:              $(systemctl is-active mysql 2>/dev/null || echo '未运行')  (端口 3306)"
echo "    HDFS NameNode:        $(check_port 9870 && echo '运行中' || echo '未运行')  (端口 9870)"
echo "    YARN ResourceManager: $(check_port 8088 && echo '运行中' || echo '未运行')  (端口 8088)"
echo "    Hive Metastore:       $(check_port 9083 && echo '运行中' || echo '未运行')  (端口 9083)"
echo "    HBase Master:         $(check_port 16010 && echo '运行中' || echo '未运行')  (端口 16010)"
echo "    Kafka Broker:         $(check_port 9092 && echo '运行中' || echo '未运行')  (端口 9092)"
echo "    Flink Dashboard:      $(check_port 8081 && echo '运行中' || echo '未运行')  (端口 8081)"
echo ""
echo "  Web UI 地址:"
echo "    HDFS:    http://localhost:9870"
echo "    YARN:    http://localhost:8088"
echo "    HBase:   http://localhost:16010"
echo "    Flink:   http://localhost:8081"
echo "============================================================"

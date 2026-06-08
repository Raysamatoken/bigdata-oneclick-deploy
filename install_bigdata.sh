#!/bin/bash
# =============================================================================
# 脚本名称: install_bigdata.sh
# 功能描述: 在 Ubuntu 26.04 上一键部署 Hadoop 3.1.3 + Hive + HBase + Kafka + Flink
# 运行方式: sudo bash install_bigdata.sh
# 作者: BigData AutoDeploy
# 创建时间: 2026-06-08
# =============================================================================

set -euo pipefail

# =============================================================================
# 全局变量定义
# =============================================================================

# 安装根目录
INSTALL_DIR="/opt/bigdata"
DOWNLOAD_DIR="/opt/bigdata/packages"
LOG_FILE="/var/log/bigdata_install.log"

# 主机名与用户
HOSTNAME_BIGDATA="bigdata-node1"
HADOOP_USER="root"

# 组件版本
HADOOP_VERSION="3.1.3"
HIVE_VERSION="3.1.2"
HBASE_VERSION="2.2.7"
ZOOKEEPER_VERSION="3.6.4"
KAFKA_VERSION="3.2.3"
FLINK_VERSION="1.15.4"
MYSQL_JDBC_VERSION="8.0.33"

# 组件安装目录
HADOOP_HOME="${INSTALL_DIR}/hadoop-${HADOOP_VERSION}"
HIVE_HOME="${INSTALL_DIR}/apache-hive-${HIVE_VERSION}-bin"
HBASE_HOME="${INSTALL_DIR}/hbase-${HBASE_VERSION}"
ZOOKEEPER_HOME="${INSTALL_DIR}/apache-zookeeper-${ZOOKEEPER_VERSION}-bin"
KAFKA_HOME="${INSTALL_DIR}/kafka_2.12-${KAFKA_VERSION}"
FLINK_HOME="${INSTALL_DIR}/flink-${FLINK_VERSION}"
JAVA_HOME="/usr/lib/jvm/temurin-8-jdk-amd64"

# Hadoop 数据目录
HADOOP_DATA_DIR="/opt/bigdata/hadoop-data"

# 下载 URL 列表（Apache Archive 为主）
HADOOP_URL="https://archive.apache.org/dist/hadoop/common/hadoop-${HADOOP_VERSION}/hadoop-${HADOOP_VERSION}.tar.gz"
HIVE_URL="https://archive.apache.org/dist/hive/hive-${HIVE_VERSION}/apache-hive-${HIVE_VERSION}-bin.tar.gz"
HBASE_URL="https://archive.apache.org/dist/hbase/${HBASE_VERSION}/hbase-${HBASE_VERSION}-bin.tar.gz"
ZOOKEEPER_URL="https://archive.apache.org/dist/zookeeper/zookeeper-${ZOOKEEPER_VERSION}/apache-zookeeper-${ZOOKEEPER_VERSION}-bin.tar.gz"
KAFKA_URL="https://archive.apache.org/dist/kafka/${KAFKA_VERSION}/kafka_2.12-${KAFKA_VERSION}.tgz"
FLINK_URL="https://archive.apache.org/dist/flink/flink-${FLINK_VERSION}/flink-${FLINK_VERSION}-bin-scala_2.12.tgz"
MYSQL_JDBC_URL="https://repo1.maven.org/maven2/com/mysql/mysql-connector-j/${MYSQL_JDBC_VERSION}/mysql-connector-j-${MYSQL_JDBC_VERSION}.jar"

# 下载文件名
HADOOP_TAR="hadoop-${HADOOP_VERSION}.tar.gz"
HIVE_TAR="apache-hive-${HIVE_VERSION}-bin.tar.gz"
HBASE_TAR="hbase-${HBASE_VERSION}-bin.tar.gz"
ZOOKEEPER_TAR="apache-zookeeper-${ZOOKEEPER_VERSION}-bin.tar.gz"
KAFKA_TAR="kafka_2.12-${KAFKA_VERSION}.tgz"
FLINK_TAR="flink-${FLINK_VERSION}-bin-scala_2.12.tgz"
MYSQL_JDBC_JAR="mysql-connector-java-${MYSQL_JDBC_VERSION}.jar"

# MySQL Docker 配置
MYSQL_CONTAINER_NAME="mysql57"
MYSQL_ROOT_PASSWORD="Root@123456"
MYSQL_HIVE_USER="hive"
MYSQL_HIVE_PASSWORD="Hive@123456"
MYSQL_HIVE_DATABASE="metastore"

# =============================================================================
# 工具函数
# =============================================================================

log_info() {
    local msg="[INFO] [$(date '+%Y-%m-%d %H:%M:%S')] $*"
    echo "$msg"
    echo "$msg" >> "$LOG_FILE"
}

log_error() {
    local msg="[ERROR] [$(date '+%Y-%m-%d %H:%M:%S')] $*"
    echo "$msg" >&2
    echo "$msg" >> "$LOG_FILE"
}

log_warn() {
    local msg="[WARN] [$(date '+%Y-%m-%d %H:%M:%S')] $*"
    echo "$msg"
    echo "$msg" >> "$LOG_FILE"
}

# 检查是否以 root 权限运行
check_root() {
    if [ "$(id -u)" -ne 0 ]; then
        log_error "请使用 root 权限运行此脚本: sudo bash $0"
        exit 1
    fi
}

# 安全创建目录（幂等）
safe_mkdir() {
    local dir="$1"
    if [ ! -d "$dir" ]; then
        mkdir -p "$dir"
        log_info "创建目录: $dir"
    else
        log_info "目录已存在，跳过创建: $dir"
    fi
}

# 下载文件（支持重试和幂等检查）
download_file() {
    local url="$1"
    local dest="$2"
    local max_retries=3
    local retry=0

    if [ -f "$dest" ] && [ -s "$dest" ]; then
        log_info "文件已存在且非空，跳过下载: $dest"
        return 0
    fi

    log_info "开始下载: $url"
    log_info "目标路径: $dest"

    while [ $retry -lt $max_retries ]; do
        if wget --tries=3 --timeout=60 -q --show-progress -O "$dest" "$url"; then
            if [ -s "$dest" ]; then
                log_info "下载成功: $dest"
                return 0
            else
                log_warn "下载的文件为空，重试..."
                rm -f "$dest"
            fi
        fi
        retry=$((retry + 1))
        log_warn "下载失败，第 ${retry}/${max_retries} 次重试..."
        sleep 2
    done

    log_error "下载失败（已重试 ${max_retries} 次）: $url"
    log_error "请检查网络连接或手动下载文件到: $dest"
    exit 1
}

# 安全解压（幂等）
safe_extract() {
    local tar_file="$1"
    local dest_dir="$2"
    local expected_dir="$3"

    if [ -d "${dest_dir}/${expected_dir}" ]; then
        log_info "解压目标目录已存在，跳过解压: ${dest_dir}/${expected_dir}"
        return 0
    fi

    log_info "开始解压: $tar_file -> $dest_dir"
    if ! tar -xzf "$tar_file" -C "$dest_dir"; then
        log_error "解压失败: $tar_file"
        exit 1
    fi
    log_info "解压完成: ${dest_dir}/${expected_dir}"
}

# 检查命令是否存在
check_command() {
    if ! command -v "$1" &>/dev/null; then
        return 1
    fi
    return 0
}

# 等待端口就绪
wait_for_port() {
    local port="$1"
    local service_name="$2"
    local max_wait="${3:-60}"
    local waited=0

    log_info "等待 ${service_name} 端口 ${port} 就绪..."
    while [ $waited -lt $max_wait ]; do
        if ss -tlnp | grep -q ":${port} "; then
            log_info "${service_name} 端口 ${port} 已就绪"
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done

    log_error "${service_name} 端口 ${port} 在 ${max_wait} 秒内未就绪"
    return 1
}

# 环境变量写入 /etc/profile（幂等追加）
append_env_profile() {
    local env_line="$1"
    local env_key
    env_key=$(echo "$env_line" | cut -d'=' -f1)

    if grep -q "^${env_key}=" /etc/profile 2>/dev/null; then
        log_info "环境变量已存在，跳过: $env_key"
    else
        echo "$env_line" >> /etc/profile
        log_info "写入环境变量: $env_line"
    fi
}

# =============================================================================
# 模块一：系统初始化
# =============================================================================

init_system() {
    log_info "=========================================="
    log_info "开始系统初始化..."
    log_info "=========================================="

    # 设置主机名
    if [ "$(hostname)" != "$HOSTNAME_BIGDATA" ]; then
        hostnamectl set-hostname "$HOSTNAME_BIGDATA"
        log_info "设置主机名: $HOSTNAME_BIGDATA"
    fi

    # 配置 /etc/hosts
    if ! grep -q "$HOSTNAME_BIGDATA" /etc/hosts; then
        echo "127.0.0.1   ${HOSTNAME_BIGDATA}" >> /etc/hosts
        log_info "更新 /etc/hosts: 添加 ${HOSTNAME_BIGDATA}"
    fi

    # 关闭防火墙
    if check_command ufw; then
        ufw disable 2>/dev/null || true
        log_info "已关闭防火墙 (ufw)"
    fi

    # 关闭 swap（对 Hadoop 性能至关重要）
    if [ "$(swapon --show | wc -l)" -gt 0 ]; then
        swapoff -a
        log_info "已关闭 swap"
    fi
    # 永久关闭 swap（注释 fstab 中的 swap 行）
    if grep -q "swap" /etc/fstab; then
        sed -i '/swap/s/^/#/' /etc/fstab
        log_info "已在 /etc/fstab 中永久关闭 swap"
    fi

    # 更新 APT 源
    log_info "更新 APT 软件包列表..."
    apt-get update -qq

    # 安装基础依赖
    log_info "安装基础依赖包..."
    local packages=(
        curl wget tar gzip bzip2 unzip
        openssh-server openssh-client
        net-tools nmap
        vim nano
        ntp
        libsnappy-dev
        apt-transport-https ca-certificates gnupg lsb-release
    )
    for pkg in "${packages[@]}"; do
        if ! dpkg -l | grep -q "^ii  ${pkg} "; then
            apt-get install -y -qq "$pkg" >/dev/null 2>&1 || true
        fi
    done
    log_info "基础依赖包安装完成"

    # 启动 SSH 服务
    systemctl enable ssh 2>/dev/null || true
    systemctl start ssh 2>/dev/null || true
    log_info "SSH 服务已启动"

    # 配置 SSH 免密登录（root 用户对 localhost）
    if [ ! -f ~/.ssh/id_rsa ]; then
        ssh-keygen -t rsa -P "" -f ~/.ssh/id_rsa -q
        log_info "生成 SSH 密钥对"
    fi
    if ! grep -q "$(cat ~/.ssh/id_rsa.pub)" ~/.ssh/authorized_keys 2>/dev/null; then
        cat ~/.ssh/id_rsa.pub >> ~/.ssh/authorized_keys
        chmod 600 ~/.ssh/authorized_keys
        log_info "配置 SSH 免密登录（localhost）"
    fi

    # 添加 localhost 到 known_hosts（避免首次连接交互）
    ssh-keyscan -H localhost >> ~/.ssh/known_hosts 2>/dev/null || true

    # 设置系统参数
    log_info "配置系统内核参数..."
    local sysctl_conf="/etc/sysctl.d/99-bigdata.conf"
    cat <<EOF > "$sysctl_conf"
# BigData 优化参数
vm.swappiness=1
net.core.somaxconn=32768
net.ipv4.tcp_max_syn_backlog=32768
net.ipv4.ip_forward=1
EOF
    sysctl -p "$sysctl_conf" >/dev/null 2>&1
    log_info "系统内核参数配置完成"

    # 创建安装目录
    safe_mkdir "$INSTALL_DIR"
    safe_mkdir "$DOWNLOAD_DIR"
    safe_mkdir "$HADOOP_DATA_DIR"

    log_info "系统初始化完成"
}

# =============================================================================
# 模块二：安装 JDK 8 (Adoptium Temurin)
# =============================================================================

install_jdk() {
    log_info "=========================================="
    log_info "开始安装 JDK 8 (Adoptium Temurin)..."
    log_info "=========================================="

    # 检查是否已安装
    if [ -d "$JAVA_HOME" ] && [ -x "${JAVA_HOME}/bin/java" ]; then
        log_info "JDK 8 已安装，跳过"
        "${JAVA_HOME}/bin/java" -version 2>&1 | head -1
        return 0
    fi

    # 尝试通过 APT 安装 Adoptium Temurin 8
    log_info "添加 Adoptium APT 仓库..."
    if [ ! -f /etc/apt/sources.list.d/adoptium.list ]; then
        mkdir -p /etc/apt/keyrings
        wget -qO - https://packages.adoptium.net/artifactory/api/gpg/key/public | gpg --dearmor -o /etc/apt/keyrings/adoptium.gpg 2>/dev/null || true
        echo "deb [signed-by=/etc/apt/keyrings/adoptium.gpg] https://packages.adoptium.net/artifactory/deb $(lsb_release -cs) main" > /etc/apt/sources.list.d/adoptium.list
        apt-get update -qq
    fi

    # 尝试 APT 安装
    if apt-get install -y -qq temurin-8-jdk 2>/dev/null; then
        log_info "通过 APT 安装 Temurin JDK 8 成功"
    else
        # APT 安装失败，降级到手动下载 tar.gz
        log_warn "APT 安装失败，使用 tar.gz 方式安装 JDK 8..."
        local jdk_tar="${DOWNLOAD_DIR}/temurin-8-jdk.tar.gz"
        local jdk_url="https://api.adoptium.net/v3/binary/latest/8/ga/linux/x64/jdk/hotspot/normal/eclipse"
        download_file "$jdk_url" "$jdk_tar"

        local jdk_extract_dir="/usr/lib/jvm"
        safe_mkdir "$jdk_extract_dir"
        tar -xzf "$jdk_tar" -C "$jdk_extract_dir"

        # 查找解压后的目录名
        local jdk_dir
        jdk_dir=$(ls -d /usr/lib/jvm/jdk-8* 2>/dev/null | head -1 || ls -d /usr/lib/jvm/temurin-8* 2>/dev/null | head -1)
        if [ -n "$jdk_dir" ] && [ "$jdk_dir" != "$JAVA_HOME" ]; then
            ln -sfn "$jdk_dir" "$JAVA_HOME"
            log_info "创建符号链接: $jdk_dir -> $JAVA_HOME"
        fi
    fi

    # 验证安装
    if [ ! -x "${JAVA_HOME}/bin/java" ]; then
        # 尝试查找实际的 JAVA_HOME
        local real_java_home
        real_java_home=$(dirname "$(dirname "$(readlink -f "$(which java)")")")
        if [ -n "$real_java_home" ]; then
            JAVA_HOME="$real_java_home"
            log_info "检测到实际 JAVA_HOME: $JAVA_HOME"
        else
            log_error "JDK 8 安装失败"
            exit 1
        fi
    fi

    # 设置环境变量
    append_env_profile "export JAVA_HOME=${JAVA_HOME}"
    export JAVA_HOME="$JAVA_HOME"
    export PATH="${JAVA_HOME}/bin:${PATH}"

    log_info "JDK 8 安装完成"
    "${JAVA_HOME}/bin/java" -version 2>&1 | head -1
}

# =============================================================================
# 模块三：安装 MySQL 5.7 (Docker)
# =============================================================================

install_mysql() {
    log_info "=========================================="
    log_info "开始安装 MySQL 8.0 (APT 方式)..."
    log_info "=========================================="

    # 检查 MySQL 是否已安装
    if check_command mysql && mysql --version | grep -q "8.0"; then
        log_info "MySQL 8.0 已安装"
    else
        # 设置 MySQL APT 仓库的 Root 密码（预配置，避免交互）
        log_info "配置 MySQL 安装参数..."
        export DEBIAN_FRONTEND=noninteractive
        echo "mysql-server mysql-server/root_password password ${MYSQL_ROOT_PASSWORD}" | debconf-set-selections
        echo "mysql-server mysql-server/root_password_again password ${MYSQL_ROOT_PASSWORD}" | debconf-set-selections

        # 安装 MySQL 8.0
        log_info "安装 MySQL 8.0..."
        apt-get install -y -qq mysql-server mysql-client >/dev/null 2>&1
        if [ $? -ne 0 ]; then
            log_error "MySQL 安装失败"
            exit 1
        fi
        log_info "MySQL 8.0 安装完成"
    fi

    # 启动 MySQL 服务
    systemctl enable mysql 2>/dev/null || true
    systemctl start mysql 2>/dev/null || true
    sleep 3

    # 等待 MySQL 就绪
    log_info "等待 MySQL 服务就绪..."
    local max_wait=60
    local waited=0
    while [ $waited -lt $max_wait ]; do
        if mysqladmin ping -h localhost -u root -p"${MYSQL_ROOT_PASSWORD}" --silent 2>/dev/null; then
            log_info "MySQL 服务已就绪"
            break
        fi
        sleep 2
        waited=$((waited + 2))
    done

    if [ $waited -ge $max_wait ]; then
        log_error "MySQL 在 ${max_wait} 秒内未就绪"
        exit 1
    fi

    # 创建 Hive 元数据库和用户（幂等）
    # Ubuntu 26.04 的 MySQL 8.4 使用 caching_sha2_password 认证
    log_info "创建 Hive 元数据库和用户..."
    mysql -u root -p"${MYSQL_ROOT_PASSWORD}" <<EOSQL
        CREATE DATABASE IF NOT EXISTS ${MYSQL_HIVE_DATABASE} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
        CREATE USER IF NOT EXISTS '${MYSQL_HIVE_USER}'@'localhost' IDENTIFIED WITH caching_sha2_password BY '${MYSQL_HIVE_PASSWORD}';
        CREATE USER IF NOT EXISTS '${MYSQL_HIVE_USER}'@'%' IDENTIFIED WITH caching_sha2_password BY '${MYSQL_HIVE_PASSWORD}';
        GRANT ALL PRIVILEGES ON ${MYSQL_HIVE_DATABASE}.* TO '${MYSQL_HIVE_USER}'@'localhost';
        GRANT ALL PRIVILEGES ON ${MYSQL_HIVE_DATABASE}.* TO '${MYSQL_HIVE_USER}'@'%';
        FLUSH PRIVILEGES;
EOSQL

    if [ $? -ne 0 ]; then
        log_error "创建 Hive 元数据库失败"
        exit 1
    fi

    log_info "MySQL 8.0 安装配置完成"
    log_info "  - 端口: 3306"
    log_info "  - Root 密码: ${MYSQL_ROOT_PASSWORD}"
    log_info "  - Hive 数据库: ${MYSQL_HIVE_DATABASE}"
    log_info "  - Hive 用户: ${MYSQL_HIVE_USER}"
}

# =============================================================================
# 模块四：安装 ZooKeeper
# =============================================================================

install_zookeeper() {
    log_info "=========================================="
    log_info "开始安装 ZooKeeper ${ZOOKEEPER_VERSION}..."
    log_info "=========================================="

    local zk_tar="${DOWNLOAD_DIR}/${ZOOKEEPER_TAR}"
    local zk_data_dir="/opt/bigdata/zookeeper-data"

    # 下载
    download_file "$ZOOKEEPER_URL" "$zk_tar"

    # 解压
    safe_extract "$zk_tar" "$INSTALL_DIR" "apache-zookeeper-${ZOOKEEPER_VERSION}-bin"

    # 创建数据目录
    safe_mkdir "$zk_data_dir"

    # 生成配置文件（幂等重写）
    log_info "生成 ZooKeeper 配置文件..."
    cat <<EOF > "${ZOOKEEPER_HOME}/conf/zoo.cfg"
# ZooKeeper 配置文件
tickTime=2000
dataDir=${zk_data_dir}
clientPort=2181
initLimit=10
syncLimit=5
admin.enableServer=false
# 单节点模式，无需配置集群
EOF

    # 创建 myid 文件
    echo "1" > "${zk_data_dir}/myid"
    log_info "ZooKeeper myid 文件已创建"

    # 设置环境变量
    append_env_profile "export ZOOKEEPER_HOME=${ZOOKEEPER_HOME}"
    append_env_profile 'export PATH=${ZOOKEEPER_HOME}/bin:${PATH}'

    # 启动 ZooKeeper
    log_info "启动 ZooKeeper..."
    "${ZOOKEEPER_HOME}/bin/zkServer.sh" start
    sleep 3

    # 验证
    if "${ZOOKEEPER_HOME}/bin/zkServer.sh" status 2>/dev/null | grep -q "Mode: standalone"; then
        log_info "ZooKeeper 启动成功 (standalone 模式)"
    else
        log_warn "ZooKeeper 状态检查异常，请手动检查"
    fi

    log_info "ZooKeeper ${ZOOKEEPER_VERSION} 安装完成"
}

# =============================================================================
# 模块五：安装 Hadoop
# =============================================================================

install_hadoop() {
    log_info "=========================================="
    log_info "开始安装 Hadoop ${HADOOP_VERSION}..."
    log_info "=========================================="

    local hadoop_tar="${DOWNLOAD_DIR}/${HADOOP_TAR}"

    # 下载
    download_file "$HADOOP_URL" "$hadoop_tar"

    # 解压
    safe_extract "$hadoop_tar" "$INSTALL_DIR" "hadoop-${HADOOP_VERSION}"

    # 创建数据子目录
    safe_mkdir "${HADOOP_DATA_DIR}/namenode"
    safe_mkdir "${HADOOP_DATA_DIR}/datanode"
    safe_mkdir "${HADOOP_DATA_DIR}/tmp"

    # 配置 hadoop-env.sh（设置 JAVA_HOME）
    log_info "配置 hadoop-env.sh..."
    local hadoop_env="${HADOOP_HOME}/etc/hadoop/hadoop-env.sh"
    if grep -q "^export JAVA_HOME=" "$hadoop_env"; then
        sed -i "s|^export JAVA_HOME=.*|export JAVA_HOME=${JAVA_HOME}|" "$hadoop_env"
    else
        echo "export JAVA_HOME=${JAVA_HOME}" >> "$hadoop_env"
    fi

    # 生成 core-site.xml
    log_info "生成 core-site.xml..."
    cat <<EOF > "${HADOOP_HOME}/etc/hadoop/core-site.xml"
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
    <!-- HDFS 默认文件系统 -->
    <property>
        <name>fs.defaultFS</name>
        <value>hdfs://${HOSTNAME_BIGDATA}:9000</value>
    </property>
    <!-- Hadoop 临时目录 -->
    <property>
        <name>hadoop.tmp.dir</name>
        <value>${HADOOP_DATA_DIR}/tmp</value>
    </property>
    <!-- IO 缓冲区大小 -->
    <property>
        <name>io.file.buffer.size</name>
        <value>131072</value>
    </property>
    <!-- 允许代理用户 -->
    <property>
        <name>hadoop.proxyuser.root.hosts</name>
        <value>*</value>
    </property>
    <property>
        <name>hadoop.proxyuser.root.groups</name>
        <value>*</value>
    </property>
</configuration>
EOF

    # 生成 hdfs-site.xml
    log_info "生成 hdfs-site.xml..."
    cat <<EOF > "${HADOOP_HOME}/etc/hadoop/hdfs-site.xml"
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
    <!-- 副本数量（伪分布式设为 1） -->
    <property>
        <name>dfs.replication</name>
        <value>1</value>
    </property>
    <!-- NameNode 数据目录 -->
    <property>
        <name>dfs.namenode.name.dir</name>
        <value>file://${HADOOP_DATA_DIR}/namenode</value>
    </property>
    <!-- DataNode 数据目录 -->
    <property>
        <name>dfs.datanode.data.dir</name>
        <value>file://${HADOOP_DATA_DIR}/datanode</value>
    </property>
    <!-- 关闭权限检查（开发测试环境） -->
    <property>
        <name>dfs.permissions.enabled</name>
        <value>false</value>
    </property>
    <!-- NameNode Web UI -->
    <property>
        <name>dfs.namenode.http-address</name>
        <value>${HOSTNAME_BIGDATA}:9870</value>
    </property>
</configuration>
EOF

    # 生成 mapred-site.xml
    log_info "生成 mapred-site.xml..."
    cat <<EOF > "${HADOOP_HOME}/etc/hadoop/mapred-site.xml"
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
    <!-- MapReduce 框架为 YARN -->
    <property>
        <name>mapreduce.framework.name</name>
        <value>yarn</value>
    </property>
    <!-- MapReduce 应用程序 CLASSPATH -->
    <property>
        <name>mapreduce.application.classpath</name>
        <value>\$HADOOP_HOME/share/hadoop/mapreduce/*:\$HADOOP_HOME/share/hadoop/mapreduce/lib/*</value>
    </property>
    <!-- 历史服务器地址 -->
    <property>
        <name>mapreduce.jobhistory.address</name>
        <value>${HOSTNAME_BIGDATA}:10020</value>
    </property>
    <property>
        <name>mapreduce.jobhistory.webapp.address</name>
        <value>${HOSTNAME_BIGDATA}:19888</value>
    </property>
</configuration>
EOF

    # 生成 yarn-site.xml
    log_info "生成 yarn-site.xml..."
    cat <<EOF > "${HADOOP_HOME}/etc/hadoop/yarn-site.xml"
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
    <!-- NodeManager 辅助服务 -->
    <property>
        <name>yarn.nodemanager.aux-services</name>
        <value>mapreduce_shuffle</value>
    </property>
    <!-- ResourceManager 主机名 -->
    <property>
        <name>yarn.resourcemanager.hostname</name>
        <value>${HOSTNAME_BIGDATA}</value>
    </property>
    <!-- ResourceManager Web UI -->
    <property>
        <name>yarn.resourcemanager.webapp.address</name>
        <value>${HOSTNAME_BIGDATA}:8088</value>
    </property>
    <!-- NodeManager 可用内存 (MB) -->
    <property>
        <name>yarn.nodemanager.resource.memory-mb</name>
        <value>4096</value>
    </property>
    <!-- 单个容器最小内存 -->
    <property>
        <name>yarn.scheduler.minimum-allocation-mb</name>
        <value>512</value>
    </property>
    <!-- 单个容器最大内存 -->
    <property>
        <name>yarn.scheduler.maximum-allocation-mb</name>
        <value>4096</value>
    </property>
</configuration>
EOF

    # 配置 workers 文件
    echo "localhost" > "${HADOOP_HOME}/etc/hadoop/workers"

    # 设置环境变量
    append_env_profile "export HADOOP_HOME=${HADOOP_HOME}"
    append_env_profile 'export PATH=${HADOOP_HOME}/bin:${HADOOP_HOME}/sbin:${PATH}'
    append_env_profile 'export HADOOP_CONF_DIR=${HADOOP_HOME}/etc/hadoop'

    log_info "Hadoop ${HADOOP_VERSION} 安装配置完成"
}

# =============================================================================
# 模块六：初始化 HDFS
# =============================================================================

init_hdfs() {
    log_info "=========================================="
    log_info "初始化 HDFS..."
    log_info "=========================================="

    # 源入环境变量
    export JAVA_HOME="$JAVA_HOME"
    export HADOOP_HOME="$HADOOP_HOME"
    export PATH="${JAVA_HOME}/bin:${HADOOP_HOME}/bin:${HADOOP_HOME}/sbin:${PATH}"
    export HADOOP_CONF_DIR="${HADOOP_HOME}/etc/hadoop"

    # 幂等检查：是否已格式化
    if [ -f "${HADOOP_DATA_DIR}/namenode/current/VERSION" ]; then
        log_info "HDFS 已格式化（检测到 VERSION 文件），跳过格式化"
    else
        log_info "格式化 HDFS NameNode..."
        # 格式化前确保 SSH 免密可用
        if ! ssh -o BatchMode=yes -o ConnectTimeout=5 localhost "echo ok" &>/dev/null; then
            log_error "SSH 免密登录配置失败，请检查 ~/.ssh/ 配置"
            exit 1
        fi
        hdfs namenode -format -nonInteractive -force
        if [ $? -ne 0 ]; then
            log_error "HDFS 格式化失败"
            exit 1
        fi
        log_info "HDFS 格式化成功"
    fi

    # 启动 HDFS
    log_info "启动 HDFS..."
    start-dfs.sh
    sleep 5

    # 验证 HDFS
    if hdfs dfs -ls / &>/dev/null; then
        log_info "HDFS 启动成功"
    else
        log_warn "HDFS 启动可能存在问题，请手动检查"
    fi

    # 创建 HDFS 目录（幂等）
    log_info "创建 HDFS 目录结构..."
    hdfs dfs -mkdir -p /tmp 2>/dev/null || true
    hdfs dfs -mkdir -p /tmp/hadoop-yarn 2>/dev/null || true
    hdfs dfs -mkdir -p /tmp/hadoop-yarn/staging 2>/dev/null || true
    hdfs dfs -mkdir -p /user/hive/warehouse 2>/dev/null || true
    hdfs dfs -mkdir -p /user/hive/tmp 2>/dev/null || true
    hdfs dfs -mkdir -p /user/root 2>/dev/null || true

    # 设置权限
    hdfs dfs -chmod 777 /tmp 2>/dev/null || true
    hdfs dfs -chmod 777 /tmp/hadoop-yarn 2>/dev/null || true
    hdfs dfs -chmod 777 /tmp/hadoop-yarn/staging 2>/dev/null || true
    hdfs dfs -chmod 777 /user/hive/warehouse 2>/dev/null || true
    hdfs dfs -chmod 777 /user/hive/tmp 2>/dev/null || true

    log_info "HDFS 目录结构创建完成"

    # 启动 YARN
    log_info "启动 YARN..."
    start-yarn.sh
    sleep 5

    log_info "HDFS 和 YARN 初始化完成"
}

# =============================================================================
# 模块七：安装 Hive
# =============================================================================

install_hive() {
    log_info "=========================================="
    log_info "开始安装 Hive ${HIVE_VERSION}..."
    log_info "=========================================="

    local hive_tar="${DOWNLOAD_DIR}/${HIVE_TAR}"
    local jdbc_jar="${DOWNLOAD_DIR}/${MYSQL_JDBC_JAR}"

    # 下载 Hive
    download_file "$HIVE_URL" "$hive_tar"

    # 下载 MySQL JDBC 驱动
    download_file "$MYSQL_JDBC_URL" "$jdbc_jar"

    # 解压 Hive
    safe_extract "$hive_tar" "$INSTALL_DIR" "apache-hive-${HIVE_VERSION}-bin"

    # 复制 MySQL JDBC 驱动到 Hive lib
    if [ ! -f "${HIVE_HOME}/lib/${MYSQL_JDBC_JAR}" ]; then
        cp "$jdbc_jar" "${HIVE_HOME}/lib/"
        log_info "MySQL JDBC 驱动已复制到 Hive lib 目录"
    else
        log_info "MySQL JDBC 驱动已存在于 Hive lib 目录"
    fi

    # 解决 Guava 版本冲突（Hive 自带的 Guava 版本与 Hadoop 不一致）
    log_info "解决 Guava 版本冲突..."
    local hadoop_guava
    local hive_guava
    hadoop_guava=$(ls "${HADOOP_HOME}/share/hadoop/common/lib/guava-"*.jar 2>/dev/null | head -1)
    hive_guava=$(ls "${HIVE_HOME}/lib/guava-"*.jar 2>/dev/null | head -1)
    if [ -n "$hadoop_guava" ] && [ -n "$hive_guava" ]; then
        local hadoop_guava_name
        hadoop_guava_name=$(basename "$hadoop_guava")
        if [ "$(basename "$hive_guava")" != "$hadoop_guava_name" ]; then
            rm -f "$hive_guava"
            cp "$hadoop_guava" "${HIVE_HOME}/lib/"
            log_info "已替换 Guava: $(basename "$hive_guava") -> $hadoop_guava_name"
        fi
    fi

    # 生成 hive-site.xml
    log_info "生成 hive-site.xml..."
    cat <<EOF > "${HIVE_HOME}/conf/hive-site.xml"
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
    <!-- Hive 元数据存储在 MySQL 中 -->
    <property>
        <name>javax.jdo.option.ConnectionURL</name>
        <value>jdbc:mysql://localhost:3306/${MYSQL_HIVE_DATABASE}?useSSL=false&amp;createDatabaseIfNotExist=true&amp;characterEncoding=UTF-8&amp;allowPublicKeyRetrieval=true</value>
    </property>
    <property>
        <name>javax.jdo.option.ConnectionDriverName</name>
        <value>com.mysql.cj.jdbc.Driver</value>
    </property>
    <property>
        <name>javax.jdo.option.ConnectionUserName</name>
        <value>${MYSQL_HIVE_USER}</value>
    </property>
    <property>
        <name>javax.jdo.option.ConnectionPassword</name>
        <value>${MYSQL_HIVE_PASSWORD}</value>
    </property>

    <!-- Hive 仓库目录 -->
    <property>
        <name>hive.metastore.warehouse.dir</name>
        <value>/user/hive/warehouse</value>
    </property>
    <property>
        <name>hive.metastore.uris</name>
        <value>thrift://localhost:9083</value>
    </property>

    <!-- Hive 临时目录 -->
    <property>
        <name>hive.exec.scratchdir</name>
        <value>/tmp/hive</value>
    </property>
    <property>
        <name>hive.exec.local.scratchdir</name>
        <value>/tmp/hive</value>
    </property>
    <property>
        <name>hive.downloaded.resources.dir</name>
        <value>/tmp/hive</value>
    </property>

    <!-- Hive 查询日志 -->
    <property>
        <name>hive.querylog.location</name>
        <value>/tmp/hive</value>
    </property>

    <!-- Hive Server2 配置 -->
    <property>
        <name>hive.server2.thrift.bind.host</name>
        <value>localhost</value>
    </property>
    <property>
        <name>hive.server2.thrift.port</name>
        <value>10000</value>
    </property>

    <!-- 关闭严格模式（开发测试环境） -->
    <property>
        <name>hive.exec.mode.local.auto</name>
        <value>true</value>
    </property>
    <property>
        <name>hive.strict.checks.cartesian.product</name>
        <value>false</value>
    </property>

    <!-- Hive 交互模式不打印表头和分隔线 -->
    <property>
        <name>hive.cli.print.header</name>
        <value>true</value>
    </property>
    <property>
        <name>hive.cli.print.current.db</name>
        <value>true</value>
    </property>
</configuration>
EOF

    # 设置环境变量
    append_env_profile "export HIVE_HOME=${HIVE_HOME}"
    append_env_profile 'export PATH=${HIVE_HOME}/bin:${PATH}'

    # 源入环境变量
    export JAVA_HOME="$JAVA_HOME"
    export HADOOP_HOME="$HADOOP_HOME"
    export HIVE_HOME="$HIVE_HOME"
    export PATH="${JAVA_HOME}/bin:${HADOOP_HOME}/bin:${HIVE_HOME}/bin:${PATH}"
    export HADOOP_CONF_DIR="${HADOOP_HOME}/etc/hadoop"

    # 初始化 Hive 元数据库 Schema（幂等）
    log_info "初始化 Hive 元数据库 Schema..."
    if docker exec "$MYSQL_CONTAINER_NAME" mysql -u "$MYSQL_HIVE_USER" -p"$MYSQL_HIVE_PASSWORD" -e "SHOW TABLES FROM ${MYSQL_HIVE_DATABASE};" 2>/dev/null | grep -q "TBLS"; then
        log_info "Hive Schema 已初始化（检测到 TBLS 表），跳过"
    else
        schematool -initSchema -dbType mysql
        if [ $? -ne 0 ]; then
            log_error "Hive Schema 初始化失败"
            exit 1
        fi
        log_info "Hive Schema 初始化成功"
    fi

    log_info "Hive ${HIVE_VERSION} 安装配置完成"
}

# =============================================================================
# 模块八：安装 HBase
# =============================================================================

install_hbase() {
    log_info "=========================================="
    log_info "开始安装 HBase ${HBASE_VERSION}..."
    log_info "=========================================="

    local hbase_tar="${DOWNLOAD_DIR}/${HBASE_TAR}"

    # 下载
    download_file "$HBASE_URL" "$hbase_tar"

    # 解压
    safe_extract "$hbase_tar" "$INSTALL_DIR" "hbase-${HBASE_VERSION}"

    # 配置 hbase-env.sh
    log_info "配置 hbase-env.sh..."
    local hbase_env="${HBASE_HOME}/conf/hbase-env.sh"
    if grep -q "^export JAVA_HOME=" "$hbase_env"; then
        sed -i "s|^export JAVA_HOME=.*|export JAVA_HOME=${JAVA_HOME}|" "$hbase_env"
    else
        echo "export JAVA_HOME=${JAVA_HOME}" >> "$hbase_env"
    fi
    # HBase 2.2.x 需要关闭自带的 ZooKeeper
    sed -i 's/^# export HBASE_MANAGES_ZK=.*/export HBASE_MANAGES_ZK=false/' "$hbase_env"

    # 生成 hbase-site.xml
    log_info "生成 hbase-site.xml..."
    cat <<EOF > "${HBASE_HOME}/conf/hbase-site.xml"
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
    <!-- HBase 分布式模式（伪分布式） -->
    <property>
        <name>hbase.cluster.distributed</name>
        <value>true</value>
    </property>
    <!-- HBase 数据存储在 HDFS 上 -->
    <property>
        <name>hbase.rootdir</name>
        <value>hdfs://${HOSTNAME_BIGDATA}:9000/hbase</value>
    </property>
    <!-- 使用独立 ZooKeeper（不使用 HBase 自带的） -->
    <property>
        <name>hbase.zookeeper.quorum</name>
        <value>localhost</value>
    </property>
    <property>
        <name>hbase.zookeeper.property.clientPort</name>
        <value>2181</value>
    </property>
    <property>
        <name>hbase.zookeeper.property.dataDir</name>
        <value>/opt/bigdata/zookeeper-data</value>
    </property>
    <!-- 关闭 HBase 自带 ZooKeeper -->
    <property>
        <name>hbase.unsafe.stream.capability.enforce</name>
        <value>false</value>
    </property>
    <!-- Master Web UI 端口 -->
    <property>
        <name>hbase.master.info.port</name>
        <value>16010</value>
    </property>
    <!-- RegionServer Web UI 端口 -->
    <property>
        <name>hbase.regionserver.info.port</name>
        <value>16030</value>
    </property>
</configuration>
EOF

    # 设置环境变量
    append_env_profile "export HBASE_HOME=${HBASE_HOME}"
    append_env_profile 'export PATH=${HBASE_HOME}/bin:${PATH}'

    log_info "HBase ${HBASE_VERSION} 安装配置完成"
}

# =============================================================================
# 模块九：安装 Kafka
# =============================================================================

install_kafka() {
    log_info "=========================================="
    log_info "开始安装 Kafka ${KAFKA_VERSION}..."
    log_info "=========================================="

    local kafka_tar="${DOWNLOAD_DIR}/${KAFKA_TAR}"

    # 下载
    download_file "$KAFKA_URL" "$kafka_tar"

    # 解压
    safe_extract "$kafka_tar" "$INSTALL_DIR" "kafka_2.12-${KAFKA_VERSION}"

    # 创建日志目录
    safe_mkdir "/opt/bigdata/kafka-logs"

    # 生成 server.properties
    log_info "生成 Kafka server.properties..."
    cat <<EOF > "${KAFKA_HOME}/config/server.properties"
# Kafka Broker 配置
# Broker ID（单节点为 0）
broker.id=0
# 监听地址
listeners=PLAINTEXT://localhost:9092
advertised.listeners=PLAINTEXT://localhost:9092
# 日志目录
log.dirs=/opt/bigdata/kafka-logs
# 默认分区数
num.partitions=1
# 日志保留时间（小时）
log.retention.hours=168
# 单个日志段大小
log.segment.bytes=1073741824
# 日志清理策略
log.cleanup.policy=delete
# ZooKeeper 连接地址（使用独立 ZooKeeper）
zookeeper.connect=localhost:2181
zookeeper.connection.timeout.ms=18000
# 自动创建 Topic
auto.create.topics.enable=true
# 副本因子（单节点为 1）
default.replication.factor=1
# 最小同步副本数
min.insync.replicas=1
EOF

    # 设置环境变量
    append_env_profile "export KAFKA_HOME=${KAFKA_HOME}"
    append_env_profile 'export PATH=${KAFKA_HOME}/bin:${PATH}'

    log_info "Kafka ${KAFKA_VERSION} 安装配置完成"
}

# =============================================================================
# 模块十：安装 Flink
# =============================================================================

install_flink() {
    log_info "=========================================="
    log_info "开始安装 Flink ${FLINK_VERSION}..."
    log_info "=========================================="

    local flink_tar="${DOWNLOAD_DIR}/${FLINK_TAR}"

    # 下载
    download_file "$FLINK_URL" "$flink_tar"

    # 解压
    safe_extract "$flink_tar" "$INSTALL_DIR" "flink-${FLINK_VERSION}"

    # 生成 flink-conf.yaml
    log_info "生成 Flink 配置文件..."
    cat <<EOF > "${FLINK_HOME}/conf/flink-conf.yaml"
# Flink 配置文件

# JobManager 地址
jobmanager.rpc.address: localhost
jobmanager.rpc.port: 6123

# JobManager 内存
jobmanager.memory.process.size: 1600m

# TaskManager 内存
taskmanager.memory.process.size: 1728m
taskmanager.numberOfTaskSlots: 2

# 并行度
parallelism.default: 1

# Web UI 端口
rest.port: 8081

# 高可用性（单节点不需要）
# high-availability: zookeeper
# high-availability.zookeeper.quorum: localhost:2181

# 检查点配置
state.checkpoints.dir: file:///opt/bigdata/flink-checkpoints
state.savepoints.dir: file:///opt/bigdata/flink-savepoints

# 日志级别
jobmanager.execution.failover-strategy: region
EOF

    # 创建检查点和保存点目录
    safe_mkdir "/opt/bigdata/flink-checkpoints"
    safe_mkdir "/opt/bigdata/flink-savepoints"

    # 配置 masters
    echo "localhost:8081" > "${FLINK_HOME}/conf/masters"

    # 配置 workers
    echo "localhost" > "${FLINK_HOME}/conf/workers"

    # 设置环境变量
    append_env_profile "export FLINK_HOME=${FLINK_HOME}"
    append_env_profile 'export PATH=${FLINK_HOME}/bin:${PATH}'

    log_info "Flink ${FLINK_VERSION} 安装配置完成"
}

# =============================================================================
# 模块十一：写入环境变量并生效
# =============================================================================

write_env_vars() {
    log_info "=========================================="
    log_info "写入环境变量到 /etc/profile..."
    log_info "=========================================="

    # 追加 PATH 到 /etc/profile（幂等）
    if ! grep -q "# === BigData Environment ===" /etc/profile; then
        cat <<'EOF' >> /etc/profile

# === BigData Environment ===
export JAVA_HOME=/usr/lib/jvm/temurin-8-jdk-amd64
export HADOOP_HOME=/opt/bigdata/hadoop-3.1.3
export HIVE_HOME=/opt/bigdata/apache-hive-3.1.2-bin
export HBASE_HOME=/opt/bigdata/hbase-2.2.7
export ZOOKEEPER_HOME=/opt/bigdata/apache-zookeeper-3.6.4-bin
export KAFKA_HOME=/opt/bigdata/kafka_2.12-3.2.3
export FLINK_HOME=/opt/bigdata/flink-1.15.4

export HADOOP_CONF_DIR=${HADOOP_HOME}/etc/hadoop
export PATH=${JAVA_HOME}/bin:${HADOOP_HOME}/bin:${HADOOP_HOME}/sbin:${HIVE_HOME}/bin:${HBASE_HOME}/bin:${ZOOKEEPER_HOME}/bin:${KAFKA_HOME}/bin:${FLINK_HOME}/bin:${PATH}

# === End BigData Environment ===
EOF
        log_info "环境变量已写入 /etc/profile"
    else
        log_info "环境变量已存在于 /etc/profile，跳过"
    fi

    # 立即生效
    # shellcheck disable=SC1091
    source /etc/profile 2>/dev/null || true
    log_info "环境变量已生效"
}

# =============================================================================
# 主函数
# =============================================================================

main() {
    echo "============================================================"
    echo "  大数据环境一键部署脚本"
    echo "  组件: Hadoop ${HADOOP_VERSION} + Hive ${HIVE_VERSION}"
    echo "       + HBase ${HBASE_VERSION} + Kafka ${KAFKA_VERSION}"
    echo "       + Flink ${FLINK_VERSION}"
    echo "  系统: Ubuntu (单节点伪分布式)"
    echo "  安装目录: ${INSTALL_DIR}"
    echo "============================================================"
    echo ""

    # 检查 root 权限
    check_root

    # 初始化日志文件
    mkdir -p "$(dirname "$LOG_FILE")"
    touch "$LOG_FILE"
    log_info "安装日志文件: $LOG_FILE"
    log_info "安装开始时间: $(date)"

    # 记录安装开始时间
    local start_time
    start_time=$(date +%s)

    # 按顺序执行安装步骤
    init_system
    install_jdk
    install_mysql
    install_zookeeper
    install_hadoop
    init_hdfs
    install_hive
    install_hbase
    install_kafka
    install_flink
    write_env_vars

    # 计算安装耗时
    local end_time
    end_time=$(date +%s)
    local duration=$((end_time - start_time))
    local minutes=$((duration / 60))
    local seconds=$((duration % 60))

    echo ""
    echo "============================================================"
    echo "  安装完成！"
    echo "  总耗时: ${minutes} 分 ${seconds} 秒"
    echo "============================================================"
    echo ""
    echo "  组件管理脚本:"
    echo "    启动所有服务: sudo bash /home/ubuntu/startup.sh"
    echo "    停止所有服务: sudo bash /home/ubuntu/shutdown.sh"
    echo ""
    echo "  各组件 Web UI 地址:"
    echo "    HDFS NameNode:        http://localhost:9870"
    echo "    YARN ResourceManager: http://localhost:8088"
    echo "    HBase Master:         http://localhost:16010"
    echo "    Flink Dashboard:      http://localhost:8081"
    echo "    HiveServer2:          jdbc:hive2://localhost:10000"
    echo ""
    echo "  各组件端口:"
    echo "    HDFS:     9000 (RPC), 9870 (Web)"
    echo "    YARN:     8088 (Web), 10020 (History)"
    echo "    Hive:     9083 (Metastore), 10000 (HiveServer2)"
    echo "    HBase:    16010 (Master), 16030 (RegionServer)"
    echo "    Kafka:    9092 (Broker)"
    echo "    ZooKeeper: 2181 (Client)"
    echo "    Flink:    8081 (Dashboard), 6123 (RPC)"
    echo "    MySQL:    3306 (Docker)"
    echo ""
    echo "  默认密码:"
    echo "    MySQL Root:     ${MYSQL_ROOT_PASSWORD}"
    echo "    MySQL Hive用户: ${MYSQL_HIVE_USER} / ${MYSQL_HIVE_PASSWORD}"
    echo ""
    echo "  请执行 'source /etc/profile' 使环境变量在当前终端生效"
    echo "============================================================"

    log_info "安装结束时间: $(date)"
    log_info "总耗时: ${minutes} 分 ${seconds} 秒"
}

# 执行主函数
main "$@"

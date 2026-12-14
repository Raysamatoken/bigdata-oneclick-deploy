#!/bin/bash
# 节点首次启动时的配置渲染与目录初始化（仅在容器可写层首次运行时执行）
# 用法: bootstrap.sh configure
set -uo pipefail
. /opt/bigdata-deploy/scripts/lib.sh
load_env

NODE_HOST="$(hostname)"
TPL="/opt/bigdata-deploy/templates"
MARKER="/etc/bigdata/.configured"

case "$NODE_HOST" in
  master) NODE_IP=172.30.0.10; MYID=1; BROKER_ID=0 ;;
  slave1) NODE_IP=172.30.0.11; MYID=2; BROKER_ID=1 ;;
  slave2) NODE_IP=172.30.0.12; MYID=3; BROKER_ID=2 ;;
  *) log "未知主机名: $NODE_HOST（应为 master/slave1/slave2）"; exit 1 ;;
esac

# Docker 会写入 "::1 <hostname> localhost" 之类的条目，导致主机名优先解析到 IPv6 回环，
# 这里统一把集群主机名固定为 IPv4，避免组件绑定到 ::1 或连不上其它节点。
fix_hosts() {
  local tmp=/tmp/hosts.bigdata
  sed -E 's/^::1[[:space:]].*/::1 localhost ip6-localhost ip6-loopback/' /etc/hosts > "$tmp"
  local entry ip host
  for entry in "172.30.0.10 master" "172.30.0.11 slave1" "172.30.0.12 slave2"; do
    ip="${entry%% *}"; host="${entry#* }"
    if ! awk -v h="$host" -v expected="$ip" '$2==h && $1==expected {found=1} END{exit !found}' "$tmp"; then
      echo "$entry" >> "$tmp"
    fi
  done
  cat "$tmp" > /etc/hosts
  rm -f "$tmp"
  # nsswitch.conf 里的 myhostname 会把本机主机名解析到 ::1，这里去掉，统一走 /etc/hosts 的 IPv4
  if [ -f /etc/nsswitch.conf ] && grep -q 'myhostname' /etc/nsswitch.conf; then
    sed -E 's/^(hosts:[[:space:]]*files[[:space:]]+dns)[[:space:]]+myhostname/\1/' /etc/nsswitch.conf > /tmp/nsswitch.bigdata
    cat /tmp/nsswitch.bigdata > /etc/nsswitch.conf
    rm -f /tmp/nsswitch.bigdata
  fi
}

render() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  sed -e "s/@NODE_HOST@/${NODE_HOST}/g" \
      -e "s/@NODE_IP@/${NODE_IP}/g" \
      -e "s/@MYID@/${MYID}/g" \
      -e "s/@BROKER_ID@/${BROKER_ID}/g" "$src" > "$dst"
}

configure() {
  if [ -f "$MARKER" ]; then
    log "配置已渲染过，跳过 ($MARKER)"
    return 0
  fi
  log "渲染节点配置文件: host=$NODE_HOST ip=$NODE_IP myid=$MYID broker.id=$BROKER_ID"

  # MySQL 解压目录别名（环境变量 MYSQL_HOME=/opt/module/mysql-5.7.38）
  ln -sfn /opt/module/mysql-5.7.38-linux-glibc2.12-x86_64 /opt/module/mysql-5.7.38

  # Hadoop
  render "$TPL/hadoop/core-site.xml"    "$HADOOP_CONF_DIR/core-site.xml"
  render "$TPL/hadoop/hdfs-site.xml"    "$HADOOP_CONF_DIR/hdfs-site.xml"
  render "$TPL/hadoop/mapred-site.xml"  "$HADOOP_CONF_DIR/mapred-site.xml"
  render "$TPL/hadoop/yarn-site.xml"    "$HADOOP_CONF_DIR/yarn-site.xml"
  render "$TPL/hadoop/workers"          "$HADOOP_CONF_DIR/workers"
  render "$TPL/hadoop/hadoop-env.sh"    "$HADOOP_CONF_DIR/hadoop-env.sh"

  # ZooKeeper
  render "$TPL/zookeeper/zoo.cfg"          "$ZOOKEEPER_HOME/conf/zoo.cfg"
  render "$TPL/zookeeper/zookeeper-env.sh" "$ZOOKEEPER_HOME/conf/zookeeper-env.sh"

  # Hive
  render "$TPL/hive/hive-site.xml" "$HIVE_HOME/conf/hive-site.xml"
  render "$TPL/hive/hive-env.sh"   "$HIVE_HOME/conf/hive-env.sh"

  # HBase
  render "$TPL/hbase/hbase-site.xml" "$HBASE_HOME/conf/hbase-site.xml"
  render "$TPL/hbase/hbase-env.sh"   "$HBASE_HOME/conf/hbase-env.sh"
  render "$TPL/hbase/regionservers"  "$HBASE_HOME/conf/regionservers"
  render "$TPL/hbase/backup-masters" "$HBASE_HOME/conf/backup-masters"
  ln -sfn "$HADOOP_CONF_DIR/core-site.xml" "$HBASE_HOME/conf/core-site.xml"
  ln -sfn "$HADOOP_CONF_DIR/hdfs-site.xml" "$HBASE_HOME/conf/hdfs-site.xml"

  # Spark
  render "$TPL/spark/spark-env.sh"       "$SPARK_HOME/conf/spark-env.sh"
  render "$TPL/spark/spark-defaults.conf" "$SPARK_HOME/conf/spark-defaults.conf"
  ln -sfn "$HIVE_HOME/conf/hive-site.xml" "$SPARK_HOME/conf/hive-site.xml"

  # Flink
  render "$TPL/flink/flink-conf.yaml" "$FLINK_HOME/conf/flink-conf.yaml"

  # Kafka
  render "$TPL/kafka/server.properties" "$KAFKA_HOME/config/server.properties"

  # Redis
  render "$TPL/redis/redis.conf" "$REDIS_HOME/conf/redis.conf"

  # MySQL
  render "$TPL/mysql/my.cnf" "/etc/my.cnf"

  # ClickHouse
  render "$TPL/clickhouse/config.xml" "$CLICKHOUSE_HOME/etc/clickhouse-server/config.xml"
  render "$TPL/clickhouse/users.xml"  "$CLICKHOUSE_HOME/etc/clickhouse-server/users.xml"
  mkdir -p /etc/clickhouse-client
  render "$TPL/clickhouse/client-config.xml" "/etc/clickhouse-client/config.xml"

  # DolphinScheduler standalone
  render "$TPL/dolphinscheduler/common.properties" "$DS_HOME/standalone-server/conf/common.properties"
  render "$TPL/dolphinscheduler/dolphinscheduler_env.sh" "$DS_HOME/standalone-server/conf/dolphinscheduler_env.sh"

  # Azkaban
  render "$TPL/azkaban/azkaban.properties" "$AZKABAN_HOME/conf/azkaban.properties"

  # Flume 示例配置
  mkdir -p "$FLUME_HOME/conf/examples"
  cp -f "$TPL/flume/"*.conf "$FLUME_HOME/conf/examples/" 2>/dev/null || true

  # 数据目录
  mkdir -p /data/hadoop/{tmp,namenode,datanode} /data/zookeeper /data/kafka-logs \
           /data/redis /data/mysql /data/hive/{tmp,resources,logs} \
           /data/clickhouse/{data,logs} /data/azkaban/{projects,h2,cache} \
           /data/dolphinscheduler /data/flume /data_log
  mkdir -p /data/logs/{hadoop,yarn,mapreduce,zookeeper,hive,hbase,kafka,spark,flink,redis,mysql,clickhouse,azkaban,dolphinscheduler}
  mkdir -p /data/run/{hadoop,yarn,mapreduce,zookeeper,spark,hbase}

  # ZooKeeper myid
  echo "$MYID" > /data/zookeeper/myid

  # 目录属主
  chown -R mysql:mysql /data/mysql /data/logs/mysql
  chown -R clickhouse:clickhouse /data/clickhouse /data/logs/clickhouse
  chmod 1777 /data/hadoop/tmp
  chmod 755 /data/zookeeper

  mkdir -p /etc/bigdata
  date '+%F %T' > "$MARKER"
  log "配置渲染完成"
}

fix_hosts

case "${1:-configure}" in
  configure) configure ;;
  *) echo "用法: $0 configure"; exit 2 ;;
esac

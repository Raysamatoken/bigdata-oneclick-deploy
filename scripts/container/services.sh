#!/bin/bash
# 节点内各组件的启动/停止脚本（按节点角色启动本地守护进程）
# 用法: services.sh start-all | stop-all | status
set -uo pipefail
. /opt/bigdata-deploy/scripts/lib.sh
NODE_HOST="$(hostname)"
load_env

MYSQL_CNF=/etc/my.cnf
MYSQL_SOCK=/data/mysql/mysql.sock

# ---------------------------------------------------------------- ZooKeeper
start_zookeeper() {
  if port_open 2181; then log "ZooKeeper 已运行"; return 0; fi
  log "启动 ZooKeeper..."
  "$ZOOKEEPER_HOME/bin/zkServer.sh" start > /data/logs/zookeeper/start.out 2>&1 || true
  wait_for_port "$(node_ip)" 2181 60
  local mode=""
  for i in $(seq 1 30); do
    mode="$("$ZOOKEEPER_HOME/bin/zkServer.sh" status 2>/dev/null | grep -oE 'Mode: [a-z]+' | head -1 || true)"
    [ -n "$mode" ] && break
    sleep 2
  done
  log "ZooKeeper 状态: ${mode:-unknown}"
}

# ---------------------------------------------------------------- MySQL
start_mysql() {
  chown -R mysql:mysql /data/mysql /data/logs/mysql 2>/dev/null || true
  if [ ! -d /data/mysql/mysql ]; then
    log "初始化 MySQL 数据目录（--initialize-insecure）"
    rm -rf /data/mysql/* 2>/dev/null || true
    chown -R mysql:mysql /data/mysql
    "$MYSQL_HOME/bin/mysqld" --defaults-file="$MYSQL_CNF" --initialize-insecure --user=mysql \
      > /data/logs/mysql/init.out 2>&1 || log "MySQL 初始化返回非 0，见 /data/logs/mysql/init.out"
  fi
  if ! port_open 3306; then
    log "启动 MySQL..."
    "$MYSQL_HOME/bin/mysqld" --defaults-file="$MYSQL_CNF" --user=mysql --daemonize \
      > /data/logs/mysql/start.out 2>&1 || true
    wait_for_port "$(node_ip)" 3306 90 || return 1
  else
    log "MySQL 已运行"
  fi
  # 首次设置 root 密码/远程访问/业务库（可重复执行）
  if ! "$MYSQL_HOME/bin/mysql" -uroot -p123456 -e "SELECT 1" >/dev/null 2>&1; then
    log "设置 MySQL root 密码与远程访问..."
    "$MYSQL_HOME/bin/mysql" -uroot <<'SQL' > /data/logs/mysql/setup.log 2>&1 || true
ALTER USER 'root'@'localhost' IDENTIFIED BY '123456';
CREATE USER IF NOT EXISTS 'root'@'%' IDENTIFIED BY '123456';
GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' WITH GRANT OPTION;
FLUSH PRIVILEGES;
SQL
  fi
  "$MYSQL_HOME/bin/mysql" -uroot -p123456 <<'SQL' >> /data/logs/mysql/setup.log 2>&1 || true
CREATE DATABASE IF NOT EXISTS metastore DEFAULT CHARACTER SET latin1;
CREATE DATABASE IF NOT EXISTS shtd_industry DEFAULT CHARACTER SET utf8mb4;
CREATE DATABASE IF NOT EXISTS dolphinscheduler DEFAULT CHARACTER SET utf8mb4;
CREATE DATABASE IF NOT EXISTS azkaban DEFAULT CHARACTER SET utf8mb4;
FLUSH PRIVILEGES;
SQL
  log "MySQL 就绪"
}

# ---------------------------------------------------------------- HDFS
start_hdfs_master_namenode() {
  if [ ! -f /data/hadoop/namenode/current/VERSION ]; then
    log "首次启动：格式化 NameNode..."
    "$HADOOP_HOME/bin/hdfs" namenode -format -nonInteractive -force \
      > /data/logs/hadoop/namenode-format.log 2>&1 || log "NameNode 格式化返回非 0，见日志"
  fi
  if ! port_open 9870; then
    log "启动 NameNode..."
    "$HADOOP_HOME/bin/hdfs" --daemon start namenode > /data/logs/hadoop/start-namenode.out 2>&1 || true
  else
    log "NameNode 已运行"
  fi
  wait_for_port "$(node_ip)" 9870 120
}

start_datanode() {
  if pgrep -f 'org.apache.hadoop.hdfs.server.datanode.DataNode' >/dev/null 2>&1; then
    log "DataNode 已运行"
  else
    log "启动 DataNode..."
    "$HADOOP_HOME/bin/hdfs" --daemon start datanode > /data/logs/hadoop/start-datanode.out 2>&1 || true
  fi
}

start_secondarynamenode() {
  if pgrep -f 'org.apache.hadoop.hdfs.server.namenode.SecondaryNameNode' >/dev/null 2>&1; then
    log "SecondaryNameNode 已运行"
  else
    log "启动 SecondaryNameNode..."
    "$HADOOP_HOME/bin/hdfs" --daemon start secondarynamenode > /data/logs/hadoop/start-snn.out 2>&1 || true
  fi
}

wait_hdfs_ready() {
  log "等待 HDFS 退出安全模式..."
  timeout 240 "$HADOOP_HOME/bin/hdfs" dfsadmin -safemode wait > /data/logs/hadoop/safemode-wait.log 2>&1 \
    || log "警告: 等待 HDFS 安全模式超时"
  log "创建 HDFS 基础目录..."
  "$HADOOP_HOME/bin/hdfs" dfs -mkdir -p /tmp /user/hive/warehouse /spark-logs /user/test/flumebackup /test \
    >> /data/logs/hadoop/mkdir.log 2>&1 || true
  "$HADOOP_HOME/bin/hdfs" dfs -chmod 1777 /tmp >> /data/logs/hadoop/mkdir.log 2>&1 || true
  "$HADOOP_HOME/bin/hdfs" dfs -chmod -R 777 /user/hive/warehouse /spark-logs /user/test /test \
    >> /data/logs/hadoop/mkdir.log 2>&1 || true
  log "HDFS 就绪"
}

# ---------------------------------------------------------------- YARN
start_yarn_master() {
  if ! port_open 8032; then
    log "启动 ResourceManager..."
    "$HADOOP_HOME/bin/yarn" --daemon start resourcemanager > /data/logs/yarn/start-rm.out 2>&1 || true
    wait_for_port "$(node_ip)" 8032 90
  else
    log "ResourceManager 已运行"
  fi
  if ! pgrep -f 'org.apache.hadoop.yarn.server.nodemanager.NodeManager' >/dev/null 2>&1; then
    log "启动 NodeManager..."
    "$HADOOP_HOME/bin/yarn" --daemon start nodemanager > /data/logs/yarn/start-nm.out 2>&1 || true
  fi
  if ! port_open 19888; then
    log "启动 JobHistoryServer..."
    "$HADOOP_HOME/bin/mapred" --daemon start historyserver > /data/logs/mapreduce/start-jhs.out 2>&1 || true
  fi
}

start_nodemanager() {
  if pgrep -f 'org.apache.hadoop.yarn.server.nodemanager.NodeManager' >/dev/null 2>&1; then
    log "NodeManager 已运行"
  else
    log "启动 NodeManager..."
    "$HADOOP_HOME/bin/yarn" --daemon start nodemanager > /data/logs/yarn/start-nm.out 2>&1 || true
  fi
}

# ---------------------------------------------------------------- Kafka
start_kafka() {
  if pgrep -f 'kafka\.Kafka' >/dev/null 2>&1; then
    log "Kafka 已运行"
    return 0
  fi
  log "启动 Kafka broker..."
  LOG_DIR=/data/logs/kafka "$KAFKA_HOME/bin/kafka-server-start.sh" -daemon "$KAFKA_HOME/config/server.properties" \
    > /data/logs/kafka/start.out 2>&1 || true
  wait_for_port "$(node_ip)" 9092 90
}

create_kafka_topics() {
  local t i
  for t in ChangeRecord ProduceRecord EnvironmentData; do
    for i in $(seq 1 40); do
      if "$KAFKA_HOME/bin/kafka-topics.sh" --bootstrap-server master:9092 --list 2>/dev/null | grep -qx "$t"; then
        log "Kafka 主题已存在: $t"
        break
      fi
      if "$KAFKA_HOME/bin/kafka-topics.sh" --bootstrap-server master:9092 --create --topic "$t" \
           --partitions 4 --replication-factor 2 > /data/logs/kafka/create-topics.log 2>&1; then
        log "Kafka 主题创建成功: $t (4 分区)"
        break
      fi
      sleep 3
    done
  done
}

# ---------------------------------------------------------------- Hive
start_hive() {
  local cnt
  cnt="$("$MYSQL_HOME/bin/mysql" -uroot -p123456 -N -B -e \
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='metastore'" 2>/dev/null || echo 0)"
  if [ "${cnt:-0}" = "0" ]; then
    log "初始化 Hive Metastore 元数据库（schematool）..."
    "$HIVE_HOME/bin/schematool" -dbType mysql -initSchema > /data/logs/hive/schematool.log 2>&1 || log "schematool 返回非 0，见日志"
  fi
  if ! port_open 9083; then
    log "启动 Hive Metastore..."
    nohup "$HIVE_HOME/bin/hive" --service metastore > /data/logs/hive/metastore.out 2>&1 &
    echo $! > /data/run/hive-metastore.pid
    wait_for_port "$(node_ip)" 9083 180
  else
    log "Hive Metastore 已运行"
  fi
  if ! port_open 10000; then
    log "启动 HiveServer2..."
    nohup "$HIVE_HOME/bin/hive" --service hiveserver2 > /data/logs/hive/hiveserver2.out 2>&1 &
    echo $! > /data/run/hive-hiveserver2.pid
    wait_for_port "$(node_ip)" 10000 240
  else
    log "HiveServer2 已运行"
  fi
}

# ---------------------------------------------------------------- Spark
start_spark_history() {
  if port_open 18080; then log "Spark HistoryServer 已运行"; return 0; fi
  log "启动 Spark HistoryServer..."
  "$SPARK_HOME/sbin/start-history-server.sh" > /data/logs/spark/history-start.out 2>&1 || true
  wait_for_port "$(node_ip)" 18080 60
}

# ---------------------------------------------------------------- HBase
start_hbase_master() {
  if pgrep -f 'org.apache.hadoop.hbase.master.HMaster' >/dev/null 2>&1; then
    log "HBase HMaster 已运行"
  else
    log "启动 HBase HMaster..."
    "$HBASE_HOME/bin/hbase-daemon.sh" start master > /data/logs/hbase/start-master.out 2>&1 || true
  fi
  wait_for_port "$(node_ip)" 16010 150
}

start_hbase_backup_master() {
  if pgrep -f 'org.apache.hadoop.hbase.master.HMaster' >/dev/null 2>&1; then
    log "HBase 备份 Master 已运行"
  else
    log "启动 HBase 备份 Master..."
    "$HBASE_HOME/bin/hbase-daemon.sh" start master > /data/logs/hbase/start-master.out 2>&1 || true
  fi
}

start_hbase_regionserver() {
  if pgrep -f 'org.apache.hadoop.hbase.regionserver.HRegionServer' >/dev/null 2>&1; then
    log "HBase RegionServer 已运行"
  else
    log "启动 HBase RegionServer..."
    "$HBASE_HOME/bin/hbase-daemon.sh" start regionserver > /data/logs/hbase/start-rs.out 2>&1 || true
  fi
}

# ---------------------------------------------------------------- ClickHouse
start_clickhouse() {
  chown -R clickhouse:clickhouse /data/clickhouse /data/logs/clickhouse 2>/dev/null || true
  if ! port_open 8123; then
    log "启动 ClickHouse..."
    runuser -u clickhouse -- "$CLICKHOUSE_HOME/bin/clickhouse-server" \
      --config-file="$CLICKHOUSE_HOME/etc/clickhouse-server/config.xml" \
      --daemon --pid-file=/data/clickhouse/clickhouse.pid \
      > /data/logs/clickhouse/start.out 2>&1 || log "ClickHouse 启动返回非 0"
    wait_for_http http://$(node_ip):8123/ping 90
  else
    log "ClickHouse 已运行"
  fi
  runuser -u clickhouse -- "$CLICKHOUSE_HOME/bin/clickhouse-client" \
    --query "CREATE DATABASE IF NOT EXISTS shtd_industry" >/dev/null 2>&1 || true
}

# ---------------------------------------------------------------- Redis
start_redis() {
  if port_open 6379; then log "Redis 已运行"; return 0; fi
  log "启动 Redis..."
  "$REDIS_HOME/bin/redis-server" "$REDIS_HOME/conf/redis.conf" || log "Redis 启动返回非 0"
  wait_for_port "$(node_ip)" 6379 30
}

# ---------------------------------------------------------------- DolphinScheduler
start_dolphinscheduler() {
  local cnt
  cnt="$("$MYSQL_HOME/bin/mysql" -uroot -p123456 -N -B -e \
        "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='dolphinscheduler'" 2>/dev/null || echo 0)"
  if [ "${cnt:-0}" = "0" ]; then
    log "初始化 DolphinScheduler 数据库（dolphinscheduler_mysql.sql）..."
    "$MYSQL_HOME/bin/mysql" -uroot -p123456 dolphinscheduler \
      < "$DS_HOME/standalone-server/conf/sql/dolphinscheduler_mysql.sql" \
      > /data/logs/dolphinscheduler/init-db.log 2>&1 || log "DS 数据库初始化返回非 0，见日志"
  fi
  if pgrep -f 'org.apache.dolphinscheduler.StandaloneServer' >/dev/null 2>&1; then
    log "DolphinScheduler 已运行"
  else
    log "启动 DolphinScheduler standalone-server..."
    ( cd "$DS_HOME/standalone-server" && \
      nohup env -u DOLPHINSCHEDULER_HOME bash bin/start.sh \
        > /data/logs/dolphinscheduler/standalone.out 2>&1 & echo $! > /data/run/ds-start.pid )
  fi
  wait_for_port "$(node_ip)" 12345 240
}

# ---------------------------------------------------------------- Azkaban
start_azkaban() {
  if port_open 8081; then log "Azkaban 已运行"; return 0; fi
  log "启动 Azkaban solo-server..."
  ( cd "$AZKABAN_HOME" && nohup bash bin/start-solo.sh > /data/logs/azkaban/start.out 2>&1 & )
  wait_for_port "$(node_ip)" 8081 150
}

# ================================================================ 总启动流程
start_all() {
  mkdir -p /data/logs /data/run
  log "========== 启动节点 $NODE_HOST 的大数据服务 =========="

  start_zookeeper

  if [ "$NODE_HOST" = "master" ]; then
    start_mysql
    start_hdfs_master_namenode
    start_datanode
    wait_hdfs_ready
    start_yarn_master
    start_kafka
    create_kafka_topics
    start_clickhouse
    start_redis
    start_hive
    start_spark_history
    start_hbase_master
    start_dolphinscheduler
    start_azkaban
  else
    # 从节点先等 Master 的 NameNode 就绪
    wait_for_port master 9870 240 || true
    start_datanode
    if [ "$NODE_HOST" = "slave1" ]; then start_secondarynamenode; fi
    wait_for_port master 8032 180 || true
    start_nodemanager
    start_kafka
    # 等 Master 的 HMaster 启动后再起 RegionServer
    wait_for_port master 16010 300 || true
    if [ "$NODE_HOST" = "slave1" ]; then start_hbase_backup_master; fi
    start_hbase_regionserver
  fi

  touch /run/bigdata-ready
  log "========== 节点 $NODE_HOST 启动流程结束 =========="
}

# ================================================================ 停止流程
stop_all() {
  log "========== 停止节点 $NODE_HOST 的服务 =========="
  # Azkaban
  if [ -x "$AZKABAN_HOME/bin/shutdown-solo.sh" ]; then
    ( cd "$AZKABAN_HOME" && timeout 20 bash bin/shutdown-solo.sh >/dev/null 2>&1 ) || true
  fi
  pkill -TERM -f 'org.apache.dolphinscheduler.StandaloneServer' 2>/dev/null || true
  # Hive
  pkill -TERM -f 'org.apache.hive.service.server.HiveServer2' 2>/dev/null || true
  pkill -TERM -f 'org.apache.hadoop.hive.metastore.HiveMetaStore' 2>/dev/null || true
  # Redis
  if port_open 6379; then "$REDIS_HOME/bin/redis-cli" -h 127.0.0.1 shutdown >/dev/null 2>&1 || true; fi
  # ClickHouse
  if [ -f /data/clickhouse/clickhouse.pid ]; then
    kill -TERM "$(cat /data/clickhouse/clickhouse.pid)" 2>/dev/null || true
  fi
  # Spark history
  timeout 20 "$SPARK_HOME/sbin/stop-history-server.sh" >/dev/null 2>&1 || true
  # HBase
  timeout 20 "$HBASE_HOME/bin/hbase-daemon.sh" stop regionserver >/dev/null 2>&1 || true
  timeout 20 "$HBASE_HOME/bin/hbase-daemon.sh" stop master >/dev/null 2>&1 || true
  # Kafka
  timeout 20 "$KAFKA_HOME/bin/kafka-server-stop.sh" >/dev/null 2>&1 || true
  # YARN / MapReduce / HDFS
  timeout 20 "$HADOOP_HOME/bin/mapred" --daemon stop historyserver >/dev/null 2>&1 || true
  timeout 20 "$HADOOP_HOME/bin/yarn" --daemon stop nodemanager >/dev/null 2>&1 || true
  timeout 20 "$HADOOP_HOME/bin/yarn" --daemon stop resourcemanager >/dev/null 2>&1 || true
  timeout 20 "$HADOOP_HOME/bin/hdfs" --daemon stop secondarynamenode >/dev/null 2>&1 || true
  timeout 20 "$HADOOP_HOME/bin/hdfs" --daemon stop datanode >/dev/null 2>&1 || true
  timeout 20 "$HADOOP_HOME/bin/hdfs" --daemon stop namenode >/dev/null 2>&1 || true
  # MySQL
  if port_open 3306; then
    "$MYSQL_HOME/bin/mysqladmin" -uroot -p123456 shutdown >/dev/null 2>&1 || true
  fi
  # ZooKeeper
  timeout 15 "$ZOOKEEPER_HOME/bin/zkServer.sh" stop >/dev/null 2>&1 || true
  log "停止流程结束"
}

status_all() {
  local p
  echo "节点: $NODE_HOST ($(getent hosts "$NODE_HOST" | awk '{print $1}'))"
  for p in 2181 3306 9870 9864 9868 8032 8042 19888 9092 9083 10000 16010 16030 8123 6379 12345 8081 18080; do
    if port_open "$p"; then echo "  端口 $p: 监听"; else echo "  端口 $p: -"; fi
  done
}

case "${1:-}" in
  start-all) start_all ;;
  stop-all)  stop_all ;;
  status)    status_all ;;
  *) echo "用法: $0 {start-all|stop-all|status}"; exit 2 ;;
esac

#!/bin/bash
# 大数据平台组件环境变量（所有节点通用）
export JAVA_HOME=/opt/module/jdk1.8.0_202
export JRE_HOME=$JAVA_HOME/jre
export HADOOP_HOME=/opt/module/hadoop-3.1.3
export HADOOP_CONF_DIR=$HADOOP_HOME/etc/hadoop
export YARN_CONF_DIR=$HADOOP_CONF_DIR
export HADOOP_LOG_DIR=/data/logs/hadoop
export HADOOP_PID_DIR=/data/run/hadoop
export HIVE_HOME=/opt/module/apache-hive-3.1.2-bin
export HIVE_CONF_DIR=$HIVE_HOME/conf
export HBASE_HOME=/opt/module/hbase-2.2.3
export ZOOKEEPER_HOME=/opt/module/apache-zookeeper-3.5.7-bin
export ZK_HOME=$ZOOKEEPER_HOME
export KAFKA_HOME=/opt/module/kafka_2.12-2.4.1
export SPARK_HOME=/opt/module/spark-3.1.1-bin-hadoop3.2
export FLINK_HOME=/opt/module/flink-1.14.0
export FLUME_HOME=/opt/module/apache-flume-1.9.0-bin
export SCALA_HOME=/opt/module/scala-2.12.15
export MAVEN_HOME=/opt/module/apache-maven-3.8.8
export MYSQL_HOME=/opt/module/mysql-5.7.38
export CLICKHOUSE_HOME=/opt/module/clickhouse
export REDIS_HOME=/opt/module/redis-6.2.6
export AZKABAN_HOME=/opt/module/azkaban-solo-server
export DS_HOME=/opt/module/apache-dolphinscheduler-3.1.4-bin

export PATH=$JAVA_HOME/bin:$HADOOP_HOME/bin:$HADOOP_HOME/sbin:$HIVE_HOME/bin:$HBASE_HOME/bin:$ZOOKEEPER_HOME/bin:$KAFKA_HOME/bin:$SPARK_HOME/bin:$SPARK_HOME/sbin:$FLINK_HOME/bin:$FLUME_HOME/bin:$SCALA_HOME/bin:$MAVEN_HOME/bin:$MYSQL_HOME/bin:$CLICKHOUSE_HOME/bin:$REDIS_HOME/bin:$PATH

# 供 Flink on YARN / HBase / Hive 等使用 Hadoop 3.1.3 的类路径
if [ -z "${HADOOP_CLASSPATH:-}" ] && [ -x "$HADOOP_HOME/bin/hadoop" ]; then
  export HADOOP_CLASSPATH="$($HADOOP_HOME/bin/hadoop classpath 2>/dev/null || true)"
fi

#!/usr/bin/env bash
# 下载赛项所需组件的安装包到 packages/ 目录（优先使用华为云镜像）
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG="$ROOT/packages"
mkdir -p "$PKG"

APACHE="${APACHE_MIRROR:-https://mirrors.huaweicloud.com/apache}"
MAVEN="${MAVEN_MIRROR:-https://mirrors.huaweicloud.com/repository/maven}"
HUAWEI="${HUAWEI_MIRROR:-https://mirrors.huaweicloud.com}"
GH="${GH_PROXY:-https://v4.gh-proxy.org/}"
FORCE="${FORCE:-0}"
JOBS="${JOBS:-4}"

# 名称|下载地址
FILES=(
"hadoop-3.1.3.tar.gz|$APACHE/hadoop/common/hadoop-3.1.3/hadoop-3.1.3.tar.gz"
"apache-zookeeper-3.5.7-bin.tar.gz|$APACHE/zookeeper/zookeeper-3.5.7/apache-zookeeper-3.5.7-bin.tar.gz"
"apache-hive-3.1.2-bin.tar.gz|$APACHE/hive/hive-3.1.2/apache-hive-3.1.2-bin.tar.gz"
"apache-flume-1.9.0-bin.tar.gz|$APACHE/flume/1.9.0/apache-flume-1.9.0-bin.tar.gz"
"kafka_2.12-2.4.1.tgz|$APACHE/kafka/2.4.1/kafka_2.12-2.4.1.tgz"
"spark-3.1.1-bin-hadoop3.2.tgz|$APACHE/spark/spark-3.1.1/spark-3.1.1-bin-hadoop3.2.tgz"
"flink-1.14.0-bin-scala_2.12.tgz|$APACHE/flink/flink-1.14.0/flink-1.14.0-bin-scala_2.12.tgz"
"hbase-2.2.3-bin.tar.gz|$APACHE/hbase/2.2.3/hbase-2.2.3-bin.tar.gz"
"apache-dolphinscheduler-3.1.4-bin.tar.gz|$APACHE/dolphinscheduler/3.1.4/apache-dolphinscheduler-3.1.4-bin.tar.gz"
"apache-maven-3.8.8-bin.tar.gz|$APACHE/maven/maven-3/3.8.8/binaries/apache-maven-3.8.8-bin.tar.gz"
"jdk-8u202-linux-x64.tar.gz|$HUAWEI/java/jdk/8u202-b08/jdk-8u202-linux-x64.tar.gz"
"mysql-5.7.38-linux-glibc2.12-x86_64.tar.gz|$HUAWEI/mysql/Downloads/MySQL-5.7/mysql-5.7.38-linux-glibc2.12-x86_64.tar.gz"
"redis-6.2.6.tar.gz|https://download.redis.io/releases/redis-6.2.6.tar.gz"
"node-v8.10.0-linux-x64.tar.gz|$HUAWEI/nodejs/v8.10.0/node-v8.10.0-linux-x64.tar.gz"
"gradle-4.6-all.zip|$HUAWEI/gradle/gradle-4.6-all.zip"
"scala-2.12.15.tgz|${GH}https://github.com/scala/scala/releases/download/v2.12.15/scala-2.12.15.tgz"
"clickhouse-common-static-21.9.4.35.tgz|${GH}https://github.com/ClickHouse/ClickHouse/releases/download/v21.9.4.35-stable/clickhouse-common-static-21.9.4.35.tgz"
"clickhouse-server-21.9.4.35.tgz|${GH}https://github.com/ClickHouse/ClickHouse/releases/download/v21.9.4.35-stable/clickhouse-server-21.9.4.35.tgz"
"clickhouse-client-21.9.4.35.tgz|${GH}https://github.com/ClickHouse/ClickHouse/releases/download/v21.9.4.35-stable/clickhouse-client-21.9.4.35.tgz"
"hudi-spark3.1-bundle_2.12-0.12.0.jar|$MAVEN/org/apache/hudi/hudi-spark3.1-bundle_2.12/0.12.0/hudi-spark3.1-bundle_2.12-0.12.0.jar"
"mysql-connector-java-5.1.49.jar|$MAVEN/mysql/mysql-connector-java/5.1.49/mysql-connector-java-5.1.49.jar"
"mysql-connector-java-8.0.28.jar|$MAVEN/mysql/mysql-connector-java/8.0.28/mysql-connector-java-8.0.28.jar"
"azkaban-3.84.4-source.tar.gz|${GH}https://github.com/azkaban/azkaban/archive/refs/tags/3.84.4.tar.gz"
)

download_one() {
  local name="${1%%|*}"; local url="${1#*|}"
  local dest="$PKG/$name"; local tmp="$PKG/$name.part"
  if [ "$FORCE" != "1" ] && [ -s "$dest" ]; then
    echo "[跳过] $name"
    return 0
  fi
  echo "[下载] $name"
  rm -f "$tmp"
  curl -fsSL --no-progress-meter --retry 5 --retry-delay 3 --connect-timeout 20 --speed-limit 1024 --speed-time 60 \
       -o "$tmp" "$url" </dev/null
  mv -f "$tmp" "$dest"
  echo "[完成] $name ($(du -h "$dest" | cut -f1))"
}

running=0
for spec in "${FILES[@]}"; do
  download_one "$spec" &
  running=$((running + 1))
  if [ "$running" -ge "$JOBS" ]; then
    wait -n || { echo "下载失败"; exit 1; }
    running=$((running - 1))
  fi
done
wait
echo "全部安装包已就绪: $PKG"

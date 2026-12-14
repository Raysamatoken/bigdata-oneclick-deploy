#!/usr/bin/env bash
# 对部署好的大数据 Docker 集群做组件可用性验证（在宿主机执行）
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PASS=0; FAIL=0; SKIP=0
FAILED_ITEMS=()

green() { printf '\033[1;32m%s\033[0m' "$*"; }
red()   { printf '\033[1;31m%s\033[0m' "$*"; }
yellow(){ printf '\033[1;33m%s\033[0m' "$*"; }

pass() { PASS=$((PASS+1)); printf '  [%s] %s\n' "$(green PASS)" "$*"; }
fail() { FAIL=$((FAIL+1)); FAILED_ITEMS+=("$*"); printf '  [%s] %s\n' "$(red FAIL)" "$*"; }
skip() { SKIP=$((SKIP+1)); printf '  [%s] %s\n' "$(yellow SKIP)" "$*"; }
section() { printf '\n== %s ==\n' "$*"; }

# 在指定节点容器内以登录 shell 执行命令
dexec() {
  local node="$1"; shift
  docker exec "bigdata-$node" bash -lc "$*"
}

# check_contains <描述> <期望子串> <超时秒> <命令...>
check_contains() {
  local desc="$1" expect="$2" tmo="$3"; shift 3
  local out rc
  out="$(timeout "$tmo" "$@" 2>&1)"; rc=$?
  if [ $rc -eq 0 ] && grep -qF -- "$expect" <<<"$out"; then
    pass "$desc"
  else
    fail "$desc（期望: '$expect'，退出码 $rc）"
    if [ -n "${VERIFY_DEBUG:-}" ]; then tail -20 <<<"$out" | sed 's/^/      /'; fi
  fi
}

check_http() {
  local desc="$1" url="$2" re="${3:-^2}" code
  code="$(curl -s -m 10 -o /dev/null -w '%{http_code}' "$url" 2>/dev/null || echo 000)"
  if [[ "$code" =~ $re ]]; then pass "$desc (HTTP $code)"; else fail "$desc（HTTP $code, $url）"; fi
}

# ============================================================ 1. 容器与 SSH
section "1. 容器与 SSH"
for n in master slave1 slave2; do
  st="$(docker inspect -f '{{.State.Status}}' "bigdata-$n" 2>/dev/null || echo missing)"
  if [ "$st" = "running" ]; then pass "容器 bigdata-$n 运行中"; else fail "容器 bigdata-$n 状态: $st"; fi
done
check_contains "master 免密 SSH 到 slave1" "slave1" 20 \
  docker exec bigdata-master ssh -o BatchMode=yes -o ConnectTimeout=5 slave1 hostname
check_contains "master 免密 SSH 到 slave2" "slave2" 20 \
  docker exec bigdata-master ssh -o BatchMode=yes -o ConnectTimeout=5 slave2 hostname
check_contains "slave1 免密 SSH 到 master" "master" 20 \
  docker exec bigdata-slave1 ssh -o BatchMode=yes -o ConnectTimeout=5 master hostname

# ============================================================ 2. ZooKeeper
section "2. ZooKeeper 3.5.7（3 节点集群）"
leader_count=0; zk_ok=0
for n in master slave1 slave2; do
  out="$(timeout 20 docker exec "bigdata-$n" bash -lc 'zkServer.sh status' 2>&1 || true)"
  if grep -qE 'Mode: (leader|follower)' <<<"$out"; then
    zk_ok=$((zk_ok+1))
    grep -q 'Mode: leader' <<<"$out" && leader_count=$((leader_count+1))
  fi
done
if [ $zk_ok -eq 3 ] && [ $leader_count -eq 1 ]; then
  pass "ZooKeeper 三节点均正常（1 leader / 2 follower）"
else
  fail "ZooKeeper 状态异常（正常节点 $zk_ok/3，leader 数 $leader_count）"
fi

# ============================================================ 3. HDFS
section "3. HDFS（NameNode master + DataNode×3 + SecondaryNameNode slave1）"
out="$(timeout 60 docker exec bigdata-master bash -lc 'hdfs dfsadmin -report' 2>&1 || true)"
dn="$(grep -oE 'Live datanodes \([0-9]+\)' <<<"$out" | grep -oE '[0-9]+' | head -1 || true)"
if [ "${dn:-0}" = "3" ]; then pass "HDFS Live DataNode 数量 = 3"; else fail "HDFS Live DataNode 数量 = ${dn:-0}（期望 3）"; fi
check_contains "HDFS 读写往返测试" "hdfs-verify-ok" 60 \
  docker exec bigdata-master bash -lc 'echo hdfs-verify-ok | hdfs dfs -put -f - /test/verify.txt && hdfs dfs -cat /test/verify.txt && hdfs dfs -rm -f /test/verify.txt >/dev/null'
check_contains "SecondaryNameNode 进程存在" "SecondaryNameNode" 20 \
  docker exec bigdata-slave1 bash -lc 'jps | grep SecondaryNameNode'

# ============================================================ 4. YARN
section "4. YARN 3.1.3"
rm_out="$(curl -s -m 10 http://127.0.0.1:8088/ws/v1/cluster/nodes 2>/dev/null || true)"
run_nodes="$(grep -oE '"state"[[:space:]]*:[[:space:]]*"RUNNING"' <<<"$rm_out" | wc -l | tr -d ' ')"
if [ "${run_nodes:-0}" -ge 3 ]; then pass "YARN NodeManager 运行数 = $run_nodes"; else fail "YARN NodeManager 运行数 = ${run_nodes:-0}（期望 3）"; fi
check_http "YARN ResourceManager Web UI" "http://127.0.0.1:8088/" "^[23]"
check_http "HDFS NameNode Web UI" "http://127.0.0.1:9870/" "^2"

# ============================================================ 5. Spark on YARN + Hudi
section "5. Spark 3.1.1 on YARN / Hudi 0.12.0"
check_contains "SparkPi on YARN 运行成功" "Pi is roughly" 300 \
  docker exec bigdata-master bash -lc 'spark-submit --master yarn --deploy-mode client --class org.apache.spark.examples.SparkPi $SPARK_HOME/examples/jars/spark-examples_2.12-3.1.1.jar 2'
check_contains "spark-sql 加载 Hudi 扩展可执行查询" "hudi_spark_ok" 300 \
  docker exec bigdata-master bash -lc 'spark-sql -S -e "SELECT '\''hudi_spark_ok'\'' AS ok"'
check_contains "Hudi Spark Bundle 已集成到 Spark jars" "hudi-spark3.1-bundle_2.12-0.12.0.jar" 20 \
  docker exec bigdata-master bash -lc 'ls $SPARK_HOME/jars | grep hudi'
check_contains "Spark HistoryServer 进程存在" "HistoryServer" 20 \
  docker exec bigdata-master bash -lc 'jps | grep HistoryServer'
check_http "Spark HistoryServer Web UI" "http://127.0.0.1:18080/" "^2"

# ============================================================ 6. Hive
section "6. Hive 3.1.2（Metastore + HiveServer2）"
check_contains "HiveServer2 beeline 查询成功" "default" 180 \
  docker exec bigdata-master bash -lc 'beeline -u "jdbc:hive2://master:10000/default" -n root --silent=true --outputformat=tsv2 -e "show databases;"'
check_contains "Hive Metastore 元数据库已初始化" "metastore" 20 \
  docker exec bigdata-master bash -lc 'mysql -uroot -p123456 -N -B -e "SHOW DATABASES LIKE '\''metastore'\''"'

# ============================================================ 7. HBase
section "7. HBase 2.2.3（HMaster master + 备份 Master slave1 + RegionServer×2）"
hb_out="$(printf "create 'verify_tbl','cf'\nlist\ndisable 'verify_tbl'\ndrop 'verify_tbl'\n" | \
  timeout 180 docker exec -i bigdata-master bash -lc 'hbase shell -n' 2>&1 || true)"
if grep -q "verify_tbl" <<<"$hb_out" && ! grep -q "ERROR" <<<"$hb_out"; then
  pass "HBase 建表/列表/删表成功"
else
  fail "HBase 建表/删表失败"
  [ -n "${VERIFY_DEBUG:-}" ] && tail -20 <<<"$hb_out" | sed 's/^/      /'
fi
check_contains "HBase RegionServer 数量" "2 servers" 20 \
  docker exec bigdata-master bash -lc 'echo "status" | hbase shell -n 2>/dev/null'
check_http "HBase Master Web UI" "http://127.0.0.1:16010/" "^2"

# ============================================================ 8. Kafka
section "8. Kafka 2.4.1（3 broker）"
for t in ChangeRecord ProduceRecord EnvironmentData; do
  out="$(timeout 30 docker exec bigdata-master bash -lc "kafka-topics.sh --bootstrap-server master:9092 --describe --topic $t" 2>&1 || true)"
  pc="$(grep -c 'Partition:' <<<"$out")"
  if [ "${pc:-0}" = "4" ]; then pass "Kafka 主题 $t 存在且分区数为 4"; else fail "Kafka 主题 $t 分区数=${pc:-0}（期望 4）"; fi
done
# 生产/消费冒烟测试
smoke_ok=0
timeout 30 docker exec bigdata-master bash -lc 'kafka-topics.sh --bootstrap-server master:9092 --create --if-not-exists --topic _verify_smoke --partitions 1 --replication-factor 2' >/dev/null 2>&1 || true
if echo "kafka-verify-msg" | timeout 30 docker exec -i bigdata-master bash -lc 'kafka-console-producer.sh --broker-list master:9092 --topic _verify_smoke' >/dev/null 2>&1; then
  cons="$(timeout 40 docker exec bigdata-master bash -lc 'kafka-console-consumer.sh --bootstrap-server master:9092 --topic _verify_smoke --from-beginning --max-messages 1 --timeout-ms 15000' 2>/dev/null || true)"
  grep -q "kafka-verify-msg" <<<"$cons" && smoke_ok=1
fi
timeout 30 docker exec bigdata-master bash -lc 'kafka-topics.sh --bootstrap-server master:9092 --delete --topic _verify_smoke' >/dev/null 2>&1 || true
if [ $smoke_ok -eq 1 ]; then pass "Kafka 生产/消费冒烟测试通过"; else fail "Kafka 生产/消费冒烟测试失败"; fi

# ============================================================ 9. MySQL
section "9. MySQL 5.7"
check_contains "MySQL root/123456 本地连接" "mysql-ok" 20 \
  docker exec bigdata-master bash -lc 'mysql -uroot -p123456 -N -B -e "SELECT '\''mysql-ok'\''"'
check_contains "MySQL 远程连接（slave1 -> master）" "remote-ok" 20 \
  docker exec bigdata-slave1 bash -lc 'mysql -h master -uroot -p123456 -N -B -e "SELECT '\''remote-ok'\''"'
check_contains "MySQL 业务库已创建（metastore/shtd_industry/dolphinscheduler/azkaban）" "4" 20 \
  docker exec bigdata-master bash -lc 'mysql -uroot -p123456 -N -B -e "SELECT COUNT(*) FROM information_schema.schemata WHERE schema_name IN ('\''metastore'\'','\''shtd_industry'\'','\''dolphinscheduler'\'','\''azkaban'\'')"'

# ============================================================ 10. ClickHouse
section "10. ClickHouse 21.9.4（单节点 master）"
check_contains "ClickHouse HTTP ping" "Ok." 15 curl -fsS http://127.0.0.1:8123/ping
check_contains "ClickHouse 版本 21.9.4" "21.9.4" 20 \
  docker exec bigdata-master bash -lc 'clickhouse-client -q "SELECT version()"'
check_contains "ClickHouse 数据库 shtd_industry 存在" "shtd_industry" 20 \
  docker exec bigdata-master bash -lc 'clickhouse-client -q "SHOW DATABASES"'

# ============================================================ 11. Redis
section "11. Redis 6.2.6（单节点 master）"
check_contains "Redis PING" "PONG" 15 \
  docker exec bigdata-master bash -lc 'redis-cli ping'
check_contains "Redis 版本 6.2.6" "6.2.6" 15 \
  docker exec bigdata-master bash -lc 'redis-cli info server | grep redis_version'

# ============================================================ 12. Flink
section "12. Flink 1.14.0（YARN per-job 模式）"
check_contains "Flink 版本 1.14.0" "1.14.0" 30 \
  docker exec bigdata-master bash -lc 'flink --version'
check_contains "Flink 示例任务在 YARN 上运行成功" "Job has been submitted" 300 \
  docker exec bigdata-master bash -lc 'flink run -t yarn-per-job $FLINK_HOME/examples/batch/WordCount.jar'

# ============================================================ 13. Flume
section "13. Flume 1.9.0"
check_contains "Flume 版本 1.9.0" "1.9.0" 30 \
  docker exec bigdata-master bash -lc 'flume-ng version'

# ============================================================ 14. DolphinScheduler
section "14. DolphinScheduler 3.1.4（standalone-server on master）"
schemas_tables="$(timeout 20 docker exec bigdata-master bash -lc 'mysql -uroot -p123456 -N -B -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='\''dolphinscheduler'\''"' 2>/dev/null | tr -d '[:space:]')"
if [ "${schemas_tables:-0}" -ge 60 ]; then pass "DolphinScheduler MySQL 元数据表已初始化（${schemas_tables} 张表）"; else fail "DolphinScheduler 元数据表数=${schemas_tables:-0}（期望 >=60）"; fi
code="$(curl -s -m 10 -o /dev/null -w '%{http_code}' http://127.0.0.1:12345/dolphinscheduler/ui/ 2>/dev/null || echo 000)"
if [[ "$code" =~ ^(200|301|302)$ ]]; then pass "DolphinScheduler Web UI 可访问 (HTTP $code)"; else fail "DolphinScheduler Web UI 不可访问 (HTTP $code)"; fi

# ============================================================ 15. Azkaban
section "15. Azkaban 3.84.4（solo-server on master）"
check_contains "Azkaban 进程存在" "AzkabanSingleServer" 20 \
  docker exec bigdata-master bash -lc 'jps | grep AzkabanSingleServer'
code="$(curl -s -m 10 -o /dev/null -w '%{http_code}' http://127.0.0.1:8081/ 2>/dev/null || echo 000)"
if [[ "$code" =~ ^(200|301|302)$ ]]; then pass "Azkaban Web UI 可访问 (HTTP $code)"; else fail "Azkaban Web UI 不可访问 (HTTP $code)"; fi

# ============================================================ 汇总
echo
echo "================ 验证结果汇总 ================"
printf '通过: %s  失败: %s  跳过: %s\n' "$PASS" "$FAIL" "$SKIP"
if [ $FAIL -gt 0 ]; then
  echo "失败项:"
  printf '  - %s\n' "${FAILED_ITEMS[@]}"
  exit 1
fi
echo "全部验证项通过"

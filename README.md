# 楚怡杯·大数据应用开发赛项 Docker 一键部署环境

> 完整部署手册（部署说明 + 全部脚本 + 配置模板）：[楚怡杯大数据Docker环境部署文档.md](楚怡杯大数据Docker环境部署文档.md)
> 仓库 `legacy/` 目录为早期 Ubuntu 单机部署脚本归档，与本 Docker 三节点方案相互独立。

根据《GZ033 大数据应用开发赛项规程（发布版）》的“软件环境”清单，把赛项需要的大数据平台组件装进
**3 个 CentOS 7 容器节点（master / slave1 / slave2）**，复刻赛场服务器的完全分布式环境，并提供一键部署脚本。

> 组件版本严格按规程：Hadoop 3.1.3（含 YARN）、ZooKeeper 3.5.7、Hive 3.1.2、Hudi 0.12.0、
> ClickHouse 21.9.4、Flume 1.9.0、Kafka 2.4.1、Spark 3.1.1、Flink 1.14.0、Redis 6.2.6、
> HBase 2.2.3、Azkaban 3.84.4、DolphinScheduler 3.1.4、MySQL 5.7、JDK 1.8、Maven、Scala 2.12。

---

## 一、一键部署

前置条件：Linux 宿主机已安装 Docker（含 `docker compose` 插件），当前用户在 `docker` 组；
磁盘预留 ≥ 25GB（安装包约 3.3GB + 镜像约 12GB）；内存建议 ≥ 16GB（默认每个节点 YARN 8GB 可调）。

```bash
cd bigdata-oneclick-deploy
./deploy.sh up          # 下载安装包 → 构建 Azkaban/节点镜像 → 启动三节点 → 自动验证
```

首次执行会依次完成：

1. `scripts/download-packages.sh`：从华为云镜像（`https://mirrors.huaweicloud.com/apache/` 等）下载全部安装包到 `packages/`；
2. `scripts/build-azkaban.sh`：Azkaban 3.84.4 官方只提供源码包，用 Gradle 4.6 + JDK8 在容器内构建 `azkaban-solo-server` 分发包；
3. `docker build`：以 CentOS 7 为基础镜像，解压安装全部组件到 `/opt/module` 并生成节点镜像 `bigdata-node:3.0`（首次约 5–15 分钟，主要是解压和写入大镜像层）；
4. `docker compose up -d`：启动 master / slave1 / slave2 三个容器，容器入口脚本按依赖顺序启动各组件；
5. `scripts/verify.sh`：逐项验证 ZooKeeper、HDFS、YARN、Spark on YARN、Hudi、Hive、HBase、Kafka、MySQL、
   ClickHouse、Redis、Flink、Flume、DolphinScheduler、Azkaban 及 SSH 免密登录（共 42 项检查）。

常用命令：

| 命令 | 作用 |
| --- | --- |
| `./deploy.sh up` | 一键部署 + 验证（已部署时幂等） |
| `./deploy.sh up --rebuild` | 强制重建镜像并重新部署 |
| `./deploy.sh verify` | 只做可用性验证 |
| `./deploy.sh status` | 查看容器状态与各节点监听端口 |
| `./deploy.sh logs [master\|slave1\|slave2]` | 查看容器日志 |
| `./deploy.sh exec master` | 进入节点容器（bash） |
| `./deploy.sh stop` / `start` | 停止 / 启动容器（保留容器与数据） |
| `./deploy.sh down` | 删除容器与网络（保留数据卷） |
| `./deploy.sh destroy --yes` | 彻底删除容器、网络与数据卷（重置环境） |
| `./deploy.sh help` | 查看帮助 |

SSH 登录（三个节点密码均为 `123456`，已配置 root 免密互登）：

```bash
ssh -p 2222 root@127.0.0.1   # master
ssh -p 2223 root@127.0.0.1   # slave1
ssh -p 2224 root@127.0.0.1   # slave2
```

---

## 二、集群拓扑与端口

| 主机名 | 容器名 | 容器固定 IP | 部署角色 |
| --- | --- | --- | --- |
| master | bigdata-master | 172.30.0.10 | NameNode、ResourceManager、JobHistoryServer、HMaster、ZooKeeper(1)、Kafka(0)、Hive Metastore + HiveServer2、MySQL、ClickHouse、Redis、Spark HistoryServer、DolphinScheduler、Azkaban |
| slave1 | bigdata-slave1 | 172.30.0.11 | DataNode、NodeManager、SecondaryNameNode、ZooKeeper(2)、Kafka(1)、HBase 备份 Master + RegionServer |
| slave2 | bigdata-slave2 | 172.30.0.12 | DataNode、NodeManager、ZooKeeper(3)、Kafka(2)、HBase RegionServer |

容器内 `master / slave1 / slave2` 通过 `/etc/hosts` 与 docker 网络 DNS 解析；三个容器均安装全部组件，只是按主机名承担不同角色。

宿主机端口映射（`127.0.0.1`）：

| 宿主机端口 | 组件 / 入口 | 说明 |
| --- | --- | --- |
| 2222 / 2223 / 2224 | SSH | master / slave1 / slave2 |
| 9870 | HDFS NameNode UI | http://127.0.0.1:9870 |
| 8088 | YARN ResourceManager UI | http://127.0.0.1:8088 |
| 19888 | MapReduce JobHistory UI | http://127.0.0.1:19888 |
| 10000 / 10002 | HiveServer2 / Web UI | JDBC `jdbc:hive2://127.0.0.1:10000/default` |
| 9083 | Hive Metastore | thrift://master:9083 |
| 16010 / 16011 | HBase Master UI | master / slave1 备份 Master |
| 16030 / 16031 | HBase RegionServer UI | slave1 / slave2 |
| 2181 | ZooKeeper | 集群内部也使用 2181 |
| 9092 / 9093 / 9094 | Kafka broker 0/1/2 | advertised 地址分别为 master/slave1/slave2:9092 |
| 3306 | MySQL 5.7 | root / 123456（已开远程） |
| 8123 / 9001 | ClickHouse HTTP / TCP | **TCP 改为 9001**，避免与 HDFS 9000 冲突 |
| 6379 | Redis 6.2.6 | 无密码，已开远程 |
| 18080 | Spark HistoryServer UI | |
| 12345 | DolphinScheduler API/UI | http://127.0.0.1:12345/dolphinscheduler/ui/ |
| 8081 | Azkaban Web UI | 账号 `azkaban` / `azkaban` |
| 8042 / 8043 / 8044 | NodeManager UI | master / slave1 / slave2 |
| 9864 / 9865 / 9866 | DataNode UI | master / slave1 / slave2 |

> 宿主机也可以直接访问容器 IP（如 `http://172.30.0.11:8042`、`http://172.30.0.12:16030`）；节点间通信一律使用
> `master/slave1/slave2:端口`。

默认账号：

- 容器 root：`root / 123456`
- MySQL：`root / 123456`（`root@'%'` 可远程）；预建库：`metastore`、`shtd_industry`、`dolphinscheduler`、`azkaban`
- Azkaban：`azkaban / azkaban`
- DolphinScheduler：`admin / dolphinscheduler123`
- ClickHouse：`default` 用户无密码（`clickhouse-client` 默认连 9001）
- Redis：无密码

---

## 三、安装位置与配置（容器内）

- 组件安装目录：`/opt/module/`（官方解压目录 + 同名软链接，如 `/opt/module/hadoop` → `hadoop-3.1.3`）
- 原始安装包：宿主机 `packages/` 目录以只读方式挂载到容器 `/opt/host-packages`
  （对应样题中“从宿主机 /opt 目录复制安装包到容器 /opt/software”，可练习 `cp /opt/host-packages/hadoop-3.1.3.tar.gz /opt/software/`）
- 环境变量：`/etc/profile.d/bigdata.sh`（JAVA_HOME、HADOOP_HOME、HIVE_HOME、HBASE_HOME、SPARK_HOME、FLINK_HOME、KAFKA_HOME 等）
- 数据目录：`/data`（命名卷 `bigdata-master-data` / `bigdata-slave1-data` / `bigdata-slave2-data`）
  - HDFS：`/data/hadoop/{namenode,datanode}`；ZooKeeper：`/data/zookeeper`；Kafka：`/data/kafka-logs`
  - MySQL：`/data/mysql`；ClickHouse：`/data/clickhouse`；Redis：`/data/redis`；Azkaban：`/data/azkaban`
  - 日志：`/data/logs/<组件>/`
- 配置渲染：`scripts/container/bootstrap.sh` 在容器首次创建时依据主机名（master/slave1/slave2）渲染
  `config/templates/` 下的模板；之后 `docker restart` 或 `./deploy.sh start` 不会覆盖你手动修改的配置。
- 服务启停脚本：`/opt/bigdata-deploy/scripts/services.sh start-all | stop-all | status`
- K8s 节点启动顺序（入口脚本自动执行）：ZooKeeper → MySQL（master）→ HDFS（格式化 NameNode、启动 NameNode/DataNode/SNN、创建 HDFS 目录）
  → YARN → Kafka（创建 `ChangeRecord` / `ProduceRecord` / `EnvironmentData` 三个 4 分区主题）→ Hive → Spark HistoryServer
  → HBase → ClickHouse/Redis → DolphinScheduler → Azkaban。

### 各组件启停命令（容器内）

```bash
# ZooKeeper
zkServer.sh start|stop|status
# HDFS / YARN
hdfs --daemon start|stop namenode|datanode|secondarynamenode
yarn --daemon start|stop resourcemanager|nodemanager
mapred --daemon start|stop historyserver
# Hive（master）
hive --service metastore &
hive --service hiveserver2 &
# HBase
hbase-daemon.sh start|stop master
hbase-daemon.sh start|stop regionserver
# Kafka
kafka-server-start.sh -daemon $KAFKA_HOME/config/server.properties
kafka-server-stop.sh
# Spark / Flink 按需提交，无常驻服务（Spark HistoryServer 除外）
$SPARK_HOME/sbin/start-history-server.sh
# ClickHouse / Redis / MySQL
runuser -u clickhouse -- clickhouse-server --config-file=$CLICKHOUSE_HOME/etc/clickhouse-server/config.xml --daemon
redis-server $REDIS_HOME/conf/redis.conf
mysqld --defaults-file=/etc/my.cnf --user=mysql --daemonize
# DolphinScheduler standalone-server（master）
cd $DS_HOME/standalone-server && bash bin/start.sh
# Azkaban solo-server（master）
cd $AZKABAN_HOME && bash bin/start-solo.sh
```

也可以直接对单个节点执行 `scripts.sh stop-all / start-all`（路径 `/opt/bigdata-deploy/scripts/services.sh`）。

---

## 四、与样题任务的对应说明

- **任务 A 大数据平台搭建**：三节点完全分布式已就绪，可直接练习 `jps` 查看进程、`/etc/hosts` 与免密登录、
  `hdfs namenode -format`、`start-dfs.sh` / `start-yarn.sh` 等；HDFS NameNode 在 master（`hdfs://master:9000`），
  SecondaryNameNode 在 slave1，3 个 DataNode、3 个 NodeManager。Spark on Yarn 示例：
  `spark-submit --master yarn --class org.apache.spark.examples.SparkPi $SPARK_HOME/examples/jars/spark-examples_2.12-3.1.1.jar`。
  Hudi 0.12.0 的 `hudi-spark3.1-bundle_2.12-0.12.0.jar` 已放入 `$SPARK_HOME/jars`，并在 `spark-defaults.conf` 配置了
  `spark.serializer=KryoSerializer`、`spark.sql.extensions=HoodieSparkSessionExtension`，
  可直接用 `spark-shell` / `spark-sql` 跑 Hudi 案例。
- **任务 B 离线数据处理**：MySQL 已建 `shtd_industry` 库（root/123456，已开远程）；Hive 元数据存于 MySQL 的 `metastore` 库，
  warehouse 位于 `hdfs://master:9000/user/hive/warehouse`（Hudi 库路径即 `/user/hive/warehouse/hudi_gy_ods.db` 风格）；
  Hudi 写入使用 Spark；ClickHouse 库 `shtd_industry` 已创建，`clickhouse-client` 默认端口 9001；
  DolphinScheduler 3.1.4 standalone-server 已使用 MySQL 与 ZooKeeper 启动，UI 端口 12345。
- **任务 C 数据挖掘**：Spark 3.1.1 自带 ML 库，Scala 2.12.15 与 Maven 3.8.8 已安装（`$MAVEN_HOME`、`$SCALA_HOME`）；
  可配置本地仓库 `/opt/software/RepMaven` 与阿里云镜像。
- **任务 D 数据采集与实时计算**：ZooKeeper + Kafka 3 broker，`ChangeRecord`、`ProduceRecord`、`EnvironmentData`
  三个主题已按 4 分区创建（Kafka 2.4.1 控制台生产者请用 `--broker-list master:9092`）；Flume 1.9.0 已安装，`$FLUME_HOME/conf/examples/` 提供两份参考配置
  （`flume-kafka.conf`：taildir → Kafka；`flume-kafka-hdfs.conf`：Kafka → HDFS `/user/test/flumebackup`）；
  Flink 1.14.0 支持 YARN per-job：`flink run -t yarn-per-job ...`；Redis 6.2.6 与 HBase 2.2.3 可用。
- **任务 E 数据可视化**：前端 Vue/ECharts 不在本平台范围，接口可直接调用后端数据（MySQL/ClickHouse 等）。

---

## 五、目录结构

```
bigdata-oneclick-deploy/
├── deploy.sh                    # 一键部署入口脚本
├── Dockerfile                   # 节点镜像（CentOS 7 + 全部组件）
├── docker-compose.yml           # master / slave1 / slave2 三节点定义
├── .env                         # 镜像名、基础镜像变量
├── README.md
├── 楚怡杯大数据Docker环境部署文档.md  # 完整部署手册（说明 + 全部脚本）
├── config/
│   ├── profile.d/bigdata.sh     # 容器内 /etc/profile.d/bigdata.sh
│   ├── ssh/config               # root SSH 客户端配置（关闭 host key 检查）
│   └── templates/               # Hadoop/Hive/HBase/Spark/Flink/Kafka/Redis/MySQL/ClickHouse/DS/Azkaban/Flume 配置模板
├── scripts/
│   ├── download-packages.sh     # 华为云镜像下载安装包
│   ├── build-azkaban.sh         # 构建 Azkaban 3.84.4 solo-server
│   ├── patch-azkaban.py         # Azkaban 构建补丁（固定版本号、跳过 build-scan 等插件）
│   ├── azkaban-init.gradle      # Gradle 使用华为云 Maven 镜像
│   ├── verify.sh                # 集群验证脚本
│   ├── gen-doc.py               # 重新生成本文档/部署手册
│   └── container/               # 容器内脚本：entrypoint.sh / bootstrap.sh / services.sh / lib.sh
├── legacy/                      # 旧版 Ubuntu 单机部署脚本归档（install_bigdata.sh 等）
├── packages/                    # 下载的安装包缓存（Git 忽略）
└── build/                       # Azkaban 构建工作目录、构建日志（Git 忽略）
```

## 六、安装包来源

| 组件 | 版本 | 来源 |
| --- | --- | --- |
| Hadoop | 3.1.3 | 华为云 `mirrors.huaweicloud.com/apache/hadoop/common/hadoop-3.1.3/` |
| ZooKeeper | 3.5.7 | 华为云 apache 镜像 |
| Hive | 3.1.2 | 华为云 apache 镜像 |
| Flume | 1.9.0 | 华为云 apache 镜像 |
| Kafka | 2.4.1 (Scala 2.12) | 华为云 apache 镜像 |
| Spark | 3.1.1 (bin-hadoop3.2) | 华为云 apache 镜像 |
| Flink | 1.14.0 (Scala 2.12) | 华为云 apache 镜像 |
| HBase | 2.2.3 | 华为云 apache 镜像 |
| DolphinScheduler | 3.1.4 | 华为云 apache 镜像 |
| Maven | 3.8.8 | 华为云 apache 镜像 |
| JDK | 8u202 (JDK 1.8) | 华为云 `mirrors.huaweicloud.com/java/jdk/8u202-b08/`（华为云镜像最高到 8u202；赛题环境为 8u212，同属 JDK 8） |
| MySQL | 5.7.38 | 华为云 `mirrors.huaweicloud.com/mysql/Downloads/MySQL-5.7/` |
| Hudi | 0.12.0 | 华为云 Maven 镜像 `hudi-spark3.1-bundle_2.12-0.12.0.jar` |
| MySQL JDBC | 5.1.49 / 8.0.28 | 华为云 Maven 镜像 |
| Redis | 6.2.6 | `download.redis.io`（源码包，镜像构建时编译） |
| ClickHouse | 21.9.4.35 | GitHub Release（经 `v4.gh-proxy.org` 镜像） |
| Scala | 2.12.15 | GitHub Release（经 `v4.gh-proxy.org` 镜像） |
| Azkaban | 3.84.4 | GitHub 源码包（经 `v4.gh-proxy.org` 镜像），构建时用 Gradle 4.6 |
| Gradle | 4.6 | 华为云 `mirrors.huaweicloud.com/gradle/` |
| Node.js | 8.10.0 | 华为云 `mirrors.huaweicloud.com/nodejs/`（仅 Azkaban 构建用） |
| 基础镜像 | CentOS 7.9.2009 | `gh-proxy.org/docker/centos:7.9.2009`（失败时自动回退 `docker.m.daocloud.io` 等） |

## 七、说明与注意事项

1. **ClickHouse 端口**：HDFS NameNode RPC 默认占用 9000，因此 ClickHouse 的 TCP 端口配置为 **9001**。
   `/etc/clickhouse-client/config.xml` 已把客户端默认端口设为 9001，直接执行 `clickhouse-client` 即可；
   若手动指定 `--port 9000` 会连不上。
2. **HBase 与 Hadoop 3**：HBase 2.2.3 二进制包自带 Hadoop 2.8.5 客户端 jar，已移至 `lib/hadoop-2.8.5-unused/`，
   改用 Hadoop 3.1.3 的 `hadoop classpath`，并配置 `hbase.unsafe.stream.capability.enforce=false`。
3. **Hive Guava**：Hive 3.1.2 自带 `guava-19.0.jar` 与 Hadoop 3.1.3 冲突，已替换为 Hadoop 的 `guava-27.0-jre.jar`。
4. **JDK 版本**：华为云镜像只提供到 JDK 8u202，与赛题 8u212 同为 JDK 1.8，不影响赛题命令与组件。
5. **Hadoop HA**：默认按样题任务 A 部署“完全分布式”（单 NameNode 在 master），未启用 HA；
   如需 HA，可在该环境基础上增加 JournalNode/ZKFC/第二 NameNode 配置。
6. **数据持久化与重置**：数据在三个命名卷中；`./deploy.sh down` / `stop` / `start` 均保留数据，
   需要重来一遍时执行 `./deploy.sh destroy --yes` 再 `./deploy.sh up`（会重新格式化 HDFS、初始化 MySQL）。
7. **镜像重建**：修改 `config/templates/` 或容器脚本后执行 `./deploy.sh build --force` 重新构建镜像；
   然后 `./deploy.sh down && ./deploy.sh up` 让新容器重新渲染配置（数据卷保留）。`docker restart` 会保留容器内已改配置。
8. **资源**：默认每个 NodeManager 8GB 内存、8 vcores（`yarn-site.xml`），可按宿主机配置调整。
9. **Azkaban 构建**：Azkaban 3.84.4 没有官方二进制分发包，`scripts/build-azkaban.sh` 会用
   `eclipse-temurin:8-jdk` 容器运行 Gradle 4.6 编译 `azkaban-solo-server`（约 40 秒～数分钟，依赖缓存在 `build/azkaban/gradle-home`）。
10. **首次启动时间**：三节点依次启动 ZooKeeper→HDFS→YARN/Kafka→Hive/HBase→DS/Azkaban，首次约需 2–5 分钟，
    健康检查依赖容器内 `/run/bigdata-ready` 标记文件；`./deploy.sh status` 可查看各端口。
11. **Hudi 0.12 示例小坑**：赛题样卷的 Hudi quickstart 代码同时导入了 `org.apache.hudi.DataSourceWriteOptions._`
    和 `org.apache.hudi.config.HoodieWriteConfig._`，在 Hudi 0.12 中 `TABLE_NAME` 会报歧义错误，
    可改为 `option("hoodie.table.name", tableName)`（其余 API 不变）。
12. **Flink REST 端口**：Flink on YARN per-job 的 JobManager REST 端口配置为 **18081**，避免 YARN 容器落在
    master 节点时与 Azkaban 的 8081 端口冲突。
13. **网络与主机名**：三个容器固定 IP 为 172.30.0.10/11/12，`/etc/hosts` 已修正为 IPv4 解析并移除了
    `myhostname`，`master/slave1/slave2` 均解析到对应 IPv4 地址；`172.30.0.0/24` 如与本机网络冲突可在
    `docker-compose.yml` 中整体替换网段（同时改 `scripts/container/bootstrap.sh` 的节点 IP 映射）。
14. **自启动策略**：三个容器的重启策略为 `restart: "no"`，不会随 Docker 服务启动而自动拉起；
    宿主机重启或 Docker 服务重启后需手动执行 `./deploy.sh start`（或 `docker compose up -d`）。

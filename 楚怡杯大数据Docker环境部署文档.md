# 楚怡杯·大数据应用开发赛项 Docker 一键部署文档

> 依据《GZ033 大数据应用开发赛项规程（发布版）》整理  
> 文档版本：v1.0 · 2026-12-15  
> 仓库地址：<https://github.com/Raysamatoken/bigdata-oneclick-deploy>（本文档与脚本位于仓库根目录）

---

## 目录

1. [文档说明](#1-文档说明)
2. [赛项软件环境与组件清单](#2-赛项软件环境与组件清单)
3. [部署架构](#3-部署架构)
4. [快速部署](#4-快速部署)
5. [集群启动流程与组件说明](#5-集群启动流程与组件说明)
6. [日常使用与运维](#6-日常使用与运维)
7. [适配说明与故障排查](#7-适配说明与故障排查)
8. [脚本与文件清单](#8-脚本与文件清单)
- [附录 A 一键部署脚本与镜像定义](#附录-a-一键部署脚本与镜像定义)
- [附录 B 构建与下载脚本](#附录-b-构建与下载脚本)
- [附录 C 容器内脚本与环境配置](#附录-c-容器内脚本与环境配置)
- [附录 D 组件配置模板](#附录-d-组件配置模板)
- [附录 E 验证脚本](#附录-e-验证脚本)
- [附录 F 安装包、文件树与验证记录](#附录-f-安装包文件树与验证记录)

---

## 1. 文档说明

本文档把「楚怡杯大数据应用开发赛项」比赛规程要求的服务器端软件环境，整理成一套可在一台
Linux 宿主机上用 Docker 复现的三节点大数据集群的**部署说明 + 全部部署脚本**。

- 文档主体（第 1～8 章）：环境清单、架构、端口与账号、一键部署步骤、运维手册、适配与排障说明。
- 文档附录（附录 A～F）：一键部署脚本、镜像构建文件、容器内启动脚本、配置模板、验证脚本、
  安装包来源与验证记录的全文。
- 附录中的代码与工程目录中的同名文件保持一致；若后续修改脚本，请以工程目录中的源文件为准，
  修改要点见第 6.4 节。
- 仓库 `legacy/` 目录归档了早期的 Ubuntu 单机部署脚本，与本 Docker 三节点方案相互独立。
- 本机实测环境：72 核 CPU / 121GB 内存、Docker 29.1.3、Docker Compose 2.40.3、Linux；
  三个节点容器 + 全部组件均已实际部署并验证通过（42 项自动化检查全部 PASS，另做了 Hudi quickstart 实测）。

**一键部署最短路径：**

```bash
cd bigdata-oneclick-deploy
./deploy.sh up
```

---

## 2. 赛项软件环境与组件清单

赛项规程给出的服务器软件环境为：CentOS 7 + Docker-CE 20.10，JDK 1.8，Hadoop 3.1.3（含 YARN 3.1.3）、
ZooKeeper 3.5.7、Hive 3.1.2、Hudi 0.12.0、ClickHouse 21.9.4、Flume 1.9.0、Kafka 2.4.1、Spark 3.1.1、
Flink 1.14.0、Redis 6.2.6、HBase 2.2.3、Azkaban 3.84.4、DolphinScheduler 3.1.4、MySQL 5.7；
开发语言 Scala 2.12 / JavaScript；数据可视化 Vue.js 3.2 / ECharts 5.1。

本环境把上述服务器组件全部安装进 **3 个 CentOS 7 容器节点**（每节点一个容器，容器内安装全部组件，
按主机名承担不同角色，复刻赛场“完全分布式”环境）。客户端工具（IDEA、VS Code、Chrome、Postman、
Vue 工程等）按规程属于 PC 机环境，不在本部署范围。

| 组件 | 版本 | 安装路径（容器内） | 角色 / 备注 |
| --- | --- | --- | --- |
| 操作系统 | CentOS 7.9.2009 | 容器基础镜像 | 3 个节点容器 |
| JDK | 8u202（JDK 1.8，华为云镜像最高版本；规程为 8u212） | `/opt/module/jdk1.8.0_202` | 全部节点 |
| Hadoop / YARN | 3.1.3 | `/opt/module/hadoop-3.1.3` | master：NameNode、ResourceManager、JobHistoryServer；slave1：SecondaryNameNode；全部节点：DataNode、NodeManager |
| ZooKeeper | 3.5.7 | `/opt/module/apache-zookeeper-3.5.7-bin` | 3 节点集群（master/slave1/slave2，myid 1/2/3） |
| Hive | 3.1.2 | `/opt/module/apache-hive-3.1.2-bin` | master：Metastore(9083) + HiveServer2(10000)，元数据存 MySQL |
| Hudi | 0.12.0 | `hudi-spark3.1-bundle_2.12-0.12.0.jar` 已放入 `$SPARK_HOME/jars` | 与 Spark 3.1.1 集成，Spark SQL 扩展已配置 |
| ClickHouse | 21.9.4.35 | `/opt/module/clickhouse` | master 单节点；**TCP 端口 9001**，HTTP 8123 |
| Flume | 1.9.0 | `/opt/module/apache-flume-1.9.0-bin` | 全部节点；附带两份 Kafka/HDFS 示例配置 |
| Kafka | 2.4.1（Scala 2.12） | `/opt/module/kafka_2.12-2.4.1` | 3 broker（broker.id 0/1/2，端口 9092） |
| Spark | 3.1.1（bin-hadoop3.2） | `/opt/module/spark-3.1.1-bin-hadoop3.2` | Spark on YARN；HistoryServer 在 master(18080) |
| Flink | 1.14.0（Scala 2.12） | `/opt/module/flink-1.14.0` | YARN per-job 模式；REST 端口 18081 |
| Redis | 6.2.6 | `/opt/module/redis-6.2.6` | master 单节点，端口 6379，无密码 |
| HBase | 2.2.3 | `/opt/module/hbase-2.2.3` | master：HMaster；slave1：备份 Master；slave1/slave2：RegionServer |
| Azkaban | 3.84.4 | `/opt/module/azkaban-solo-server` | master，solo-server 模式，Web 端口 8081 |
| DolphinScheduler | 3.1.4 | `/opt/module/apache-dolphinscheduler-3.1.4-bin` | master，standalone-server 模式，API/UI 端口 12345，元数据存 MySQL |
| MySQL | 5.7.38 | `/opt/module/mysql-5.7.38` | master，端口 3306，root/123456，已开远程连接 |
| Scala / Maven | 2.12.15 / 3.8.8 | `/opt/module/scala-2.12.15`、`/opt/module/apache-maven-3.8.8` | 全部节点（开发、提交任务） |
| 构建工具（仅构建期） | Gradle 4.6、Node.js 8.10.0、eclipse-temurin:8-jdk | 构建 Azkaban solo-server 分发包用 | 不进最终镜像路径（JRE 除外） |

**安装包来源**（`scripts/download-packages.sh` 自动下载，缓存到宿主机 `packages/`，约 3.3GB；
容器内以只读方式挂载到 `/opt/host-packages` 供练习使用）：

| 内容 | 来源 |
| --- | --- |
| Hadoop 3.1.3、ZooKeeper 3.5.7、Hive 3.1.2、Flume 1.9.0、Kafka 2.4.1、Spark 3.1.1、Flink 1.14.0、HBase 2.2.3、DolphinScheduler 3.1.4、Maven 3.8.8 | 华为云镜像 `https://mirrors.huaweicloud.com/apache/` |
| Hudi 0.12.0 bundle、mysql-connector-java 5.1.49 / 8.0.28 | 华为云 Maven 镜像 `https://mirrors.huaweicloud.com/repository/maven/` |
| JDK 8u202 | 华为云 `https://mirrors.huaweicloud.com/java/jdk/8u202-b08/` |
| MySQL 5.7.38 | 华为云 `https://mirrors.huaweicloud.com/mysql/Downloads/MySQL-5.7/` |
| Redis 6.2.6 源码 | `https://download.redis.io/releases/redis-6.2.6.tar.gz` |
| Scala 2.12.15、ClickHouse 21.9.4.35、Azkaban 3.84.4 源码 | GitHub Release（经 `https://v4.gh-proxy.org/` 代理） |
| Gradle 4.6、Node.js 8.10.0 | 华为云 `https://mirrors.huaweicloud.com/gradle/`、`https://mirrors.huaweicloud.com/nodejs/` |
| 基础镜像 CentOS 7.9.2009 | `gh-proxy.org/docker/centos:7.9.2009`，失败时自动回退 `docker.m.daocloud.io/library/centos:7.9.2009` 等 |

---

## 3. 部署架构

### 3.1 节点拓扑

Docker 自定义桥接网络 `bigdata-net`（`172.30.0.0/24`），三个节点容器固定 IP：

| 主机名 | 容器名 | 固定 IP | 部署角色 |
| --- | --- | --- | --- |
| master | bigdata-master | 172.30.0.10 | NameNode、ResourceManager、JobHistoryServer、HMaster、ZooKeeper(1)、Kafka(0)、Hive Metastore + HiveServer2、MySQL、ClickHouse、Redis、Spark HistoryServer、DolphinScheduler、Azkaban |
| slave1 | bigdata-slave1 | 172.30.0.11 | DataNode、NodeManager、SecondaryNameNode、ZooKeeper(2)、Kafka(1)、HBase 备份 Master + RegionServer |
| slave2 | bigdata-slave2 | 172.30.0.12 | DataNode、NodeManager、ZooKeeper(3)、Kafka(2)、HBase RegionServer |

- 三个容器**都安装全部组件**，由容器首次启动时运行的 `bootstrap.sh` 根据主机名渲染对应角色的配置。
- 每个节点容器内置 sshd，root 密码统一为 `123456`，三个节点之间已配置 root 免密互登（镜像内置同一对密钥）。
- 宿主机端口映射绑定在 `127.0.0.1`（`docker-compose.yml` 中 `ports`）。

### 3.2 主机名解析与网络说明

Docker 默认会把容器 hostname 写入 `/etc/hosts` 的 `::1` 行（形如 `::1 master localhost`），同时
CentOS 7 的 `nsswitch.conf` 含 `myhostname`，会导致容器内主机名解析优先得到 IPv6 回环地址，
使 Hadoop/HBase/Spark 等组件绑定到 `::1` 或连不上其它节点。本环境在容器入口脚本里做了统一修正：

1. `/etc/hosts` 中 `::1` 行只保留 `localhost ip6-localhost ip6-loopback`，去掉节点主机名；
2. 确保存在 `172.30.0.10 master`、`172.30.0.11 slave1`、`172.30.0.12 slave2` 的 IPv4 映射；
3. `/etc/nsswitch.conf` 的 `hosts:` 行去掉 `myhostname`（改为 `hosts: files dns`）；
4. 组件配置文件中的本机 IP 使用固定映射（`bootstrap.sh` 中 master=172.30.0.10 / slave1=.11 / slave2=.12）。

> `/etc/hosts` 是 Docker bind mount，不能 `sed -i`（会报 `Device or resource busy`），所以脚本用
> “写临时文件 + `cat 临时文件 > /etc/hosts`”的方式覆盖。若宿主机 `172.30.0.0/24` 网段已被占用，
> 需要同时修改 `docker-compose.yml` 的网段/IP、`scripts/container/bootstrap.sh` 的节点 IP 映射和
> `scripts/container/lib.sh` 的 `node_ip()`。

### 3.3 端口映射表

| 宿主机端口 | 容器内端口 | 节点 | 组件 / 入口 |
| --- | --- | --- | --- |
| 2222 / 2223 / 2224 | 22 | master / slave1 / slave2 | SSH |
| 9870 | 9870 | master | HDFS NameNode Web UI |
| 8088 | 8088 | master | YARN ResourceManager Web UI |
| 19888 | 19888 | master | MapReduce JobHistory Web UI |
| 10000 / 10002 | 10000 / 10002 | master | HiveServer2 / HiveServer2 Web UI |
| 9083 | 9083 | master | Hive Metastore |
| 16010 / 16011 | 16010 | master / slave1 | HBase Master UI / 备份 Master UI |
| 16030 / 16031 | 16030 | slave1 / slave2 | HBase RegionServer UI |
| 2181 | 2181 | master | ZooKeeper |
| 9092 / 9093 / 9094 | 9092 | master / slave1 / slave2 | Kafka broker 0 / 1 / 2 |
| 3306 | 3306 | master | MySQL 5.7 |
| 8123 / 9001 | 8123 / 9001 | master | ClickHouse HTTP / TCP（**TCP 不再是 9000**） |
| 6379 | 6379 | master | Redis 6.2.6 |
| 18080 | 18080 | master | Spark HistoryServer |
| 12345 | 12345 | master | DolphinScheduler API/UI |
| 8081 | 8081 | master | Azkaban Web UI |
| 8042 / 8043 / 8044 | 8042 | master / slave1 / slave2 | YARN NodeManager Web UI |
| 9864 / 9865 / 9866 | 9864 | master / slave1 / slave2 | HDFS DataNode Web UI |

宿主机也可以直接访问容器固定 IP（例如 `http://172.30.0.11:8042`、`http://172.30.0.12:16030`）；
集群内部各组件之间一律用 `master:端口 / slave1:端口 / slave2:端口`。

### 3.4 默认账号

| 组件 | 账号 / 密码 | 说明 |
| --- | --- | --- |
| 容器 root（SSH） | root / 123456 | 三节点一致，已配置 root 免密互登 |
| MySQL | root / 123456 | `root@localhost` 与 `root@'%'` 均可用；预建库：`metastore`、`shtd_industry`、`dolphinscheduler`、`azkaban` |
| Azkaban | azkaban / azkaban | solo-server 默认管理员账号 |
| DolphinScheduler | admin / dolphinscheduler123 | 3.1.4 默认管理员 |
| ClickHouse | default / 空密码 | `clickhouse-client` 默认端口已配为 9001 |
| Redis | 无密码 | `protected-mode no`，监听 0.0.0.0:6379 |

### 3.5 数据目录与持久化

三个容器把 `/data` 挂载到命名卷：`bigdata-master-data`、`bigdata-slave1-data`、`bigdata-slave2-data`。

| 路径（容器内） | 内容 |
| --- | --- |
| `/data/hadoop/{namenode,datanode,tmp}` | HDFS 元数据/数据/临时目录 |
| `/data/zookeeper` | ZooKeeper dataDir（含 myid） |
| `/data/kafka-logs` | Kafka 日志 |
| `/data/mysql` | MySQL 数据目录（socket/pid 也在此） |
| `/data/clickhouse/{data,logs}` | ClickHouse 数据与日志 |
| `/data/redis` | Redis 数据（dump.rdb） |
| `/data/hive/{tmp,resources,logs}`、`/data/azkaban/{projects,h2,cache}`、`/data/dolphinscheduler` | Hive/Azkaban/DolphinScheduler 本地目录 |
| `/data/logs/<组件>/` | 各组件日志 |
| `/data/run/<组件>/`、`/data/run/*.pid` | 组件 PID 文件 |
| `/opt/host-packages`（只读挂载宿主机 `packages/`） | 原始安装包，供赛题练习从“宿主机 /opt”复制安装包到 `/opt/software` |

要点：
- `./deploy.sh stop` / `start`：保留容器、配置与数据；
- `./deploy.sh down`：删除容器与网络，**保留数据卷**；再次 `up` 时容器重建、配置重新渲染，数据仍在；
- `./deploy.sh destroy --yes`：删除容器、网络、数据卷（彻底重置）；
- `docker restart <容器>`：容器内已修改的配置文件不会重新渲染（标记文件 `/etc/bigdata/.configured` 仍在）。
- 容器重启策略为 `restart: "no"`，**不会随 Docker 服务启动而自动拉起**；宿主机或 Docker 服务重启后执行 `./deploy.sh start`（或 `docker compose up -d`）恢复。

---

## 4. 快速部署

### 4.1 前置条件

- Linux 宿主机，已安装 Docker（含 `docker compose` 插件），当前用户在 `docker` 组；
- 磁盘可用 ≥ 25GB（安装包约 3.3GB，节点镜像约 6.9GB，构建缓存另需数 GB）；
- 内存建议 ≥ 16GB（默认每个 NodeManager 8GB 内存 / 8 vcores，可在 `config/templates/hadoop/yarn-site.xml` 调整）；
- 可访问互联网或镜像站点（华为云、`v4.gh-proxy.org` 等）；脚本支持通过环境变量覆盖镜像地址：
  `APACHE_MIRROR`、`HUAWEI_MIRROR`、`GH_PROXY`、`MAVEN_MIRROR`。

### 4.2 一键部署流程

```bash
cd bigdata-oneclick-deploy
./deploy.sh up                     # 下载安装包 → 构建 → 启动 → 验证
./deploy.sh up --skip-verify       # 启动但不跑验证
./deploy.sh up --rebuild           # 强制重构建镜像后再部署
```

`./deploy.sh up` 内部依次执行：

1. **下载安装包**（`scripts/download-packages.sh`）：并发下载到 `packages/`，已存在的文件自动跳过；
2. **构建 Azkaban**（`scripts/build-azkaban.sh`）：Azkaban 3.84.4 官方仅提供源码包，脚本在
   `eclipse-temurin:8-jdk` 容器内用 Gradle 4.6 + Node.js 8.10.0（华为云镜像）编译
   `azkaban-solo-server` 分发包，产物 `packages/azkaban-solo-server-3.84.4.tar.gz`；
3. **构建节点镜像**（`Dockerfile`）：以本地拉取的 CentOS 7.9.2009 为基础镜像，多阶段构建：
   builder 阶段解压全部组件、编译 Redis 6.2.6、处理 Hudi/MySQL 驱动与 HBase/Hive Guava 冲突，
   final 阶段安装 sshd 等运行依赖、生成 SSH 密钥、复制脚本与配置模板，得到 `bigdata-node:3.0`（约 6.9GB）；
4. **启动集群**：`docker compose up -d` 创建并启动 `bigdata-master`、`bigdata-slave1`、`bigdata-slave2`；
   各容器入口脚本 `entrypoint.sh` 先修 `/etc/hosts`、渲染配置、再按依赖顺序启动各组件守护进程；
5. **等待健康**：轮询三个容器的 Docker healthcheck（容器内 `/run/bigdata-ready` 文件），首次约 2.5 分钟；
6. **可用性验证**：执行 `scripts/verify.sh`，42 项检查全部 PASS 才算完成。

### 4.3 部署验证结果（2026-12-15 实测）

验证脚本输出：**通过 42 项，失败 0 项**。各章节检查项：

| 章节 | 检查项数 | 验证内容 |
| --- | --- | --- |
| 1 容器与 SSH | 6 | 3 个容器运行中；master↔slave1/slave2 免密 SSH |
| 2 ZooKeeper | 1 | 三节点状态正常（1 leader / 2 follower） |
| 3 HDFS | 3 | Live DataNode=3；HDFS 读写往返；SecondaryNameNode 进程 |
| 4 YARN | 3 | NodeManager 运行数=3；RM UI(302)；HDFS UI |
| 5 Spark / Hudi | 5 | SparkPi on YARN；spark-sql 加载 Hudi 扩展；Hudi bundle 在 jars；HistoryServer 进程与 UI |
| 6 Hive | 2 | beeline 查询 `show databases` 成功；`metastore` 元数据库已初始化 |
| 7 HBase | 3 | 建表/列表/删表；RegionServer 数量=2；HMaster UI |
| 8 Kafka | 4 | 三个主题各 4 分区；生产/消费冒烟测试 |
| 9 MySQL | 3 | 本地 root/123456；slave1 远程连接；4 个业务库 |
| 10 ClickHouse | 3 | HTTP ping；版本 21.9.4；`shtd_industry` 库 |
| 11 Redis | 2 | PING；版本 6.2.6 |
| 12 Flink | 2 | `flink --version`；YARN per-job 运行 WordCount 成功 |
| 13 Flume | 1 | `flume-ng version` = 1.9.0 |
| 14 DolphinScheduler | 2 | MySQL 元数据表 61 张；Web UI 200 |
| 15 Azkaban | 2 | `AzkabanSingleServer` 进程；Web UI 200 |

另外手工实测通过：
- 按规程样卷的 Hudi quickstart 代码，在 `spark-shell`（YARN client 模式）中向
  `hdfs://master:9000/tmp/hudi_trips_cow` 写入 10 条数据并读回，`select count(*)` = 10
  （注意样卷的 `TABLE_NAME` 写法在 Hudi 0.12 下会歧义，改成 `option("hoodie.table.name", tableName)` 即可，详见第 7 节）；
- Kafka 控制台生产/消费 `ChangeRecord` 主题消息成功；
- 三个 Web 入口（HDFS/YARN/Hive/HBase/ClickHouse/Spark History/DolphinScheduler/Azkaban/Flume 等）均可访问。

### 4.4 常用命令

| 命令 | 作用 |
| --- | --- |
| `./deploy.sh up [--skip-verify] [--rebuild]` | 一键部署 + 验证（幂等；镜像已存在则跳过构建） |
| `./deploy.sh build [--force]` | 只准备安装包/构建镜像；`--force` 强制重构建镜像 |
| `./deploy.sh verify` | 只对运行中的集群执行 42 项验证 |
| `./deploy.sh status` | 查看容器状态、端口映射与各节点监听端口 |
| `./deploy.sh logs [master\|slave1\|slave2]` | 查看容器日志 |
| `./deploy.sh exec <master\|slave1\|slave2> [cmd]` | 进入节点容器（默认 bash） |
| `./deploy.sh start` / `stop` | 启动 / 停止已创建的容器（保留容器与数据） |
| `./deploy.sh down` | 删除容器与网络（保留数据卷） |
| `./deploy.sh destroy [--yes]` | 彻底删除容器、网络与数据卷（重置环境） |
| `./deploy.sh help` | 显示帮助 |

### 4.5 访问入口速查

- SSH：`ssh -p 2222 root@127.0.0.1`（master），`-p 2223`（slave1），`-p 2224`（slave2），密码 `123456`
- HDFS UI：<http://127.0.0.1:9870>　YARN UI：<http://127.0.0.1:8088>　JobHistory：<http://127.0.0.1:19888>
- HiveServer2：`jdbc:hive2://127.0.0.1:10000/default`（或容器内 `beeline -u jdbc:hive2://master:10000/default -n root`）
- HBase UI：<http://127.0.0.1:16010>
- MySQL：`mysql -h 127.0.0.1 -P 3306 -uroot -p123456`
- ClickHouse：`http://127.0.0.1:8123`、TCP 9001（容器内直接 `clickhouse-client`）
- Redis：`redis-cli -h 127.0.0.1 -p 6379`
- Spark History：<http://127.0.0.1:18080>
- DolphinScheduler：<http://127.0.0.1:12345/dolphinscheduler/ui/>（admin / dolphinscheduler123）
- Azkaban：<http://127.0.0.1:8081>（azkaban / azkaban）

---

## 5. 集群启动流程与组件说明

### 5.1 容器启动顺序

容器入口 `entrypoint.sh`：启动 sshd → `bootstrap.sh configure`（首次渲染配置、建数据目录）→
`services.sh start-all`（按角色启动本地守护进程，结束后写 `/run/bigdata-ready`）→ 保活等待停止信号。

| 阶段 | master | slave1 | slave2 |
| --- | --- | --- | --- |
| 1 | ZooKeeper | ZooKeeper | ZooKeeper |
| 2 | MySQL 初始化/启动，建库与 root 远程访问 | 等 master:9870 | 等 master:9870 |
| 3 | 格式化 NameNode（首次）、启动 NameNode → DataNode → 等安全模式结束、建 HDFS 目录 | DataNode、SecondaryNameNode | DataNode |
| 4 | ResourceManager、NodeManager、JobHistoryServer | 等 master:8032 → NodeManager | 等 master:8032 → NodeManager |
| 5 | Kafka broker 0 → 创建 3 个 4 分区主题 | Kafka broker 1 | Kafka broker 2 |
| 6 | ClickHouse、Redis、Hive（schematool 初始化 → Metastore → HiveServer2） | 等 master:16010 | 等 master:16010 |
| 7 | Spark HistoryServer、HBase HMaster | HBase 备份 Master + RegionServer | HBase RegionServer |
| 8 | DolphinScheduler standalone-server、Azkaban solo-server | — | — |

启动顺序中的等待均有超时保护，任一组件异常不会阻塞整个流程；`docker logs bigdata-master` 会打印每一步
的开始/超时日志。每个节点启动完成后写 `/run/bigdata-ready`，Docker healthcheck 变为 healthy。

### 5.2 各组件关键配置

#### Hadoop 3.1.3（完全分布式）
- `core-site.xml`：`fs.defaultFS=hdfs://master:9000`，`hadoop.tmp.dir=/data/hadoop/tmp`，代理用户配置 root。
- `hdfs-site.xml`：NameNode 目录 `/data/hadoop/namenode`、DataNode 目录 `/data/hadoop/datanode`、
  `dfs.replication=2`、SecondaryNameNode 在 `slave1:9868`、HTTP 0.0.0.0:9870。
- `yarn-site.xml`：RM 在 master，`NodeManager` 8GB/8 vcores，关闭 pmem/vmem 检查，开启日志聚集
  （JobHistory 19888），显式配置 `yarn.application.classpath`。
- `workers`：master、slave1、slave2；`hadoop-env.sh` 配置 JAVA_HOME、日志/PID 目录及 root 用户变量。
- 默认 **非 HA** 完全分布式（单 NameNode），与样卷任务 A 的初始化/启动命令一致；HA 需另行增加 JournalNode/ZKFC。

#### ZooKeeper 3.5.7
- 3 节点集群，`zoo.cfg` 的 `server.1/2/3` 分别对应 master/slave1/slave2；`myid` 在 `/data/zookeeper/myid`；
  `4lw.commands.whitelist=*` 支持 `zkServer.sh status`。

#### Hive 3.1.2
- `hive-site.xml`：MySQL 元数据库 `jdbc:mysql://master:3306/metastore`，root/123456；
  `hive.metastore.uris=thrift://master:9083`，HS2 绑定 0.0.0.0:10000；
  `hive.metastore.schema.verification=false`、`hive.strict.managed.tables=false` 等。
- 首次启动用 `schematool -dbType mysql -initSchema` 初始化元数据库；MySQL 驱动 5.1.49 已放入 `$HIVE_HOME/lib`；
  Hive 自带 `guava-19.0.jar` 已移除并替换为 Hadoop 的 `guava-27.0-jre.jar`。

#### HBase 2.2.3
- `hbase-site.xml`：`hbase.cluster.distributed=true`、`hbase.rootdir=hdfs://master:9000/hbase`、
  外部 ZooKeeper `master,slave1,slave2:2181`、`hbase.unsafe.stream.capability.enforce=false`；
- `hbase-env.sh`：`HBASE_MANAGES_ZK=false`、HADOOP_HOME 指向 Hadoop 3.1.3、日志/PID 到 `/data`；
- HBase 二进制包自带的 Hadoop 2.8.5 客户端 jar 已移至 `lib/hadoop-2.8.5-unused/`，改用 Hadoop 3.1.3 的
  `hadoop classpath`；HBase 自带 `guava-11.0.2.jar` 已移至 `lib/unused-guava/`，改用 Hadoop 的 guava-27；
- `regionservers`=slave1、slave2；`backup-masters`=slave1。

#### Spark 3.1.1 on YARN + Hudi 0.12.0
- `spark-env.sh`：JAVA/HADOOP 环境、`SPARK_LOCAL_IP=<节点固定 IPv4>`、日志/PID 到 `/data`、HistoryServer 端口 18080；
- `spark-defaults.conf`：`spark.master=yarn`、事件日志与 History 目录 `hdfs://master:9000/spark-logs`、
  driver/executor 1g、executor 2 个×1 核、`spark.serializer=KryoSerializer`、
  `spark.sql.extensions=org.apache.spark.sql.hudi.HoodieSparkSessionExtension`；
- `hudi-spark3.1-bundle_2.12-0.12.0.jar` 在 `$SPARK_HOME/jars`，`mysql-connector-java-5.1.49.jar` 也在 jars；
- `$SPARK_HOME/conf/hive-site.xml` 软链到 Hive 配置，spark-sql 可直接访问 Hive 元数据。

#### Flink 1.14.0 on YARN（per-job）
- `flink-conf.yaml` 只保留 YARN 模式通用配置：JobManager 1600m、TaskManager 2048m、4 slots、
  `rest.bind-address=0.0.0.0`、`rest.port=18081`（避开 Azkaban 8081）、`env.java.home`、
  `env.hadoop.conf.dir`、`env.yarn.conf.dir`；
- 不配置 `jobmanager.rpc.address` / `taskmanager.host` / `rest.address` 等单机绑定项（YARN 模式自动决定，
  否则 YARN 容器会尝试绑定到 master 的 IP 而启动失败）。

#### Kafka 2.4.1
- 3 broker：`broker.id=0/1/2`，`advertised.listeners=PLAINTEXT://<节点主机名>:9092`，
  `zookeeper.connect=master:2181,slave1:2181,slave2:2181`，`log.dirs=/data/kafka-logs`，
  `num.partitions=4`，`offsets.topic.replication.factor=2`；
- master 启动后自动创建三个主题：`ChangeRecord`、`ProduceRecord`、`EnvironmentData`（各 4 分区、副本数 2）。

#### ClickHouse 21.9.4
- 数据/日志路径改到 `/data/clickhouse`；`http_port=8123`；**`tcp_port=9001`**（HDFS RPC 已占用 9000）；
- 在 config.xml 根 `<yandex>` 下增加生效的 `<listen_host>0.0.0.0</listen_host>`（原文件中的示例处于注释块中，
  不改会导致只监听 localhost，宿主机端口映射访问不到）；
- `/etc/clickhouse-client/config.xml` 设置 `<port>9001</port>`，容器内 `clickhouse-client` 直接可用；
- 以 `clickhouse` 用户运行，启动脚本自动 `CREATE DATABASE IF NOT EXISTS shtd_industry`。

#### Redis 6.2.6
- 源码编译安装到 `/opt/module/redis-6.2.6`；`redis.conf`：`bind 0.0.0.0`、`protected-mode no`、
  `daemonize yes`、`dir /data/redis`、`logfile /data/logs/redis/redis.log`。

#### MySQL 5.7.38
- 通用二进制包安装到 `/opt/module/mysql-5.7.38`（`mysqld` 依赖 `libaio`、`numactl-libs`，已装入镜像）；
- `my.cnf`：datadir `/data/mysql`、socket `/data/mysql/mysql.sock`、bind 0.0.0.0、`skip-name-resolve`、utf8mb4；
- 首次启动 `--initialize-insecure`，随后设置 `root@localhost` 密码 `123456`、创建 `root@'%'` 并授权、
  创建 `metastore`(latin1)、`shtd_industry`、`dolphinscheduler`、`azkaban` 四个库。

#### DolphinScheduler 3.1.4（standalone-server）
- `standalone-server/conf/dolphinscheduler_env.sh`：`DATABASE=mysql`、`SPRING_DATASOURCE_*` 指向
  `master:3306/dolphinscheduler`（驱动 8.0.28 已放入 `standalone-server/libs/standalone-server/`）、
  `SPRING_SQL_INIT_MODE=never`、`REGISTRY_TYPE=zookeeper`、`REGISTRY_ZOOKEEPER_CONNECT_STRING=master:2181,slave1:2181,slave2:2181`、
  `SPRING_JACKSON_TIME_ZONE=Asia/Shanghai` 以及 HADOOP/SPARK/HIVE/FLINK 路径；
- `common.properties`：`data.basedir.path=/data/dolphinscheduler`、`sudo.enable=false`、
  `resource.hdfs.fs.defaultFS=hdfs://master:9000`、YARN 状态地址改到 master:8088 / 19888；
- 首次启动执行 `standalone-server/conf/sql/dolphinscheduler_mysql.sql` 初始化 61 张表，然后运行
  `standalone-server/bin/start.sh`（单 JVM 集成 api/master/worker/alert），端口 12345。

#### Azkaban 3.84.4（solo-server）
- 由 `scripts/build-azkaban.sh` 从官方源码包构建的 `azkaban-solo-server` 分发包安装到 `/opt/module/azkaban-solo-server`；
- `azkaban.properties`：`default.timezone.id=Asia/Shanghai`、H2 路径 `/data/azkaban/h2`、
  项目目录 `/data/azkaban/projects`、缓存 `/data/azkaban/cache`、Web 端口 8081、executor 端口 12321；
- 启动脚本从 `$AZKABAN_HOME` 目录 `bash bin/start-solo.sh`（脚本依赖当前目录的 `web/`、`conf/` 相对路径）。

#### Flume 1.9.0
- 安装后不常驻启动（按赛题任务需要手动运行 agent）；`$FLUME_HOME/conf/examples/` 提供两份参考配置：
  - `flume-kafka.conf`：taildir 采集 `/data_log/ChangeRecord*`、`ProduceRecord*`、`EnvironmentData*`
    → 三个 Kafka 主题；
  - `flume-kafka-hdfs.conf`：一个 Flume 配置内消费三个 Kafka 主题 → HDFS `/user/test/flumebackup/<主题>/<日期>`。
- 容器内已建 `/data_log` 目录。

### 5.3 赛题任务对应关系

- **任务 A 大数据平台搭建**：三节点完全分布式已就绪（HDFS NameNode master、SecondaryNameNode slave1、
  3 DataNode、3 NodeManager）；Spark on YARN（SparkPi 已验证）；Hudi 0.12 与 Spark 集成；HBase 分布式可用。
- **任务 B 离线数据处理**：MySQL `shtd_industry` 库已建、root/123456 可远程；Hive 元数据在 MySQL `metastore`；
  warehouse `hdfs://master:9000/user/hive/warehouse`；Hudi 写入走 Spark；ClickHouse `shtd_industry` 库已建；
  DolphinScheduler standalone-server 可用。
- **任务 C 数据挖掘**：Spark ML 库可用；Scala 2.12.15 与 Maven 3.8.8 已安装（可配 `/opt/software/RepMaven` 与阿里云镜像）。
- **任务 D 数据采集与实时计算**：ZK + Kafka 3 broker、三个 4 分区主题；Flume 1.9.0 与两份示例配置；
  Flink 1.14.0 支持 YARN per-job；Redis 6.2.6、HBase 2.2.3、MySQL 5.7 可用。
- **任务 E 数据可视化**：Vue/ECharts 属 PC 端，不在本环境范围；可直接访问后端数据源做接口开发。

---

## 6. 日常使用与运维

### 6.1 进入容器 / SSH

```bash
./deploy.sh exec master          # 等价于 docker exec -it bigdata-master bash -l
ssh -p 2222 root@127.0.0.1       # 密码 123456（slave1=2223，slave2=2224）
docker exec -it bigdata-master bash -l
```

容器内环境变量由 `/etc/profile.d/bigdata.sh` 提供（登录 shell 自动生效）：`JAVA_HOME`、`HADOOP_HOME`、
`HADOOP_CONF_DIR`、`HIVE_HOME`、`HBASE_HOME`、`ZOOKEEPER_HOME`、`KAFKA_HOME`、`SPARK_HOME`、`FLINK_HOME`、
`FLUME_HOME`、`SCALA_HOME`、`MAVEN_HOME`、`MYSQL_HOME`、`CLICKHOUSE_HOME`、`REDIS_HOME`、`AZKABAN_HOME`、
`DS_HOME`，并把各组件 `bin` 加入 `PATH`，同时导出 `HADOOP_CLASSPATH`（供 Flink on YARN / HBase 使用）。

### 6.2 各组件启停命令（容器内）

```bash
# ZooKeeper
zkServer.sh start|stop|status
# HDFS / YARN / JobHistory
hdfs --daemon start|stop namenode|datanode|secondarynamenode
yarn --daemon start|stop resourcemanager|nodemanager
mapred --daemon start|stop historyserver
# Hive（master）
hive --service metastore &
hive --service hiveserver2 &
# HBase（master 启 master；slave1 启 master+regionserver；slave2 启 regionserver）
hbase-daemon.sh start|stop master
hbase-daemon.sh start|stop regionserver
# Kafka
kafka-server-start.sh -daemon $KAFKA_HOME/config/server.properties
kafka-server-stop.sh
# Spark HistoryServer
$SPARK_HOME/sbin/start-history-server.sh
# ClickHouse
runuser -u clickhouse -- /opt/module/clickhouse/bin/clickhouse-server \
  --config-file=$CLICKHOUSE_HOME/etc/clickhouse-server/config.xml --daemon --pid-file=/data/clickhouse/clickhouse.pid
# Redis
redis-server $REDIS_HOME/conf/redis.conf
# MySQL
mysqld --defaults-file=/etc/my.cnf --user=mysql --daemonize
# DolphinScheduler standalone-server（master）
cd $DS_HOME/standalone-server && env -u DOLPHINSCHEDULER_HOME bash bin/start.sh
# Azkaban solo-server（master）
cd $AZKABAN_HOME && bash bin/start-solo.sh
# 整个节点统一启停/状态
/opt/bigdata-deploy/scripts/services.sh start-all | stop-all | status
```

### 6.3 日志与状态

- 容器入口日志：`./deploy.sh logs master`（或 `docker logs -f bigdata-master`）；
- 组件日志（容器内）：`/data/logs/<组件>/`（hadoop、yarn、mapreduce、zookeeper、hive、hbase、kafka、spark、flink、redis、mysql、clickhouse、azkaban、dolphinscheduler）；
- 节点状态：`./deploy.sh status`（容器状态 + 各节点监听端口）；
- 验证：`./deploy.sh verify`。

### 6.4 修改配置 / 重建镜像的正确流程

- 只改**容器内**配置（练习时）：直接编辑，然后重启对应组件；`docker restart` / `./deploy.sh start` 不会覆盖；
- 改**模板或脚本**（工程目录）后：
  ```bash
  ./deploy.sh build --force      # 重建镜像（已缓存的层会复用，通常很快）
  docker compose down            # 删容器（保留数据卷）
  ./deploy.sh up --skip-verify   # 重建容器，重新渲染模板配置
  ./deploy.sh verify
  ```
- 若修改了 `Dockerfile` 的 builder 阶段（解压/编译层），重建会耗时数分钟；只改 `scripts/container/` 或
  `config/templates/` 时只重跑镜像末尾的小层，很快。

### 6.5 重置与清理

```bash
./deploy.sh stop               # 停止容器（保留容器/数据）
./deploy.sh down               # 删除容器与网络（保留数据卷）
./deploy.sh destroy --yes      # 删除容器、网络、数据卷（HDFS/MySQL/ClickHouse 等数据全部清空）
./deploy.sh up                 # 重新部署（首次启动会重新格式化 HDFS、初始化 MySQL）
```

清理未使用的构建缓存可执行：`docker image prune`、`docker builder prune`（勿在有镜像缓存需求时执行）。

---

## 7. 适配说明与故障排查

部署过程中为让赛题版本组合在容器里稳定运行所做的主要适配，以及常见问题：

1. **JDK 版本**：华为云镜像 Java 目录最高提供到 8u202，赛题环境标注 8u212；同为 JDK 1.8，不影响组件与赛题命令。
2. **ClickHouse TCP 端口 9001**：HDFS NameNode RPC 默认占用 9000，同一节点上的 ClickHouse 改为 9001；
   `/etc/clickhouse-client/config.xml` 已把客户端默认端口设为 9001，直接 `clickhouse-client` 即可；
   不要手动加 `--port 9000`。
3. **ClickHouse 监听地址**：官方 `config.xml` 的 `<listen_host>` 示例都在注释块里，默认只监听 127.0.0.1/::1；
   本环境在 `<yandex>` 根下加入了生效的 `<listen_host>0.0.0.0</listen_host>`，宿主机端口映射才能访问。
4. **HBase 2.2.3 与 Hadoop 3.1.3**：
   - 自带 Hadoop 2.8.5 客户端 jar 全部移到 `lib/hadoop-2.8.5-unused/`，让 HBase 通过 `HADOOP_HOME` 使用 Hadoop 3.1.3 的 `hadoop classpath`；
   - 自带 `guava-11.0.2.jar` 移到 `lib/unused-guava/`，复制 Hadoop 的 `guava-27.0-jre.jar` 到 `lib/`。
     否则启动 HMaster/RegionServer 会报 `NoSuchMethodError: com.google.common.base.Preconditions.checkArgument(...)`。
5. **Hive Guava 冲突**：Hive 3.1.2 自带 `guava-19.0.jar` 与 Hadoop 3.1.3 冲突，已移除并替换为 `guava-27.0-jre.jar`。
6. **容器内主机名解析**：Docker 写入的 `::1 <hostname> localhost` 以及 `nsswitch.conf` 的 `myhostname` 会让
   `master` 解析到 IPv6 回环，导致组件绑定/连接错误。入口脚本 `fix_hosts` 已修正 `/etc/hosts` 与 `nsswitch.conf`；
   服务健康判断改为连接节点固定 IPv4 地址（`lib.sh` 的 `node_ip()`），因为部分组件只绑定到节点 IP 而非 127.0.0.1。
7. **Flink REST 端口 18081**：YARN 容器与节点容器共用网络命名空间，若 Flink JobManager 落在 master 上，
   默认 REST 端口 8081 会与 Azkaban 冲突；`flink-conf.yaml` 设 `rest.port=18081`、`rest.bind-address=0.0.0.0`，
   并去掉 `rest.address: master`、`taskmanager.host` 等 standalone 模式专用项。
8. **Hudi 0.12 示例小坑**：样卷 quickstart 同时导入 `DataSourceWriteOptions._` 与 `HoodieWriteConfig._`，
 `TABLE_NAME` 在 0.12 中会报 “reference to TABLE_NAME is ambiguous”；
   改为 `option("hoodie.table.name", tableName)` 即可，其余 API 不变。Hudi 0.12 的 Spark 3.1 bundle 不含
   `org.apache.spark.sql.hudi.catalog.HoodieCatalog`，因此 `spark-defaults.conf` 只配置
   `spark.sql.extensions=...HoodieSparkSessionExtension`，不要配 `spark.sql.catalog.spark_catalog`。
9. **Kafka 2.4.1 控制台生产者**：`kafka-console-producer.sh` 用 `--broker-list master:9092`（不支持 `--bootstrap-server`）；
   消费者用 `--bootstrap-server master:9092`，主题管理命令 `kafka-topics.sh --bootstrap-server` 可用。
10. **Azkaban 3.84.4 构建**：官方 GitHub Release 只有源码包，没有二进制分发包。`scripts/build-azkaban.sh`
    做了以下处理：用 `eclipse-temurin:8-jdk` 容器 + Gradle 4.6（华为云镜像下载）构建；打补丁
    `scripts/patch-azkaban.py` 去掉 build-scan / coveralls / semver-git / compare-gradle-builds 插件并把版本固定
    为 3.84.4；`azkaban-web-server` 的 Node 下载改为使用华为云 Node.js 8.10.0 本地安装（npm 走华为云 registry）；
    Gradle 依赖优先走华为云 Maven 镜像。产物缓存为 `packages/azkaban-solo-server-3.84.4.tar.gz`。
11. **Docker 构建器**：本机 Docker 29 没有 buildx 组件，`DOCKER_BUILDKIT=1` 会报错，因此 `deploy.sh` 使用
    `DOCKER_BUILDKIT=0 docker build`（经典构建器）；`.dockerignore` 排除了 `build/`、`data/`、`logs/` 等目录，
    但保留 `packages/`（构建时需要）。
12. **基础镜像来源**：按规则优先 `gh-proxy.org/docker/...`；若拉取失败或超时（240s），`deploy.sh` 自动回退到
    `docker.m.daocloud.io/library/centos:7.9.2009`、`docker.1ms.run/...`、`docker.io/...`。
13. **Hadoop HA**：默认按样卷任务 A 部署“完全分布式”（单 NameNode 在 master），未启用 HA；
    如需 HA，可在现有环境增加 JournalNode（3 个）/ZKFC/第二 NameNode（slave1）配置。
14. **重启后的状态**：`docker restart` / `./deploy.sh start` 会再次执行入口脚本（重新修 hosts、按角色启动组件），
    但不重新渲染配置；`./deploy.sh down && ./deploy.sh up` 重建容器（重新渲染配置，数据卷保留）。
    MySQL 初始化、HDFS 格式化等一次性动作都有数据目录/元数据表做幂等判断，不会重复破坏数据。
15. **资源调优**：`config/templates/hadoop/yarn-site.xml` 中 `yarn.nodemanager.resource.memory-mb`（默认 8192）与
    `yarn.nodemanager.resource.cpu-vcores`（默认 8）可按宿主机配置调整；Spark 默认 driver/executor 1g、2 个 executor，
    在 `config/templates/spark/spark-defaults.conf` 调整。

**常见排查命令：**

```bash
docker logs --tail 100 bigdata-master        # 看入口启动日志
./deploy.sh status                           # 看容器与端口
./deploy.sh verify                           # 跑 42 项验证定位失败项
./deploy.sh exec master                      # 进容器后看 /data/logs/<组件>/
# 例：HMaster 失败看 /data/logs/hbase/hbase-root-master-master.log；Hive 看 /data/logs/hive/；YARN 看 /data/logs/yarn/
```

---

## 8. 脚本与文件清单

| 文件 | 作用 |
| --- | --- |
| `deploy.sh` | 一键部署入口脚本（up/build/verify/status/logs/exec/start/stop/down/destroy） |
| `Dockerfile` | 节点镜像多阶段构建（CentOS 7 + 全部组件 + Redis 编译 + 脚本/模板） |
| `docker-compose.yml` | master / slave1 / slave2 三节点服务、固定 IP、端口映射、数据卷、健康检查 |
| `.env` | Compose 变量：项目名、镜像名、基础镜像名 |
| `.dockerignore` | 构建上下文排除项 |
| `README.md` | 精简版部署说明（与本文档内容对应） |
| `scripts/download-packages.sh` | 华为云镜像下载全部安装包到 `packages/`（并发、断点续传、跳过已存在） |
| `scripts/build-azkaban.sh` | 构建 Azkaban 3.84.4 solo-server 分发包 |
| `scripts/patch-azkaban.py` | Azkaban `build.gradle` 补丁（固定版本、去掉非必要插件、Node 使用本地版本） |
| `scripts/azkaban-init.gradle` | Gradle 使用华为云 Maven 镜像的初始化脚本 |
| `scripts/verify.sh` | 42 项集群可用性验证脚本 |
| `scripts/gen-doc.py` | 重新生成本部署文档（读取各脚本与模板拼接） |
| `scripts/container/entrypoint.sh` | 容器主进程：sshd → bootstrap → services start-all → 保活 |
| `scripts/container/bootstrap.sh` | 主机名解析修复、首次配置渲染、目录创建、myid 写入 |
| `scripts/container/services.sh` | 各组件启停逻辑与启动顺序编排 |
| `scripts/container/lib.sh` | 容器内公共函数（日志、端口等待、节点 IP 映射） |
| `config/profile.d/bigdata.sh` | 容器内 `/etc/profile.d/bigdata.sh` 环境变量 |
| `config/ssh/config` | root SSH 客户端配置（关闭 host key 检查） |
| `config/templates/hadoop/*` | core-site / hdfs-site / mapred-site / yarn-site / workers / hadoop-env.sh |
| `config/templates/zookeeper/*` | zoo.cfg / zookeeper-env.sh |
| `config/templates/hive/*` | hive-site.xml / hive-env.sh |
| `config/templates/hbase/*` | hbase-site.xml / hbase-env.sh / regionservers / backup-masters |
| `config/templates/spark/*` | spark-env.sh / spark-defaults.conf |
| `config/templates/flink/flink-conf.yaml` | Flink YARN per-job 配置 |
| `config/templates/kafka/server.properties` | Kafka broker 模板（含 `@BROKER_ID@`、`@NODE_HOST@` 占位符） |
| `config/templates/redis/redis.conf` | Redis 配置模板 |
| `config/templates/mysql/my.cnf` | MySQL 配置模板 |
| `config/templates/clickhouse/*` | ClickHouse config.xml / users.xml / client-config.xml（客户端默认端口 9001） |
| `config/templates/dolphinscheduler/*` | standalone-server 的 common.properties / dolphinscheduler_env.sh（另有随包 application.yaml 参考） |
| `config/templates/azkaban/azkaban.properties` | solo-server 配置模板 |
| `config/templates/flume/*.conf` | Flume 两份示例配置（Kafka、Kafka→HDFS） |
| `packages/` | 安装包与构建产物缓存（3.3GB，一键脚本首次运行时生成） |
| `build/` | Azkaban 构建工作目录与日志（可删除，重建时会重新生成；已在 `.gitignore` 中忽略） |
| `legacy/` | 旧版 Ubuntu 单机部署脚本归档（与本 Docker 方案无关） |
| `楚怡杯大数据Docker环境部署文档.md` | 本文档 |

模板中的占位符：`@NODE_HOST@`（master/slave1/slave2）、`@NODE_IP@`（172.30.0.10/11/12）、
`@MYID@`（1/2/3）、`@BROKER_ID@`（0/1/2），由 `bootstrap.sh configure` 用 `sed` 渲染。

---

## 附录 A 一键部署脚本与镜像定义

**`deploy.sh`**

```bash
#!/usr/bin/env bash
# 楚怡杯大数据应用开发赛项 —— Docker 一键部署脚本
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

if [ -f "$ROOT/.env" ]; then
  set -a
  # shellcheck disable=SC1091
  . "$ROOT/.env"
  set +a
fi
IMAGE_NAME="${IMAGE_NAME:-bigdata-node:3.0}"
BASE_IMAGE="${BASE_IMAGE:-bigdata/centos7:7.9.2009}"
BUILDER_IMAGE="${AZKABAN_BUILDER_IMAGE:-bigdata/eclipse-temurin:8-jdk}"
HEALTH_TIMEOUT="${HEALTH_TIMEOUT:-900}"

log()  { printf '\033[1;32m[deploy]\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m[deploy]\033[0m %s\n' "$*"; }
die()  { printf '\033[1;31m[deploy]\033[0m %s\n' "$*" >&2; exit 1; }

need_cmd() { command -v "$1" >/dev/null 2>&1 || die "缺少命令: $1"; }
compose() { docker compose -f "$ROOT/docker-compose.yml" "$@"; }

check_prereq() {
  need_cmd docker
  need_cmd curl
  docker info >/dev/null 2>&1 || die "无法访问 Docker 守护进程（请确认当前用户在 docker 组）"
  docker compose version >/dev/null 2>&1 || die "缺少 docker compose 插件"
  local avail
  avail="$(df -BG --output=avail "$ROOT" | tail -1 | tr -dc '0-9')"
  if [ "${avail:-0}" -lt 25 ]; then
    warn "当前磁盘可用约 ${avail}GB，构建镜像并保存安装包建议至少预留 25GB"
  fi
}

ensure_base_image() {
  if docker image inspect "$BASE_IMAGE" >/dev/null 2>&1; then return 0; fi
  log "拉取 CentOS 7 基础镜像（优先 Docker 镜像代理）..."
  local src
  for src in \
    "gh-proxy.org/docker/centos:7.9.2009" \
    "docker.m.daocloud.io/library/centos:7.9.2009" \
    "docker.1ms.run/library/centos:7.9.2009" \
    "docker.io/library/centos:7.9.2009"; do
    log "  docker pull $src"
    if timeout 240 docker pull "$src"; then
      docker tag "$src" "$BASE_IMAGE"
      return 0
    fi
    warn "  从 $src 拉取失败/超时，尝试下一个源"
  done
  die "无法拉取 CentOS 7 基础镜像"
}

ensure_builder_image() {
  if docker image inspect "$BUILDER_IMAGE" >/dev/null 2>&1; then return 0; fi
  log "拉取 Azkaban 构建镜像 eclipse-temurin:8-jdk ..."
  local src
  for src in "gh-proxy.org/docker/library/eclipse-temurin:8-jdk" "eclipse-temurin:8-jdk"; do
    if timeout 240 docker pull "$src"; then
      docker tag "$src" "$BUILDER_IMAGE"
      return 0
    fi
  done
  die "无法拉取 eclipse-temurin:8-jdk 构建镜像"
}

ensure_packages() {
  log "检查/下载组件安装包（华为云镜像，已存在的会跳过）..."
  bash "$ROOT/scripts/download-packages.sh"
}

ensure_node_image() {
  local force="${1:-0}"
  if [ "$force" != "1" ] && docker image inspect "$IMAGE_NAME" >/dev/null 2>&1; then
    log "节点镜像 $IMAGE_NAME 已存在（如需重建请执行 ./deploy.sh build --force）"
    return 0
  fi
  ensure_packages
  ensure_builder_image
  log "构建 Azkaban 3.84.4 solo-server（已构建则跳过）..."
  bash "$ROOT/scripts/build-azkaban.sh"
  ensure_base_image
  log "构建节点镜像 $IMAGE_NAME（解压并集成全部大数据组件，通常需要 3-6 分钟）..."
  DOCKER_BUILDKIT=0 docker build \
    --build-arg "BASE_IMAGE=$BASE_IMAGE" \
    -t "$IMAGE_NAME" "$ROOT"
  log "节点镜像构建完成"
}

wait_healthy() {
  log "等待三个节点启动完成（首次启动需要 2-5 分钟：ZK -> HDFS -> YARN/Kafka -> Hive/HBase/...）..."
  local deadline=$((SECONDS + HEALTH_TIMEOUT)) last=""
  while [ $SECONDS -lt $deadline ]; do
    local line="" all_ok=1
    local c st
    for c in master slave1 slave2; do
      st="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "bigdata-$c" 2>/dev/null || echo missing)"
      line="$line ${c}=${st}"
      [ "$st" = "healthy" ] || all_ok=0
    done
    if [ "$line" != "$last" ]; then
      log "节点健康状态:$line"
      last="$line"
    fi
    if [ $all_ok -eq 1 ]; then
      log "全部节点已就绪"
      return 0
    fi
    sleep 5
  done
  warn "等待超时（${HEALTH_TIMEOUT}s）。诊断命令："
  warn "  docker logs --tail 100 bigdata-master"
  warn "  docker exec -it bigdata-master bash"
  return 1
}

cmd_up() {
  local do_verify=1
  while [ $# -gt 0 ]; do
    case "$1" in
      --skip-verify) do_verify=0 ;;
      --rebuild) FORCE_REBUILD=1 ;;
      *) die "未知参数: $1" ;;
    esac
    shift
  done
  check_prereq
  ensure_packages
  ensure_builder_image
  ensure_node_image "${FORCE_REBUILD:-0}"
  ensure_base_image
  log "启动三节点集群容器（master / slave1 / slave2）..."
  compose up -d
  if ! wait_healthy; then
    die "集群启动未在限定时间内完成，请查看日志后重试 ./deploy.sh status 或 ./deploy.sh logs"
  fi
  if [ "$do_verify" -eq 1 ]; then
    log "执行可用性验证..."
    bash "$ROOT/scripts/verify.sh" || { warn "部分验证项未通过，详见上方输出"; exit 1; }
  fi
  log "部署完成！常用入口见 ./deploy.sh help 或 README.md"
}

cmd_build() {
  local force=0
  [ "${1:-}" = "--force" ] && force=1
  check_prereq
  ensure_node_image "$force"
  log "镜像构建完成: $IMAGE_NAME"
}

cmd_start()  { check_prereq; compose start; wait_healthy; }
cmd_stop()   { check_prereq; log "停止集群容器（保留数据卷与容器）..."; compose stop; }
cmd_down()   { check_prereq; log "移除集群容器与网络（保留数据卷）..."; compose down; }
cmd_destroy() {
  check_prereq
  local yes=0 arg
  for arg in "$@"; do
    case "$arg" in --yes|-y) yes=1 ;; esac
  done
  if [ "$yes" -ne 1 ]; then
    read -r -p "将删除三个容器、网络以及全部数据卷（HDFS/MySQL/ClickHouse 等数据都会丢失），确认? [y/N] " ans
    [ "$ans" = "y" ] || [ "$ans" = "Y" ] || { log "已取消"; exit 0; }
  fi
  compose down -v --remove-orphans
  log "已删除集群容器、网络与数据卷"
}

cmd_status() {
  check_prereq
  log "容器状态:"
  compose ps
  local n
  for n in master slave1 slave2; do
    if docker ps --format '{{.Names}}' | grep -qx "bigdata-$n"; then
      echo "--- bigdata-$n 端口状态 ---"
      docker exec "bigdata-$n" bash /opt/bigdata-deploy/scripts/services.sh status 2>/dev/null || true
    fi
  done
}

cmd_logs() {
  check_prereq
  if [ $# -gt 0 ]; then compose logs -f --tail=200 "$1"; else compose logs -f --tail=100; fi
}

cmd_exec() {
  check_prereq
  local node="${1:-master}"
  shift || true
  case "$node" in master|slave1|slave2) ;; *) die "节点必须是 master / slave1 / slave2" ;; esac
  if [ $# -gt 0 ]; then
    docker exec -it "bigdata-$node" "$@"
  else
    docker exec -it "bigdata-$node" bash -l
  fi
}

cmd_verify() { bash "$ROOT/scripts/verify.sh"; }

cmd_help() {
  cat <<'USAGE'
楚怡杯大数据应用开发赛项 Docker 一键部署脚本

用法: ./deploy.sh <命令> [参数]

命令:
  up [--skip-verify] [--rebuild]   一键部署（下载安装包 -> 构建镜像 -> 启动三节点集群 -> 验证）
  build [--force]                  只准备安装包/构建镜像
  verify                           对已运行的集群做组件可用性验证
  status                           查看容器与各节点端口状态
  logs [master|slave1|slave2]      查看容器日志
  exec <master|slave1|slave2> [cmd] 进入节点容器（默认 bash）
  start                            启动已停止的集群容器
  stop                             停止集群容器（保留容器与数据）
  down                             删除容器与网络（保留数据卷）
  destroy [--yes]                  彻底删除容器、网络与数据卷
  help                             显示本帮助

SSH 登录（密码均为 123456）:
  ssh -p 2222 root@127.0.0.1   # master
  ssh -p 2223 root@127.0.0.1   # slave1
  ssh -p 2224 root@127.0.0.1   # slave2
USAGE
}

case "${1:-up}" in
  up)      shift; cmd_up "$@" ;;
  build)   shift; cmd_build "$@" ;;
  verify)  shift; cmd_verify ;;
  status)  shift; cmd_status ;;
  logs)    shift; cmd_logs "$@" ;;
  exec)    shift; cmd_exec "$@" ;;
  start)   shift; cmd_start ;;
  stop)    shift; cmd_stop ;;
  down)    shift; cmd_down ;;
  destroy) shift; cmd_destroy "$@" ;;
  help|-h|--help) cmd_help ;;
  *) die "未知命令: $1（执行 ./deploy.sh help 查看帮助）" ;;
esac
```



**`Dockerfile`**

```dockerfile
# syntax=docker/dockerfile:1
# 赛项大数据平台节点镜像（CentOS 7 + JDK8 + 全部大数据组件）
# 构建前请先执行 scripts/download-packages.sh 与 scripts/build-azkaban.sh
ARG BASE_IMAGE=bigdata/centos7:7.9.2009

# ============================================================ 构建阶段
FROM ${BASE_IMAGE} AS builder
ENV TZ=Asia/Shanghai
RUN sed -i 's|^mirrorlist=|#mirrorlist=|g; s|^#baseurl=http://mirror.centos.org|baseurl=https://mirrors.huaweicloud.com/centos-vault|g' /etc/yum.repos.d/CentOS-*.repo \
 && yum clean all \
 && yum install -y gcc gcc-c++ make tar gzip unzip which findutils \
 && yum clean all && rm -rf /var/cache/yum

COPY packages/ /tmp/packages/

RUN set -eux; \
    mkdir -p /opt/module; cd /opt/module; \
    tar -xzf /tmp/packages/jdk-8u202-linux-x64.tar.gz; \
    tar -xzf /tmp/packages/hadoop-3.1.3.tar.gz; \
    tar -xzf /tmp/packages/apache-zookeeper-3.5.7-bin.tar.gz; \
    tar -xzf /tmp/packages/apache-hive-3.1.2-bin.tar.gz; \
    tar -xzf /tmp/packages/apache-flume-1.9.0-bin.tar.gz; \
    tar -xzf /tmp/packages/kafka_2.12-2.4.1.tgz; \
    tar -xzf /tmp/packages/spark-3.1.1-bin-hadoop3.2.tgz; \
    tar -xzf /tmp/packages/flink-1.14.0-bin-scala_2.12.tgz; \
    tar -xzf /tmp/packages/hbase-2.2.3-bin.tar.gz; \
    tar -xzf /tmp/packages/apache-dolphinscheduler-3.1.4-bin.tar.gz; \
    tar -xzf /tmp/packages/apache-maven-3.8.8-bin.tar.gz; \
    tar -xzf /tmp/packages/scala-2.12.15.tgz; \
    tar -xzf /tmp/packages/mysql-5.7.38-linux-glibc2.12-x86_64.tar.gz; \
    tar -xzf /tmp/packages/azkaban-solo-server-3.84.4.tar.gz; \
    \
    # Redis 6.2.6 源码编译
    tar -xzf /tmp/packages/redis-6.2.6.tar.gz -C /tmp; \
    make -C /tmp/redis-6.2.6 -j"$(nproc)" > /tmp/redis-build.log 2>&1; \
    make -C /tmp/redis-6.2.6 PREFIX=/opt/module/redis-6.2.6 install >> /tmp/redis-build.log 2>&1; \
    mkdir -p /opt/module/redis-6.2.6/conf; \
    cp /tmp/redis-6.2.6/redis.conf /opt/module/redis-6.2.6/conf/redis.conf.orig; \
    \
    # ClickHouse 21.9.4.35 二进制与目录结构
    mkdir -p /tmp/ch /opt/module/clickhouse/bin /opt/module/clickhouse/etc/clickhouse-server; \
    tar -xzf /tmp/packages/clickhouse-common-static-21.9.4.35.tgz -C /tmp/ch; \
    tar -xzf /tmp/packages/clickhouse-server-21.9.4.35.tgz -C /tmp/ch; \
    cp /tmp/ch/clickhouse-common-static-21.9.4.35/usr/bin/clickhouse /opt/module/clickhouse/bin/clickhouse; \
    chmod 755 /opt/module/clickhouse/bin/clickhouse; \
    ln -sfn clickhouse /opt/module/clickhouse/bin/clickhouse-server; \
    ln -sfn clickhouse /opt/module/clickhouse/bin/clickhouse-client; \
    \
    # 统一软链接，方便使用 /opt/module/<组件名>
    cd /opt/module; \
    ln -sfn jdk1.8.0_202 jdk; \
    ln -sfn hadoop-3.1.3 hadoop; \
    ln -sfn spark-3.1.1-bin-hadoop3.2 spark; \
    ln -sfn apache-hive-3.1.2-bin hive; \
    ln -sfn apache-zookeeper-3.5.7-bin zookeeper; \
    ln -sfn kafka_2.12-2.4.1 kafka; \
    ln -sfn flink-1.14.0 flink; \
    ln -sfn hbase-2.2.3 hbase; \
    ln -sfn apache-flume-1.9.0-bin flume; \
    ln -sfn scala-2.12.15 scala; \
    ln -sfn apache-maven-3.8.8 maven; \
    ln -sfn mysql-5.7.38-linux-glibc2.12-x86_64 mysql; \
    ln -sfn mysql-5.7.38-linux-glibc2.12-x86_64 mysql-5.7.38; \
    ln -sfn redis-6.2.6 redis; \
    ln -sfn apache-dolphinscheduler-3.1.4-bin dolphinscheduler; \
    \
    # Hudi 0.12.0 与 MySQL JDBC 驱动集成
    cp /tmp/packages/hudi-spark3.1-bundle_2.12-0.12.0.jar /opt/module/spark-3.1.1-bin-hadoop3.2/jars/; \
    cp /tmp/packages/mysql-connector-java-5.1.49.jar /opt/module/apache-hive-3.1.2-bin/lib/; \
    cp /tmp/packages/mysql-connector-java-5.1.49.jar /opt/module/spark-3.1.1-bin-hadoop3.2/jars/; \
    cp /tmp/packages/mysql-connector-java-5.1.49.jar /opt/module/flink-1.14.0/lib/; \
    cp /tmp/packages/mysql-connector-java-8.0.28.jar /opt/module/apache-dolphinscheduler-3.1.4-bin/standalone-server/libs/standalone-server/; \
    \
    # Hive 自带 guava-19 与 Hadoop 3.1.3 的 guava-27 冲突，替换为 Hadoop 版本
    rm -f /opt/module/apache-hive-3.1.2-bin/lib/guava-19.0.jar; \
    cp /opt/module/hadoop-3.1.3/share/hadoop/common/lib/guava-27.0-jre.jar /opt/module/apache-hive-3.1.2-bin/lib/; \
    \
    # HBase 2.2.3 二进制包内置 Hadoop 2.8.5 客户端，移走以使用 Hadoop 3.1.3 的 hadoop classpath
    mkdir -p /opt/module/hbase-2.2.3/lib/hadoop-2.8.5-unused; \
    for f in /opt/module/hbase-2.2.3/lib/hadoop-*.jar; do \
      case "$f" in *-2.8.5.jar) mv "$f" /opt/module/hbase-2.2.3/lib/hadoop-2.8.5-unused/ ;; esac; \
    done; \
    \
    rm -rf /tmp/packages /tmp/redis-6.2.6 /tmp/redis-build.log /tmp/ch; \
    echo "BUILDER_STAGE_OK"

# ============================================================ 运行阶段
FROM ${BASE_IMAGE}
ENV TZ=Asia/Shanghai \
    LANG=en_US.UTF-8
RUN sed -i 's|^mirrorlist=|#mirrorlist=|g; s|^#baseurl=http://mirror.centos.org|baseurl=https://mirrors.huaweicloud.com/centos-vault|g' /etc/yum.repos.d/CentOS-*.repo \
 && yum clean all \
 && yum install -y openssh-server openssh-clients net-tools hostname procps-ng which vim-enhanced \
        tar gzip curl wget libaio numactl-libs shadow-utils sudo \
 && yum clean all && rm -rf /var/cache/yum

# 运行用户、SSH 主机密钥与免密登录
RUN groupadd -g 27 mysql || true; \
    useradd -u 27 -g 27 -M -s /sbin/nologin mysql || true; \
    groupadd -g 1001 clickhouse || true; \
    useradd -u 1001 -g 1001 -m -d /var/lib/clickhouse -s /sbin/nologin clickhouse || true; \
    ssh-keygen -A; \
    mkdir -p /root/.ssh /data /opt/software /run/sshd /opt/bigdata-deploy; \
    ssh-keygen -t rsa -b 2048 -N '' -f /root/.ssh/id_rsa >/dev/null; \
    cp /root/.ssh/id_rsa.pub /root/.ssh/authorized_keys; \
    chmod 700 /root/.ssh; \
    chmod 600 /root/.ssh/id_rsa /root/.ssh/authorized_keys; \
    echo 'root:123456' | chpasswd

COPY --from=builder /opt/module /opt/module
COPY config/profile.d/bigdata.sh /etc/profile.d/bigdata.sh
COPY config/ssh/config /root/.ssh/config
COPY config/templates/ /opt/bigdata-deploy/templates/
COPY scripts/container/ /opt/bigdata-deploy/scripts/

RUN chmod 644 /etc/profile.d/bigdata.sh; \
    chmod 600 /root/.ssh/config; \
    chmod 755 /opt/bigdata-deploy /opt/bigdata-deploy/scripts /opt/bigdata-deploy/templates; \
    chmod 755 /opt/bigdata-deploy/scripts/*.sh; \
    chmod -R a+rX /opt/bigdata-deploy/templates; \
    sed -i -e 's/^#\?PermitRootLogin.*/PermitRootLogin yes/' \
           -e 's/^#\?PasswordAuthentication.*/PasswordAuthentication yes/' \
           -e 's/^#\?UseDNS.*/UseDNS no/' /etc/ssh/sshd_config; \
    printf '\nPermitRootLogin yes\nPasswordAuthentication yes\nUsePAM no\n' >> /etc/ssh/sshd_config; \
    ln -sfn /usr/share/zoneinfo/Asia/Shanghai /etc/localtime || true; \
    echo 'Asia/Shanghai' > /etc/timezone; \
    mkdir -p /opt/module/hbase-2.2.3/lib/unused-guava; \
    mv /opt/module/hbase-2.2.3/lib/guava-*.jar /opt/module/hbase-2.2.3/lib/unused-guava/ 2>/dev/null || true; \
    cp /opt/module/hadoop-3.1.3/share/hadoop/common/lib/guava-27.0-jre.jar /opt/module/hbase-2.2.3/lib/; \
    echo "FINAL_STAGE_OK"

WORKDIR /root
ENTRYPOINT ["/opt/bigdata-deploy/scripts/entrypoint.sh"]
```



**`docker-compose.yml`**

```yaml
name: bigdata

x-common: &common
  image: ${IMAGE_NAME:-bigdata-node:3.0}
  init: true
  restart: "no"
  stop_grace_period: 90s
  healthcheck:
    test: ["CMD-SHELL", "test -f /run/bigdata-ready"]
    interval: 5s
    timeout: 3s
    retries: 150
    start_period: 10s
  volumes:
    - ./packages:/opt/host-packages:ro

services:
  master:
    <<: *common
    container_name: bigdata-master
    hostname: master
    networks:
      bigdata:
        ipv4_address: 172.30.0.10
    extra_hosts:
      - "master:172.30.0.10"
      - "slave1:172.30.0.11"
      - "slave2:172.30.0.12"
    ports:
      - "2222:22"        # SSH master
      - "2181:2181"      # ZooKeeper
      - "3306:3306"      # MySQL
      - "6379:6379"      # Redis
      - "8123:8123"      # ClickHouse HTTP
      - "9001:9001"      # ClickHouse TCP
      - "9083:9083"      # Hive Metastore
      - "9092:9092"      # Kafka broker 0
      - "9870:9870"      # HDFS NameNode UI
      - "8088:8088"      # YARN ResourceManager UI
      - "19888:19888"    # MapReduce JobHistory UI
      - "10000:10000"    # HiveServer2
      - "10002:10002"    # HiveServer2 Web UI
      - "16010:16010"    # HBase Master UI
      - "18080:18080"    # Spark HistoryServer UI
      - "12345:12345"    # DolphinScheduler API/UI
      - "8081:8081"      # Azkaban Web UI
      - "8042:8042"      # NodeManager UI (master)
      - "9864:9864"      # DataNode UI (master)
    volumes:
      - ./packages:/opt/host-packages:ro
      - master_data:/data

  slave1:
    <<: *common
    container_name: bigdata-slave1
    hostname: slave1
    networks:
      bigdata:
        ipv4_address: 172.30.0.11
    extra_hosts:
      - "master:172.30.0.10"
      - "slave1:172.30.0.11"
      - "slave2:172.30.0.12"
    ports:
      - "2223:22"        # SSH slave1
      - "8043:8042"      # NodeManager UI (slave1)
      - "9865:9864"      # DataNode UI (slave1)
      - "16011:16010"    # HBase 备份 Master UI
      - "16030:16030"    # HBase RegionServer UI (slave1)
      - "9093:9092"      # Kafka broker 1
    volumes:
      - ./packages:/opt/host-packages:ro
      - slave1_data:/data

  slave2:
    <<: *common
    container_name: bigdata-slave2
    hostname: slave2
    networks:
      bigdata:
        ipv4_address: 172.30.0.12
    extra_hosts:
      - "master:172.30.0.10"
      - "slave1:172.30.0.11"
      - "slave2:172.30.0.12"
    ports:
      - "2224:22"        # SSH slave2
      - "8044:8042"      # NodeManager UI (slave2)
      - "9866:9864"      # DataNode UI (slave2)
      - "16031:16030"    # HBase RegionServer UI (slave2)
      - "9094:9092"      # Kafka broker 2
    volumes:
      - ./packages:/opt/host-packages:ro
      - slave2_data:/data

networks:
  bigdata:
    name: bigdata-net
    driver: bridge
    ipam:
      config:
        - subnet: 172.30.0.0/24

volumes:
  master_data:
    name: bigdata-master-data
  slave1_data:
    name: bigdata-slave1-data
  slave2_data:
    name: bigdata-slave2-data
```



**`.env`**

```ini
# Docker Compose 变量（deploy.sh / docker-compose.yml 共用）
COMPOSE_PROJECT_NAME=bigdata
IMAGE_NAME=bigdata-node:3.0
BASE_IMAGE=bigdata/centos7:7.9.2009
```



**`.dockerignore`**

```text
build/
data/
logs/
*.log
*.part
README.md
deploy.sh
scripts/verify.sh
scripts/download-packages.sh
scripts/build-azkaban.sh
scripts/azkaban-init.gradle
scripts/patch-azkaban.py
```

## 附录 B 构建与下载脚本

**`scripts/download-packages.sh`**

```bash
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
```



**`scripts/build-azkaban.sh`**

```bash
#!/usr/bin/env bash
# 从 Azkaban 3.84.4 官方源码包构建 azkaban-solo-server 分发包
# 产物: packages/azkaban-solo-server-3.84.4.tar.gz
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PKG="$ROOT/packages"
WORK="$ROOT/build/azkaban"
SRC="$WORK/src"
RUNNER="$WORK/runner"
GRADLE_HOME="$WORK/gradle-4.6"
CACHE="$WORK/gradle-home"
OUT="$PKG/azkaban-solo-server-3.84.4.tar.gz"
BUILDER_IMAGE="${AZKABAN_BUILDER_IMAGE:-bigdata/eclipse-temurin:8-jdk}"

if [ -s "$OUT" ] && [ "${FORCE:-0}" != "1" ]; then
  echo "[跳过] $OUT 已存在"
  exit 0
fi
for f in azkaban-3.84.4-source.tar.gz gradle-4.6-all.zip; do
  [ -s "$PKG/$f" ] || { echo "缺少 $PKG/$f，请先运行 scripts/download-packages.sh"; exit 1; }
done

# 若本地没有构建镜像，则通过 Docker 镜像代理拉取 eclipse-temurin:8-jdk
if ! docker image inspect "$BUILDER_IMAGE" >/dev/null 2>&1; then
  for src in gh-proxy.org/docker/library/eclipse-temurin:8-jdk eclipse-temurin:8-jdk; do
    if timeout 300 docker pull "$src"; then
      docker tag "$src" "$BUILDER_IMAGE"
      break
    fi
  done
fi
docker image inspect "$BUILDER_IMAGE" >/dev/null 2>&1 || { echo "无法获取构建镜像 $BUILDER_IMAGE"; exit 1; }

rm -rf "$SRC" "$GRADLE_HOME"
mkdir -p "$SRC" "$RUNNER" "$GRADLE_HOME" "$CACHE"
# 解压源码包到独立的空目录
tar -xzf "$PKG/azkaban-3.84.4-source.tar.gz" -C "$SRC" --strip-components=1
# 解压 Gradle 4.6（JDK8 兼容）
unzip -q -o "$PKG/gradle-4.6-all.zip" -d "$WORK"
[ -x "$GRADLE_HOME/bin/gradle" ] || { echo "Gradle 解压失败"; exit 1; }
# 打补丁（版本号固定 3.84.4，去掉非必要插件）
python3 -I "$ROOT/scripts/patch-azkaban.py" "$SRC/build.gradle" "$SRC/azkaban-web-server/build.gradle"

echo "[构建] Azkaban 3.84.4 solo-server（首次构建需下载 Gradle 依赖，约 5-15 分钟）..."
PROXY_ARGS=()
if [ -n "${HTTPS_PROXY:-}" ]; then
  phost="$(echo "$HTTPS_PROXY" | sed -E 's#^[a-z]+://##; s#:.*##')"
  pport="$(echo "$HTTPS_PROXY" | sed -E 's#.*:##')"
  PROXY_ARGS=(-e GRADLE_OPTS="-Dhttp.proxyHost=$phost -Dhttp.proxyPort=$pport -Dhttps.proxyHost=$phost -Dhttps.proxyPort=$pport")
fi
# 构建脚本的工作目录是空目录 /runner，源码通过 -p 参数传入；源码在容器内复制一份再编译
docker run --rm --network host \
  -e GRADLE_USER_HOME=/gradle-home \
  "${PROXY_ARGS[@]}" \
  -v "$SRC:/src:ro" \
  -v "$PKG:/packages:ro" \
  -v "$RUNNER:/runner" \
  -v "$GRADLE_HOME:/opt/gradle-4.6:ro" \
  -v "$ROOT/scripts/azkaban-init.gradle:/tmp/init.gradle:ro" \
  -v "$CACHE:/gradle-home" \
  -w /runner \
  "$BUILDER_IMAGE" \
  bash -c 'set -euo pipefail
    rm -rf /runner/work /runner/azkaban-solo-server-3.84.4.tar.gz
    cp -a /src /runner/work
    chmod -R u+w /runner/work
    mkdir -p /opt/node && tar -xzf /packages/node-v8.10.0-linux-x64.tar.gz -C /opt/node --strip-components=1
    export PATH=/opt/node/bin:$PATH
    export NPM_CONFIG_REGISTRY=https://mirrors.huaweicloud.com/repository/npm/
    /opt/gradle-4.6/bin/gradle --no-daemon -I /tmp/init.gradle -p /runner/work :azkaban-solo-server:installDist
    tar -czf /runner/azkaban-solo-server-3.84.4.tar.gz -C /runner/work/azkaban-solo-server/build/install azkaban-solo-server' \
  > "$WORK/build.log" 2>&1 || { echo "Azkaban 构建失败，日志末尾："; tail -40 "$WORK/build.log"; exit 1; }

cp -f "$RUNNER/azkaban-solo-server-3.84.4.tar.gz" "$OUT"
echo "[完成] $OUT ($(du -h "$OUT" | cut -f1))"
```



**`scripts/patch-azkaban.py`**

```python
#!/usr/bin/env python3
"""去掉 Azkaban 3.84.4 build.gradle 中与离线构建无关的插件（build-scan/coveralls/semver-git/compare-gradle-builds），
并把版本号固定为 3.84.4，便于在无外网 git 标签的环境下用 Gradle 4.6 构建 solo-server 分发包。"""
import sys

path = sys.argv[1]
s = open(path, encoding="utf-8").read()

old_plugins = """plugins {
  id 'com.gradle.build-scan' version '1.9'
  id 'com.github.kt3k.coveralls' version '2.6.3'
  id 'jacoco'
}

buildScan {
  licenseAgreementUrl = 'https://gradle.com/terms-of-service'
  licenseAgree = 'yes'
}

apply plugin: 'com.cinnober.gradle.semver-git'

apply plugin: 'compare-gradle-builds'

compareGradleBuilds {
  targetBuild.gradleVersion = "4.0"
}
"""
new_plugins = """plugins {
  id 'jacoco'
}

version = '3.84.4'
"""
assert old_plugins in s, "plugins block not found"
s = s.replace(old_plugins, new_plugins)

s = s.replace("    classpath 'com.cinnober.gradle:semver-git:2.2.3'\n", "")

old_coveralls = """
coveralls {
  sourceDirs = publishedProjects.sourceSets.main.allSource.srcDirs.flatten()
  jacocoReportPath = "${buildDir}/reports/jacoco/jacocoAggregateReport/jacocoAggregateReport.xml"
}

tasks.coveralls {
  dependsOn jacocoAggregateReport
}
"""
assert old_coveralls in s, "coveralls block not found"
s = s.replace(old_coveralls, "\n")

open(path, "w", encoding="utf-8").write(s)
print("patched", path)


def patch_web_build_gradle(p):
    """让 azkaban-web-server 使用系统已安装的 Node（node-v8.10.0），避免从 nodejs.org 下载。"""
    t = open(p, encoding="utf-8").read()
    assert "download = true" in t, "node download flag not found"
    t = t.replace("download = true", "download = false")
    open(p, "w", encoding="utf-8").write(t)
    print("patched", p)


if len(sys.argv) > 2:
    patch_web_build_gradle(sys.argv[2])
print("patched", path)
```



**`scripts/azkaban-init.gradle`**

```groovy
// 让 Gradle 优先从华为云 Maven 镜像解析依赖
allprojects {
  buildscript {
    repositories {
      maven { url 'https://mirrors.huaweicloud.com/repository/maven/' }
    }
  }
  repositories {
    maven { url 'https://mirrors.huaweicloud.com/repository/maven/' }
  }
}
```

## 附录 C 容器内脚本与环境配置

**`scripts/container/entrypoint.sh`**

```bash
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
```



**`scripts/container/lib.sh`**

```bash
#!/bin/bash
# 容器内通用函数库

log() {
  echo "[$(date '+%F %T')] [${NODE_HOST:-unknown}] $*"
}

# 读取 /etc/profile 中的环境变量（/etc/profile.d/bigdata.sh）
load_env() {
  set +u
  # shellcheck disable=SC1091
  source /etc/profile >/dev/null 2>&1 || true
  set -u
}

# 当前节点容器固定 IPv4 地址（与 docker-compose.yml 保持一致）
node_ip() {
  case "${NODE_HOST:-$(hostname)}" in
    master) echo 172.30.0.10 ;;
    slave1) echo 172.30.0.11 ;;
    slave2) echo 172.30.0.12 ;;
    *) getent ahostsv4 "$(hostname)" | awk 'NR==1{print $1}' ;;
  esac
}

# 判断本机端口是否已监听（连接本节点的 IPv4 地址，兼容仅绑定节点 IP 的服务）
port_open() {
  local port="$1" ip
  ip="$(node_ip)"
  timeout 2 bash -c "exec 3<>/dev/tcp/${ip}/${port}" >/dev/null 2>&1
}

# 等待本机/远端端口可连接: wait_for_port <host> <port> <timeout_seconds>
wait_for_port() {
  local host="$1" port="$2" tmo="${3:-120}"
  local deadline=$((SECONDS + tmo))
  while [ $SECONDS -lt $deadline ]; do
    if timeout 2 bash -c "exec 3<>/dev/tcp/${host}/${port}" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  log "等待端口超时: ${host}:${port} (${tmo}s)"
  return 1
}

wait_for_http() {
  local url="$1" tmo="${2:-120}"
  local deadline=$((SECONDS + tmo))
  while [ $SECONDS -lt $deadline ]; do
    if curl -fsS --max-time 3 "$url" >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  log "等待 HTTP 服务超时: ${url} (${tmo}s)"
  return 1
}
```



**`scripts/container/bootstrap.sh`**

```bash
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
```



**`scripts/container/services.sh`**

```bash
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
```



**`config/profile.d/bigdata.sh`**

```bash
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
```



**`config/ssh/config`**

```sshconfig
Host *
    StrictHostKeyChecking no
    UserKnownHostsFile /dev/null
    LogLevel ERROR
    User root
```

## 附录 D 组件配置模板

说明：以下模板位于工程目录 `config/templates/`，构建镜像时复制到容器 `/opt/bigdata-deploy/templates/`，容器首次启动由 `bootstrap.sh` 渲染到各组件安装目录的 `conf/`。

### D.1 Hadoop

**`core-site.xml`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>fs.defaultFS</name>
    <value>hdfs://master:9000</value>
  </property>
  <property>
    <name>hadoop.tmp.dir</name>
    <value>/data/hadoop/tmp</value>
  </property>
  <property>
    <name>hadoop.http.staticuser.user</name>
    <value>root</value>
  </property>
  <property>
    <name>hadoop.proxyuser.root.hosts</name>
    <value>*</value>
  </property>
  <property>
    <name>hadoop.proxyuser.root.groups</name>
    <value>*</value>
  </property>
  <property>
    <name>io.compression.codecs</name>
    <value>org.apache.hadoop.io.compress.DefaultCodec,org.apache.hadoop.io.compress.GzipCodec,org.apache.hadoop.io.compress.BZip2Codec</value>
  </property>
</configuration>
```

**`hdfs-site.xml`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>dfs.namenode.name.dir</name>
    <value>file:///data/hadoop/namenode</value>
  </property>
  <property>
    <name>dfs.datanode.data.dir</name>
    <value>file:///data/hadoop/datanode</value>
  </property>
  <property>
    <name>dfs.replication</name>
    <value>2</value>
  </property>
  <property>
    <name>dfs.namenode.secondary.http-address</name>
    <value>slave1:9868</value>
  </property>
  <property>
    <name>dfs.namenode.http-address</name>
    <value>0.0.0.0:9870</value>
  </property>
  <property>
    <name>dfs.webhdfs.enabled</name>
    <value>true</value>
  </property>
  <property>
    <name>dfs.namenode.datanode.registration.ip-hostname-check</name>
    <value>false</value>
  </property>
  <property>
    <name>dfs.permissions.enabled</name>
    <value>true</value>
  </property>
</configuration>
```

**`mapred-site.xml`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>mapreduce.framework.name</name>
    <value>yarn</value>
  </property>
  <property>
    <name>yarn.app.mapreduce.am.env</name>
    <value>HADOOP_MAPRED_HOME=/opt/module/hadoop-3.1.3</value>
  </property>
  <property>
    <name>mapreduce.map.env</name>
    <value>HADOOP_MAPRED_HOME=/opt/module/hadoop-3.1.3</value>
  </property>
  <property>
    <name>mapreduce.reduce.env</name>
    <value>HADOOP_MAPRED_HOME=/opt/module/hadoop-3.1.3</value>
  </property>
  <property>
    <name>mapreduce.application.classpath</name>
    <value>$HADOOP_MAPRED_HOME/share/hadoop/mapreduce/*:$HADOOP_MAPRED_HOME/share/hadoop/mapreduce/lib/*</value>
  </property>
  <property>
    <name>mapreduce.jobhistory.address</name>
    <value>master:10020</value>
  </property>
  <property>
    <name>mapreduce.jobhistory.webapp.address</name>
    <value>master:19888</value>
  </property>
  <property>
    <name>mapreduce.jobhistory.done-dir</name>
    <value>/tmp/hadoop-yarn/staging/history/done_intermediate</value>
  </property>
</configuration>
```

**`yarn-site.xml`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>yarn.resourcemanager.hostname</name>
    <value>master</value>
  </property>
  <property>
    <name>yarn.resourcemanager.webapp.address</name>
    <value>0.0.0.0:8088</value>
  </property>
  <property>
    <name>yarn.nodemanager.aux-services</name>
    <value>mapreduce_shuffle</value>
  </property>
  <property>
    <name>yarn.nodemanager.aux-services.mapreduce_shuffle.class</name>
    <value>org.apache.hadoop.mapred.ShuffleHandler</value>
  </property>
  <property>
    <name>yarn.nodemanager.env-whitelist</name>
    <value>JAVA_HOME,HADOOP_COMMON_HOME,HADOOP_HDFS_HOME,HADOOP_CONF_DIR,CLASSPATH_PREPEND_DISTCACHE,HADOOP_YARN_HOME,HADOOP_HOME,PATH,LANG,TZ,HADOOP_MAPRED_HOME</value>
  </property>
  <property>
    <name>yarn.nodemanager.resource.memory-mb</name>
    <value>8192</value>
  </property>
  <property>
    <name>yarn.nodemanager.resource.cpu-vcores</name>
    <value>8</value>
  </property>
  <property>
    <name>yarn.scheduler.minimum-allocation-mb</name>
    <value>256</value>
  </property>
  <property>
    <name>yarn.scheduler.maximum-allocation-mb</name>
    <value>8192</value>
  </property>
  <property>
    <name>yarn.nodemanager.pmem-check-enabled</name>
    <value>false</value>
  </property>
  <property>
    <name>yarn.nodemanager.vmem-check-enabled</name>
    <value>false</value>
  </property>
  <property>
    <name>yarn.log-aggregation-enable</name>
    <value>true</value>
  </property>
  <property>
    <name>yarn.log.server.url</name>
    <value>http://master:19888/jobhistory/logs</value>
  </property>
  <property>
    <name>yarn.nodemanager.webapp.address</name>
    <value>0.0.0.0:8042</value>
  </property>
  <property>
    <name>yarn.application.classpath</name>
    <value>/opt/module/hadoop-3.1.3/etc/hadoop,/opt/module/hadoop-3.1.3/share/hadoop/common/*,/opt/module/hadoop-3.1.3/share/hadoop/common/lib/*,/opt/module/hadoop-3.1.3/share/hadoop/hdfs/*,/opt/module/hadoop-3.1.3/share/hadoop/hdfs/lib/*,/opt/module/hadoop-3.1.3/share/hadoop/mapreduce/*,/opt/module/hadoop-3.1.3/share/hadoop/mapreduce/lib/*,/opt/module/hadoop-3.1.3/share/hadoop/yarn/*,/opt/module/hadoop-3.1.3/share/hadoop/yarn/lib/*</value>
  </property>
</configuration>
```

**`workers`**

```bash
master
slave1
slave2
```

**`hadoop-env.sh`**

```bash
# Hadoop 运行环境
export JAVA_HOME=/opt/module/jdk1.8.0_202
export HADOOP_LOG_DIR=/data/logs/hadoop
export YARN_LOG_DIR=/data/logs/yarn
export HADOOP_PID_DIR=/data/run/hadoop
export YARN_PID_DIR=/data/run/yarn
export HADOOP_MAPRED_LOG_DIR=/data/logs/mapreduce
export HADOOP_MAPRED_PID_DIR=/data/run/mapreduce
# 避免 root 启动 daemon 时打印找不到用户名的警告
export HDFS_NAMENODE_USER=root
export HDFS_DATANODE_USER=root
export HDFS_SECONDARYNAMENODE_USER=root
export YARN_RESOURCEMANAGER_USER=root
export YARN_NODEMANAGER_USER=root
```

### D.2 ZooKeeper

**`zoo.cfg`**

```properties
tickTime=2000
initLimit=10
syncLimit=5
dataDir=/data/zookeeper
clientPort=2181
maxClientCnxns=0
autopurge.snapRetainCount=3
autopurge.purgeInterval=1
4lw.commands.whitelist=*
server.1=master:2888:3888
server.2=slave1:2888:3888
server.3=slave2:2888:3888
```

**`zookeeper-env.sh`**

```bash
export JAVA_HOME=/opt/module/jdk1.8.0_202
export ZOO_LOG_DIR=/data/logs/zookeeper
export ZOOPIDFILE=/data/run/zookeeper/zookeeper_server.pid
```

### D.3 Hive

**`hive-site.xml`**

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>javax.jdo.option.ConnectionURL</name>
    <value>jdbc:mysql://master:3306/metastore?createDatabaseIfNotExist=true&amp;useSSL=false&amp;characterEncoding=UTF-8&amp;serverTimezone=Asia/Shanghai</value>
  </property>
  <property>
    <name>javax.jdo.option.ConnectionDriverName</name>
    <value>com.mysql.jdbc.Driver</value>
  </property>
  <property>
    <name>javax.jdo.option.ConnectionUserName</name>
    <value>root</value>
  </property>
  <property>
    <name>javax.jdo.option.ConnectionPassword</name>
    <value>123456</value>
  </property>
  <property>
    <name>hive.metastore.uris</name>
    <value>thrift://master:9083</value>
  </property>
  <property>
    <name>hive.metastore.warehouse.dir</name>
    <value>/user/hive/warehouse</value>
  </property>
  <property>
    <name>hive.metastore.schema.verification</name>
    <value>false</value>
  </property>
  <property>
    <name>datanucleus.schema.autoCreateAll</name>
    <value>true</value>
  </property>
  <property>
    <name>hive.metastore.event.db.notification.api.auth</name>
    <value>false</value>
  </property>
  <property>
    <name>hive.server2.thrift.bind.host</name>
    <value>0.0.0.0</value>
  </property>
  <property>
    <name>hive.server2.thrift.port</name>
    <value>10000</value>
  </property>
  <property>
    <name>hive.server2.enable.doAs</name>
    <value>false</value>
  </property>
  <property>
    <name>hive.exec.dynamic.partition</name>
    <value>true</value>
  </property>
  <property>
    <name>hive.exec.dynamic.partition.mode</name>
    <value>nonstrict</value>
  </property>
  <property>
    <name>hive.strict.managed.tables</name>
    <value>false</value>
  </property>
  <property>
    <name>hive.exec.scratchdir</name>
    <value>/tmp/hive</value>
  </property>
  <property>
    <name>hive.exec.local.scratchdir</name>
    <value>/data/hive/tmp</value>
  </property>
  <property>
    <name>hive.downloaded.resources.dir</name>
    <value>/data/hive/resources</value>
  </property>
  <property>
    <name>hive.querylog.location</name>
    <value>/data/hive/logs</value>
  </property>
  <property>
    <name>hive.server2.logging.operation.log.location</name>
    <value>/data/hive/logs/operation_logs</value>
  </property>
  <property>
    <name>hive.server2.webui.host</name>
    <value>0.0.0.0</value>
  </property>
  <property>
    <name>hive.server2.webui.port</name>
    <value>10002</value>
  </property>
  <property>
    <name>hive.zookeeper.quorum</name>
    <value>master,slave1,slave2</value>
  </property>
  <property>
    <name>hive.zookeeper.client.port</name>
    <value>2181</value>
  </property>
</configuration>
```

**`hive-env.sh`**

```bash
export JAVA_HOME=/opt/module/jdk1.8.0_202
export HADOOP_HOME=/opt/module/hadoop-3.1.3
export HIVE_CONF_DIR=/opt/module/apache-hive-3.1.2-bin/conf
export HIVE_LOG_DIR=/data/logs/hive
export HIVE_AUX_JARS_PATH=
```

### D.4 HBase

**`hbase-site.xml`**

```xml
<?xml version="1.0"?>
<?xml-stylesheet type="text/xsl" href="configuration.xsl"?>
<configuration>
  <property>
    <name>hbase.cluster.distributed</name>
    <value>true</value>
  </property>
  <property>
    <name>hbase.rootdir</name>
    <value>hdfs://master:9000/hbase</value>
  </property>
  <property>
    <name>hbase.zookeeper.quorum</name>
    <value>master,slave1,slave2</value>
  </property>
  <property>
    <name>hbase.zookeeper.property.clientPort</name>
    <value>2181</value>
  </property>
  <property>
    <name>zookeeper.znode.parent</name>
    <value>/hbase</value>
  </property>
  <property>
    <name>hbase.master.info.port</name>
    <value>16010</value>
  </property>
  <property>
    <name>hbase.regionserver.info.port</name>
    <value>16030</value>
  </property>
  <property>
    <name>hbase.unsafe.stream.capability.enforce</name>
    <value>false</value>
  </property>
  <property>
    <name>hbase.wal.provider</name>
    <value>filesystem</value>
  </property>
</configuration>
```

**`hbase-env.sh`**

```bash
export JAVA_HOME=/opt/module/jdk1.8.0_202
export HBASE_MANAGES_ZK=false
export HADOOP_HOME=/opt/module/hadoop-3.1.3
export HBASE_LOG_DIR=/data/logs/hbase
export HBASE_PID_DIR=/data/run/hbase
export HBASE_OPTS="-XX:+UseConcMarkSweepGC"
```

**`regionservers`**

```text
slave1
slave2
```

**`backup-masters`**

```text
slave1
```

### D.5 Spark / Hudi

**`spark-env.sh`**

```bash
export JAVA_HOME=/opt/module/jdk1.8.0_202
export HADOOP_HOME=/opt/module/hadoop-3.1.3
export HADOOP_CONF_DIR=/opt/module/hadoop-3.1.3/etc/hadoop
export YARN_CONF_DIR=/opt/module/hadoop-3.1.3/etc/hadoop
export SPARK_LOG_DIR=/data/logs/spark
export SPARK_PID_DIR=/data/run/spark
export SPARK_LOCAL_IP=@NODE_IP@
export SPARK_HISTORY_OPTS="-Dspark.history.ui.port=18080 -Dspark.history.fs.logDirectory=hdfs://master:9000/spark-logs"
```

**`spark-defaults.conf`**

```properties
spark.master                     yarn
spark.eventLog.enabled           true
spark.eventLog.dir               hdfs://master:9000/spark-logs
spark.history.fs.logDirectory    hdfs://master:9000/spark-logs
spark.history.ui.port            18080
spark.driver.memory              1g
spark.executor.memory            1g
spark.executor.cores             1
spark.executor.instances         2
spark.yarn.maxAppAttempts        1
spark.serializer                 org.apache.spark.serializer.KryoSerializer
spark.sql.extensions             org.apache.spark.sql.hudi.HoodieSparkSessionExtension
spark.sql.shuffle.partitions     4
spark.driver.extraJavaOptions    -Dfile.encoding=UTF-8
spark.executor.extraJavaOptions  -Dfile.encoding=UTF-8
spark.hadoop.fs.defaultFS        hdfs://master:9000
```

### D.6 Flink

**`flink-conf.yaml`**

```yaml
# Flink 1.14.0 配置（YARN per-job 模式）
# 说明：jobmanager/taskmanager 的绑定地址由 YARN per-job 模式自动决定，这里不配置单机地址；
# REST 端口使用 18081，避免与 master 节点上的 Azkaban(8081) 冲突（YARN 容器与节点容器共用网络命名空间）。
jobmanager.memory.process.size: 1600m
taskmanager.memory.process.size: 2048m
taskmanager.numberOfTaskSlots: 4
parallelism.default: 1
rest.bind-address: 0.0.0.0
rest.port: 18081
env.java.home: /opt/module/jdk1.8.0_202
env.hadoop.conf.dir: /opt/module/hadoop-3.1.3/etc/hadoop
env.yarn.conf.dir: /opt/module/hadoop-3.1.3/etc/hadoop
classloader.check-leaked-classloader: false
```

### D.7 Kafka

**`server.properties`**

```properties
broker.id=@BROKER_ID@
listeners=PLAINTEXT://0.0.0.0:9092
advertised.listeners=PLAINTEXT://@NODE_HOST@:9092
num.network.threads=3
num.io.threads=8
socket.send.buffer.bytes=102400
socket.receive.buffer.bytes=102400
socket.request.max.bytes=104857600
log.dirs=/data/kafka-logs
num.partitions=4
num.recovery.threads.per.data.dir=1
offsets.topic.replication.factor=2
transaction.state.log.replication.factor=2
transaction.state.log.min.isr=1
log.retention.hours=168
log.segment.bytes=1073741824
log.retention.check.interval.ms=300000
zookeeper.connect=master:2181,slave1:2181,slave2:2181
zookeeper.connection.timeout.ms=6000
group.initial.rebalance.delay.ms=0
delete.topic.enable=true
auto.create.topics.enable=true
```

### D.8 Redis

**`redis.conf`**

```properties
bind 0.0.0.0
protected-mode no
port 6379
tcp-backlog 511
timeout 0
tcp-keepalive 300
daemonize yes
supervised no
pidfile /data/redis/redis.pid
loglevel notice
logfile /data/logs/redis/redis.log
databases 16
always-show-logo yes
save 900 1
save 300 10
save 60 10000
stop-writes-on-bgsave-error yes
rdbcompression yes
rdbchecksum yes
dbfilename dump.rdb
dir /data/redis
appendonly no
```

### D.9 MySQL

**`my.cnf`**

```ini
[mysqld]
user=mysql
basedir=/opt/module/mysql-5.7.38
datadir=/data/mysql
socket=/data/mysql/mysql.sock
port=3306
bind-address=0.0.0.0
pid-file=/data/mysql/mysql.pid
log-error=/data/logs/mysql/mysqld.log
character-set-server=utf8mb4
collation-server=utf8mb4_general_ci
lower_case_table_names=0
explicit_defaults_for_timestamp=true
max_connections=500
max_allowed_packet=64M
skip-name-resolve
[client]
socket=/data/mysql/mysql.sock
port=3306
default-character-set=utf8mb4
[mysql]
default-character-set=utf8mb4
```

### D.10 ClickHouse

`config/templates/clickhouse/config.xml` 与 `users.xml` 来自 ClickHouse 21.9.4.35 官方 tgz 包，只做了下列定向修改（全文较长，工程目录中保存完整文件）：

| 修改项 | 原始值 | 本环境值 |
| --- | --- | --- |
| 根节点下监听地址 | `<!-- <listen_host>0.0.0.0</listen_host> -->`（注释） | `<listen_host>0.0.0.0</listen_host>`（生效） |
| `<tcp_port>` | `9000` | `9001` |
| 数据路径 `<path>` / `<tmp_path>` / `<user_files_path>` / `<format_schema_path>` / access 目录 | `/var/lib/clickhouse/...` | `/data/clickhouse/data/...` |
| 日志 `<log>` / `<errorlog>` | `/var/log/clickhouse-server/...` | `/data/clickhouse/logs/...` |
| `http_port` | `8123` | 保持 `8123` |

客户端配置文件 `config/templates/clickhouse/client-config.xml`（渲染到 `/etc/clickhouse-client/config.xml`），在 `<config>` 根下加入了 `<port>9001</port>`，其余为官方默认内容。

**`clickhouse/client-config.xml`**

```xml
<!-- Config set into /etc/clickhouse-client/. It's used if no other configs are found. -->
<config>
    <port>9001</port>
    <openSSL>
        <client> <!-- Used for connection to server's secure tcp port -->
            <loadDefaultCAFile>true</loadDefaultCAFile>
            <cacheSessions>true</cacheSessions>
            <disableProtocols>sslv2,sslv3</disableProtocols>
            <preferServerCiphers>true</preferServerCiphers>
            <!-- Use for self-signed: <verificationMode>none</verificationMode> -->
            <invalidCertificateHandler>
                <!-- Use for self-signed: <name>AcceptCertificateHandler</name> -->
                <name>RejectCertificateHandler</name>
            </invalidCertificateHandler>
        </client>
    </openSSL>
    <!--
        It's a custom prompt settings for the clickhouse-client
        Possible macros:
            {host}
            {port}
            {user}
            {database}
            {display_name}
        Terminal colors: https://misc.flogisoft.com/bash/tip_colors_and_formatting
        See also: https://wiki.hackzine.org/development/misc/readline-color-prompt.html
    -->
    <prompt_by_server_display_name>
        <default>{display_name} :) </default>
        <test>{display_name} \x01\e[1;32m\x02:)\x01\e[0m\x02 </test> <!-- if it matched to the substring "test" in the server display name - -->
        <production>{display_name} \x01\e[1;31m\x02:)\x01\e[0m\x02 </production> <!-- if it matched to the substring "production" in the server display name -->
    </prompt_by_server_display_name>

    <!-- 
        Settings adjustable via command-line parameters
        can take their defaults from that config file, see examples:

    <host>127.0.0.1</host>
    <port>9440</port>
    <secure>1</secure>
    <user>dbuser</user>
    <password>dbpwd123</password>
    <format>PrettyCompactMonoBlock</format>
    <multiline>1</multiline>
    <multiquery>1</multiquery>
    <stacktrace>1</stacktrace>
    <database>default2</database>
    <pager>less -SR</pager>
    <history_file>/home/user/clickhouse_custom_history.log</history_file>
    <max_parser_depth>2500</max_parser_depth>

        The same can be done on user-level configuration, just create & adjust: ~/.clickhouse-client/config.xml
    -->
</config>
```

### D.11 DolphinScheduler 3.1.4（standalone-server）

**`dolphinscheduler_env.sh`**

```bash
# DolphinScheduler 3.1.4 standalone-server 环境变量
export JAVA_HOME=/opt/module/jdk1.8.0_202
export DATABASE=mysql
export SPRING_PROFILES_ACTIVE=mysql
export SPRING_DATASOURCE_URL='jdbc:mysql://master:3306/dolphinscheduler?useUnicode=true&characterEncoding=UTF-8&useSSL=false&serverTimezone=Asia/Shanghai&allowPublicKeyRetrieval=true'
export SPRING_DATASOURCE_USERNAME=root
export SPRING_DATASOURCE_PASSWORD=123456
export SPRING_DATASOURCE_DRIVER_CLASS_NAME=com.mysql.cj.jdbc.Driver
export SPRING_SQL_INIT_MODE=never
export SPRING_CACHE_TYPE=none
export SPRING_JACKSON_TIME_ZONE=Asia/Shanghai
export REGISTRY_TYPE=zookeeper
export REGISTRY_ZOOKEEPER_CONNECT_STRING=master:2181,slave1:2181,slave2:2181
export HADOOP_HOME=/opt/module/hadoop-3.1.3
export HADOOP_CONF_DIR=/opt/module/hadoop-3.1.3/etc/hadoop
export SPARK_HOME1=/opt/module/spark-3.1.1-bin-hadoop3.2
export SPARK_HOME2=/opt/module/spark-3.1.1-bin-hadoop3.2
export HIVE_HOME=/opt/module/apache-hive-3.1.2-bin
export FLINK_HOME=/opt/module/flink-1.14.0
export PYTHON_HOME=/usr
export PATH=$HADOOP_HOME/bin:$SPARK_HOME2/bin:$JAVA_HOME/bin:$HIVE_HOME/bin:$FLINK_HOME/bin:$PATH
```


`config/templates/dolphinscheduler/common.properties` 在官方原始文件上修改了以下配置项（完整文件在工程 `config/templates/dolphinscheduler/common.properties`）：

| 配置项 | 原始值 | 本环境值 |
| --- | --- | --- |
| `data.basedir.path` | `/tmp/dolphinscheduler` | `/data/dolphinscheduler` |
| `resource.hdfs.fs.defaultFS` | `hdfs://mycluster:8020` | `hdfs://master:9000` |
| `resource.hdfs.root.user` | `hdfs` | `root` |
| `yarn.resourcemanager.ha.rm.ids` | `192.168.xx.xx,192.168.xx.xx` | 空 |
| `yarn.application.status.address` | `http://ds1:%s/ws/v1/cluster/apps/%s` | `http://master:8088/ws/v1/cluster/apps/%s` |
| `yarn.job.history.status.address` | `http://ds1:19888/ws/v1/history/mapreduce/jobs/%s` | `http://master:19888/ws/v1/history/mapreduce/jobs/%s` |
| `sudo.enable` | `true` | `false` |

`standalone-server/conf/application.yaml` 保持官方包默认值，不改动；数据源、时区、SQL 初始化、ZooKeeper 注册地址等通过上面的环境变量在启动时覆盖。

### D.12 Azkaban 3.84.4（solo-server）

**`azkaban.properties`**

```properties
# Azkaban Personalization Settings
azkaban.name=Test
azkaban.label=My Local Azkaban
azkaban.color=#FF3601
azkaban.default.servlet.path=/index
web.resource.dir=web/
default.timezone.id=Asia/Shanghai
# Azkaban UserManager class
user.manager.class=azkaban.user.XmlUserManager
user.manager.xml.file=conf/azkaban-users.xml
# Loader for projects
executor.global.properties=conf/global.properties
azkaban.project.dir=/data/azkaban/projects
database.type=h2
h2.path=/data/azkaban/h2
h2.create.tables=true
# Velocity dev mode
velocity.dev.mode=false
# Azkaban Jetty server properties.
jetty.use.ssl=false
jetty.maxThreads=25
jetty.port=8081
# Azkaban Executor settings
executor.port=12321
# mail settings
mail.sender=
mail.host=
# User facing web server configurations used to construct the user facing server URLs. They are useful when there is a reverse proxy between Azkaban web servers and users.
# enduser -> myazkabanhost:443 -> proxy -> localhost:8081
# when this parameters set then these parameters are used to generate email links.
# if these parameters are not set then jetty.hostname, and jetty.port(if ssl configured jetty.ssl.port) are used.
# azkaban.webserver.external_hostname=myazkabanhost.com
# azkaban.webserver.external_ssl_port=443
# azkaban.webserver.external_port=8081
job.failure.email=
job.success.email=
lockdown.create.projects=false
cache.directory=/data/azkaban/cache
# JMX stats
jetty.connector.stats=true
executor.connector.stats=true
# Azkaban plugin settings
azkaban.jobtype.plugin.dir=plugins/jobtypes
# Number of executions to be displayed
azkaban.display.execution_page_size=16
azkaban.use.multiple.executors=true
# Azkaban Ramp Feature Configuration
#Ramp Feature Related
azkaban.ramp.enabled=true
azkaban.ramp.status.polling.enabled=true
azkaban.ramp.status.polling.interval.min=30
azkaban.ramp.status.push.interval.threshold=15
azkaban.ramp.status.pull.interval.threshold=100
```

### D.13 Flume 示例配置

**`flume-kafka.conf`**

```properties
# 示例：采集 /data_log 下三个日志文件，分别写入 Kafka 的 ChangeRecord / ProduceRecord / EnvironmentData 主题
# 启动：flume-ng agent -n a1 -c $FLUME_HOME/conf -f $FLUME_HOME/conf/examples/flume-kafka.conf -Dflume.root.logger=INFO,console
a1.sources = r1 r2 r3
a1.channels = c1 c2 c3
a1.sinks = k1 k2 k3

a1.sources.r1.type = taildir
a1.sources.r1.positionFile = /data/flume/taildir_position_change.json
a1.sources.r1.filegroups = f1
a1.sources.r1.filegroups.f1 = /data_log/ChangeRecord.*
a1.sources.r1.channels = c1

a1.sources.r2.type = taildir
a1.sources.r2.positionFile = /data/flume/taildir_position_produce.json
a1.sources.r2.filegroups = f1
a1.sources.r2.filegroups.f1 = /data_log/ProduceRecord.*
a1.sources.r2.channels = c2

a1.sources.r3.type = taildir
a1.sources.r3.positionFile = /data/flume/taildir_position_env.json
a1.sources.r3.filegroups = f1
a1.sources.r3.filegroups.f1 = /data_log/EnvironmentData.*
a1.sources.r3.channels = c3

a1.channels.c1.type = memory
a1.channels.c1.capacity = 10000
a1.channels.c1.transactionCapacity = 1000
a1.channels.c2.type = memory
a1.channels.c2.capacity = 10000
a1.channels.c2.transactionCapacity = 1000
a1.channels.c3.type = memory
a1.channels.c3.capacity = 10000
a1.channels.c3.transactionCapacity = 1000

a1.sinks.k1.type = org.apache.flume.sink.kafka.KafkaSink
a1.sinks.k1.kafka.bootstrap.servers = master:9092,slave1:9092,slave2:9092
a1.sinks.k1.kafka.topic = ChangeRecord
a1.sinks.k1.kafka.flumeBatchSize = 100
a1.sinks.k1.kafka.producer.acks = 1
a1.sinks.k1.channel = c1

a1.sinks.k2.type = org.apache.flume.sink.kafka.KafkaSink
a1.sinks.k2.kafka.bootstrap.servers = master:9092,slave1:9092,slave2:9092
a1.sinks.k2.kafka.topic = ProduceRecord
a1.sinks.k2.kafka.flumeBatchSize = 100
a1.sinks.k2.kafka.producer.acks = 1
a1.sinks.k2.channel = c2

a1.sinks.k3.type = org.apache.flume.sink.kafka.KafkaSink
a1.sinks.k3.kafka.bootstrap.servers = master:9092,slave1:9092,slave2:9092
a1.sinks.k3.kafka.topic = EnvironmentData
a1.sinks.k3.kafka.flumeBatchSize = 100
a1.sinks.k3.kafka.producer.acks = 1
a1.sinks.k3.channel = c3
```



**`flume-kafka-hdfs.conf`**

```properties
# 示例：一个 Flume 配置同时消费三个 Kafka 主题并把原始数据备份到 HDFS /user/test/flumebackup 下
# 启动：flume-ng agent -n a1 -c $FLUME_HOME/conf -f $FLUME_HOME/conf/examples/flume-kafka-hdfs.conf -Dflume.root.logger=INFO,console
a1.sources = s1 s2 s3
a1.channels = c1 c2 c3
a1.sinks = h1 h2 h3

a1.sources.s1.type = org.apache.flume.source.kafka.KafkaSource
a1.sources.s1.batchSize = 100
a1.sources.s1.kafka.bootstrap.servers = master:9092,slave1:9092,slave2:9092
a1.sources.s1.kafka.topics = ChangeRecord
a1.sources.s1.kafka.consumer.group.id = flume-hdfs-change
a1.sources.s1.channels = c1

a1.sources.s2.type = org.apache.flume.source.kafka.KafkaSource
a1.sources.s2.batchSize = 100
a1.sources.s2.kafka.bootstrap.servers = master:9092,slave1:9092,slave2:9092
a1.sources.s2.kafka.topics = ProduceRecord
a1.sources.s2.kafka.consumer.group.id = flume-hdfs-produce
a1.sources.s2.channels = c2

a1.sources.s3.type = org.apache.flume.source.kafka.KafkaSource
a1.sources.s3.batchSize = 100
a1.sources.s3.kafka.bootstrap.servers = master:9092,slave1:9092,slave2:9092
a1.sources.s3.kafka.topics = EnvironmentData
a1.sources.s3.kafka.consumer.group.id = flume-hdfs-env
a1.sources.s3.channels = c3

a1.channels.c1.type = memory
a1.channels.c1.capacity = 10000
a1.channels.c1.transactionCapacity = 1000
a1.channels.c2.type = memory
a1.channels.c2.capacity = 10000
a1.channels.c2.transactionCapacity = 1000
a1.channels.c3.type = memory
a1.channels.c3.capacity = 10000
a1.channels.c3.transactionCapacity = 1000

a1.sinks.h1.type = hdfs
a1.sinks.h1.channel = c1
a1.sinks.h1.hdfs.path = hdfs://master:9000/user/test/flumebackup/ChangeRecord/%Y%m%d
a1.sinks.h1.hdfs.filePrefix = ChangeRecord-
a1.sinks.h1.hdfs.fileType = DataStream
a1.sinks.h1.hdfs.rollInterval = 60
a1.sinks.h1.hdfs.rollSize = 134217728
a1.sinks.h1.hdfs.rollCount = 0
a1.sinks.h1.hdfs.batchSize = 100
a1.sinks.h1.hdfs.useLocalTimeStamp = true

a1.sinks.h2.type = hdfs
a1.sinks.h2.channel = c2
a1.sinks.h2.hdfs.path = hdfs://master:9000/user/test/flumebackup/ProduceRecord/%Y%m%d
a1.sinks.h2.hdfs.filePrefix = ProduceRecord-
a1.sinks.h2.hdfs.fileType = DataStream
a1.sinks.h2.hdfs.rollInterval = 60
a1.sinks.h2.hdfs.rollSize = 134217728
a1.sinks.h2.hdfs.rollCount = 0
a1.sinks.h2.hdfs.batchSize = 100
a1.sinks.h2.hdfs.useLocalTimeStamp = true

a1.sinks.h3.type = hdfs
a1.sinks.h3.channel = c3
a1.sinks.h3.hdfs.path = hdfs://master:9000/user/test/flumebackup/EnvironmentData/%Y%m%d
a1.sinks.h3.hdfs.filePrefix = EnvironmentData-
a1.sinks.h3.hdfs.fileType = DataStream
a1.sinks.h3.hdfs.rollInterval = 60
a1.sinks.h3.hdfs.rollSize = 134217728
a1.sinks.h3.hdfs.rollCount = 0
a1.sinks.h3.hdfs.batchSize = 100
a1.sinks.h3.hdfs.useLocalTimeStamp = true
```

## 附录 E 验证脚本

**`scripts/verify.sh`**

```bash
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
```

## 附录 F 安装包、文件树与验证记录

### F.1 安装包清单（`packages/`，由 `scripts/download-packages.sh` 下载）

| 文件 | 用途 |
| --- | --- |
| `hadoop-3.1.3.tar.gz` | Hadoop 3.1.3 |
| `apache-zookeeper-3.5.7-bin.tar.gz` | ZooKeeper 3.5.7 |
| `apache-hive-3.1.2-bin.tar.gz` | Hive 3.1.2 |
| `apache-flume-1.9.0-bin.tar.gz` | Flume 1.9.0 |
| `kafka_2.12-2.4.1.tgz` | Kafka 2.4.1（Scala 2.12） |
| `spark-3.1.1-bin-hadoop3.2.tgz` | Spark 3.1.1 |
| `flink-1.14.0-bin-scala_2.12.tgz` | Flink 1.14.0 |
| `hbase-2.2.3-bin.tar.gz` | HBase 2.2.3 |
| `apache-dolphinscheduler-3.1.4-bin.tar.gz` | DolphinScheduler 3.1.4 |
| `apache-maven-3.8.8-bin.tar.gz` | Maven 3.8.8 |
| `jdk-8u202-linux-x64.tar.gz` | JDK 1.8（8u202） |
| `mysql-5.7.38-linux-glibc2.12-x86_64.tar.gz` | MySQL 5.7.38 |
| `redis-6.2.6.tar.gz` | Redis 6.2.6 源码 |
| `scala-2.12.15.tgz` | Scala 2.12.15 |
| `hudi-spark3.1-bundle_2.12-0.12.0.jar` | Hudi 0.12.0 Spark 3.1 bundle |
| `mysql-connector-java-5.1.49.jar` | Hive/Spark/Flink 的 JDBC 驱动 |
| `mysql-connector-java-8.0.28.jar` | DolphinScheduler 的 MySQL 驱动 |
| `clickhouse-common-static-21.9.4.35.tgz` / `clickhouse-server-21.9.4.35.tgz` / `clickhouse-client-21.9.4.35.tgz` | ClickHouse 21.9.4.35 |
| `azkaban-3.84.4-source.tar.gz` | Azkaban 3.84.4 官方源码包 |
| `gradle-4.6-all.zip` | 构建 Azkaban 用的 Gradle 4.6（华为云镜像） |
| `node-v8.10.0-linux-x64.tar.gz` | 构建 Azkaban Web 前端用的 Node.js 8.10.0（华为云镜像） |
| `azkaban-solo-server-3.84.4.tar.gz` | `scripts/build-azkaban.sh` 构建产物（35MB） |

### F.2 工程文件树

```
bigdata-oneclick-deploy/
├── GZ033大数据应用开发赛项规程（发布版）.pdf
├── deploy.sh
├── Dockerfile
├── docker-compose.yml
├── .env
├── .dockerignore
├── README.md
├── 楚怡杯大数据Docker环境部署文档.md      # 本文档
├── config/
│   ├── profile.d/bigdata.sh
│   ├── ssh/config
│   └── templates/
│       ├── hadoop/{core-site.xml,hdfs-site.xml,mapred-site.xml,yarn-site.xml,workers,hadoop-env.sh}
│       ├── zookeeper/{zoo.cfg,zookeeper-env.sh}
│       ├── hive/{hive-site.xml,hive-env.sh}
│       ├── hbase/{hbase-site.xml,hbase-env.sh,regionservers,backup-masters}
│       ├── spark/{spark-env.sh,spark-defaults.conf}
│       ├── flink/flink-conf.yaml
│       ├── kafka/server.properties
│       ├── redis/redis.conf
│       ├── mysql/my.cnf
│       ├── clickhouse/{config.xml,users.xml,client-config.xml}
│       ├── dolphinscheduler/{common.properties,dolphinscheduler_env.sh,application.yaml}
│       ├── azkaban/azkaban.properties
│       └── flume/{flume-kafka.conf,flume-kafka-hdfs.conf}
├── scripts/
│   ├── download-packages.sh
│   ├── build-azkaban.sh
│   ├── patch-azkaban.py
│   ├── azkaban-init.gradle
│   ├── verify.sh
│   ├── gen-doc.py     # 本文档生成脚本
│   └── container/{entrypoint.sh,bootstrap.sh,services.sh,lib.sh}
├── legacy/            # 旧版 Ubuntu 单机部署脚本归档（install_bigdata.sh、startup.sh、shutdown.sh、README.md）
├── packages/          # 安装包与构建产物缓存（3.3GB，git 忽略）
└── build/             # Azkaban 构建目录、日志（可删除，重建时生成，git 忽略）
```

### F.3 部署实例状态（2026-12-15）

- 镜像：`bigdata-node:3.0`（约 6.9GB），基础镜像 `bigdata/centos7:7.9.2009`，Azkaban 构建镜像 `bigdata/eclipse-temurin:8-jdk`
- 容器：
  - `bigdata-master`（172.30.0.10，healthy）
  - `bigdata-slave1`（172.30.0.11，healthy）
  - `bigdata-slave2`（172.30.0.12，healthy）
- 数据卷：`bigdata-master-data`、`bigdata-slave1-data`、`bigdata-slave2-data`
- 网络：`bigdata-net`（172.30.0.0/24）
- 验证：`./deploy.sh verify` → 通过 42，失败 0；Hudi quickstart（HDFS `hdfs://master:9000/tmp/hudi_trips_cow`）写入 10 条、查询 count=10 通过（测试数据随后已清理）；Kafka ChangeRecord 主题生产/消费成功。
- 一键部署全流程实测：下载安装包（3.3GB）→ 构建 Azkaban（Gradle 4.6）→ `docker build`（6.93GB）→ 三节点首次启动约 2.5 分钟 → 42 项验证通过。

### F.4 文档版本记录

| 版本 | 日期 | 说明 |
| --- | --- | --- |
| v1.0 | 2026-12-15 | 首次整理；三节点环境部署完成并通过 42 项验证；补充 Hudi quickstart 实测与适配说明 |


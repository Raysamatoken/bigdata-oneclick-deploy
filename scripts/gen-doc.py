#!/usr/bin/env python3
# 生成《楚怡杯大数据Docker环境部署文档.md》
import os

ROOT = os.path.dirname(os.path.abspath(__file__)) + "/.."
ROOT = os.path.abspath(ROOT)
OUT = os.path.join(ROOT, "楚怡杯大数据Docker环境部署文档.md")

def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read().rstrip("\n")

def code(rel, lang="bash", title=None):
    if title is None:
        title = rel
    return "**`%s`**\n\n```%s\n%s\n```\n" % (title, lang, read(rel))

parts = []
w = parts.append

w("# 楚怡杯·大数据应用开发赛项 Docker 一键部署文档\n")
w("> 依据《GZ033 大数据应用开发赛项规程（发布版）》整理  \n"
  "> 文档版本：v1.0 · 2026-12-15  \n"
  "> 仓库地址：<https://github.com/Raysamatoken/bigdata-oneclick-deploy>（本文档与脚本位于仓库根目录）\n")
w("---\n")
w("## 目录\n")
w("1. [文档说明](#1-文档说明)\n"
  "2. [赛项软件环境与组件清单](#2-赛项软件环境与组件清单)\n"
  "3. [部署架构](#3-部署架构)\n"
  "4. [快速部署](#4-快速部署)\n"
  "5. [集群启动流程与组件说明](#5-集群启动流程与组件说明)\n"
  "6. [日常使用与运维](#6-日常使用与运维)\n"
  "7. [适配说明与故障排查](#7-适配说明与故障排查)\n"
  "8. [脚本与文件清单](#8-脚本与文件清单)\n"
  "- [附录 A 一键部署脚本与镜像定义](#附录-a-一键部署脚本与镜像定义)\n"
  "- [附录 B 构建与下载脚本](#附录-b-构建与下载脚本)\n"
  "- [附录 C 容器内脚本与环境配置](#附录-c-容器内脚本与环境配置)\n"
  "- [附录 D 组件配置模板](#附录-d-组件配置模板)\n"
  "- [附录 E 验证脚本](#附录-e-验证脚本)\n"
  "- [附录 F 安装包、文件树与验证记录](#附录-f-安装包文件树与验证记录)\n")
w("---\n")

# ------------------------------------------------------------------ 1
w("""## 1. 文档说明

本文档把「楚怡杯大数据应用开发赛项」比赛规程要求的服务器端软件环境，整理成一套可在一台
Linux 宿主机上用 Docker 复现的三节点大数据集群的**部署说明 + 全部部署脚本**。

- 文档主体（第 1～8 章）：环境清单、架构、端口与账号、一键部署步骤、运维手册、适配与排障说明。
- 文档附录（附录 A～F）：一键部署脚本、镜像构建文件、容器内启动脚本、配置模板、验证脚本、
  安装包来源与验证记录的全文。
- 附录中的代码与工程目录中的同名文件保持一致；若后续修改脚本，请以工程目录中的源文件为准，
  修改要点见第 6.4 节。
- 仓库 `legacy/` 目录归档了早期的 Ubuntu 单机部署脚本，与本 Docker 三节点方案相互独立。\n- 本机实测环境：72 核 CPU / 121GB 内存、Docker 29.1.3、Docker Compose 2.40.3、Linux；
  三个节点容器 + 全部组件均已实际部署并验证通过（42 项自动化检查全部 PASS，另做了 Hudi quickstart 实测）。

**一键部署最短路径：**

```bash
cd bigdata-oneclick-deploy
./deploy.sh up
```

---
""")

# ------------------------------------------------------------------ 2
w("""## 2. 赛项软件环境与组件清单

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
""")

# ------------------------------------------------------------------ 3
w("""## 3. 部署架构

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
""")

# ------------------------------------------------------------------ 4
w("""## 4. 快速部署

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
""")

# ------------------------------------------------------------------ 5
w("""## 5. 集群启动流程与组件说明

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
""")

# ------------------------------------------------------------------ 6
w("""## 6. 日常使用与运维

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
runuser -u clickhouse -- /opt/module/clickhouse/bin/clickhouse-server \\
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
""")

# ------------------------------------------------------------------ 7
w("""## 7. 适配说明与故障排查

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
""")

# ------------------------------------------------------------------ 8
w("""## 8. 脚本与文件清单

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
""")

# ------------------------------------------------------------------ Appendix A
w("## 附录 A 一键部署脚本与镜像定义\n")
w(code("deploy.sh", "bash", "deploy.sh"))
w("\n")
w(code("Dockerfile", "dockerfile", "Dockerfile"))
w("\n")
w(code("docker-compose.yml", "yaml", "docker-compose.yml"))
w("\n")
w(code(".env", "ini", ".env"))
w("\n")
w(code(".dockerignore", "text", ".dockerignore"))

# ------------------------------------------------------------------ Appendix B
w("## 附录 B 构建与下载脚本\n")
w(code("scripts/download-packages.sh", "bash"))
w("\n")
w(code("scripts/build-azkaban.sh", "bash"))
w("\n")
w(code("scripts/patch-azkaban.py", "python"))
w("\n")
w(code("scripts/azkaban-init.gradle", "groovy"))

# ------------------------------------------------------------------ Appendix C
w("## 附录 C 容器内脚本与环境配置\n")
w(code("scripts/container/entrypoint.sh", "bash"))
w("\n")
w(code("scripts/container/lib.sh", "bash"))
w("\n")
w(code("scripts/container/bootstrap.sh", "bash"))
w("\n")
w(code("scripts/container/services.sh", "bash"))
w("\n")
w(code("config/profile.d/bigdata.sh", "bash"))
w("\n")
w(code("config/ssh/config", "sshconfig"))

# ------------------------------------------------------------------ Appendix D
w("## 附录 D 组件配置模板\n")
w("说明：以下模板位于工程目录 `config/templates/`，构建镜像时复制到容器 `/opt/bigdata-deploy/templates/`，"
  "容器首次启动由 `bootstrap.sh` 渲染到各组件安装目录的 `conf/`。\n")

w("### D.1 Hadoop\n")
for f in ["config/templates/hadoop/core-site.xml", "config/templates/hadoop/hdfs-site.xml",
          "config/templates/hadoop/mapred-site.xml", "config/templates/hadoop/yarn-site.xml",
          "config/templates/hadoop/workers", "config/templates/hadoop/hadoop-env.sh"]:
    lang = "xml" if f.endswith(".xml") else "bash"
    w(code(f, lang, os.path.basename(f)))

w("### D.2 ZooKeeper\n")
for f in ["config/templates/zookeeper/zoo.cfg", "config/templates/zookeeper/zookeeper-env.sh"]:
    lang = "properties" if f.endswith(".cfg") else "bash"
    w(code(f, lang, os.path.basename(f)))

w("### D.3 Hive\n")
for f in ["config/templates/hive/hive-site.xml", "config/templates/hive/hive-env.sh"]:
    lang = "xml" if f.endswith(".xml") else "bash"
    w(code(f, lang, os.path.basename(f)))

w("### D.4 HBase\n")
for f in ["config/templates/hbase/hbase-site.xml", "config/templates/hbase/hbase-env.sh",
          "config/templates/hbase/regionservers", "config/templates/hbase/backup-masters"]:
    lang = "xml" if f.endswith(".xml") else ("bash" if f.endswith(".sh") else "text")
    w(code(f, lang, os.path.basename(f)))

w("### D.5 Spark / Hudi\n")
for f in ["config/templates/spark/spark-env.sh", "config/templates/spark/spark-defaults.conf"]:
    lang = "bash" if f.endswith(".sh") else "properties"
    w(code(f, lang, os.path.basename(f)))

w("### D.6 Flink\n")
w(code("config/templates/flink/flink-conf.yaml", "yaml", "flink-conf.yaml"))

w("### D.7 Kafka\n")
w(code("config/templates/kafka/server.properties", "properties", "server.properties"))

w("### D.8 Redis\n")
w(code("config/templates/redis/redis.conf", "properties", "redis.conf"))

w("### D.9 MySQL\n")
w(code("config/templates/mysql/my.cnf", "ini", "my.cnf"))

w("### D.10 ClickHouse\n")
w("`config/templates/clickhouse/config.xml` 与 `users.xml` 来自 ClickHouse 21.9.4.35 官方 tgz 包，"
  "只做了下列定向修改（全文较长，工程目录中保存完整文件）：\n\n"
  "| 修改项 | 原始值 | 本环境值 |\n"
  "| --- | --- | --- |\n"
  "| 根节点下监听地址 | `<!-- <listen_host>0.0.0.0</listen_host> -->`（注释） | `<listen_host>0.0.0.0</listen_host>`（生效） |\n"
  "| `<tcp_port>` | `9000` | `9001` |\n"
  "| 数据路径 `<path>` / `<tmp_path>` / `<user_files_path>` / `<format_schema_path>` / access 目录 | `/var/lib/clickhouse/...` | `/data/clickhouse/data/...` |\n"
  "| 日志 `<log>` / `<errorlog>` | `/var/log/clickhouse-server/...` | `/data/clickhouse/logs/...` |\n"
  "| `http_port` | `8123` | 保持 `8123` |\n\n"
  "客户端配置文件 `config/templates/clickhouse/client-config.xml`（渲染到 `/etc/clickhouse-client/config.xml`），"
  "在 `<config>` 根下加入了 `<port>9001</port>`，其余为官方默认内容。\n")
w(code("config/templates/clickhouse/client-config.xml", "xml", "clickhouse/client-config.xml"))

w("### D.11 DolphinScheduler 3.1.4（standalone-server）\n")
w(code("config/templates/dolphinscheduler/dolphinscheduler_env.sh", "bash", "dolphinscheduler_env.sh"))
w("\n`config/templates/dolphinscheduler/common.properties` 在官方原始文件上修改了以下配置项"
  "（完整文件在工程 `config/templates/dolphinscheduler/common.properties`）：\n\n"
  "| 配置项 | 原始值 | 本环境值 |\n"
  "| --- | --- | --- |\n"
  "| `data.basedir.path` | `/tmp/dolphinscheduler` | `/data/dolphinscheduler` |\n"
  "| `resource.hdfs.fs.defaultFS` | `hdfs://mycluster:8020` | `hdfs://master:9000` |\n"
  "| `resource.hdfs.root.user` | `hdfs` | `root` |\n"
  "| `yarn.resourcemanager.ha.rm.ids` | `192.168.xx.xx,192.168.xx.xx` | 空 |\n"
  "| `yarn.application.status.address` | `http://ds1:%s/ws/v1/cluster/apps/%s` | `http://master:8088/ws/v1/cluster/apps/%s` |\n"
  "| `yarn.job.history.status.address` | `http://ds1:19888/ws/v1/history/mapreduce/jobs/%s` | `http://master:19888/ws/v1/history/mapreduce/jobs/%s` |\n"
  "| `sudo.enable` | `true` | `false` |\n\n"
  "`standalone-server/conf/application.yaml` 保持官方包默认值，不改动；数据源、时区、SQL 初始化、"
  "ZooKeeper 注册地址等通过上面的环境变量在启动时覆盖。\n")

w("### D.12 Azkaban 3.84.4（solo-server）\n")
w(code("config/templates/azkaban/azkaban.properties", "properties", "azkaban.properties"))

w("### D.13 Flume 示例配置\n")
w(code("config/templates/flume/flume-kafka.conf", "properties", "flume-kafka.conf"))
w("\n")
w(code("config/templates/flume/flume-kafka-hdfs.conf", "properties", "flume-kafka-hdfs.conf"))

# ------------------------------------------------------------------ Appendix E
w("## 附录 E 验证脚本\n")
w(code("scripts/verify.sh", "bash"))

# ------------------------------------------------------------------ Appendix F
w("""## 附录 F 安装包、文件树与验证记录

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
""")

doc = "\n".join(parts) + "\n"
with open(OUT, "w", encoding="utf-8") as f:
    f.write(doc)
print("written:", OUT)
print("chars:", len(doc), "lines:", doc.count("\n"))

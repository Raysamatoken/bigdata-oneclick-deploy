# BigData OneClick Deploy

一键部署 Hadoop 生态圈大数据环境的 Shell 脚本，适用于全新 Ubuntu 单节点（伪分布式模式）。

## 组件版本

| 组件 | 版本 | 说明 |
|------|------|------|
| JDK | Temurin 8 (Adoptium) | OpenJDK 8 长期支持版 |
| Hadoop | 3.1.3 | 伪分布式模式 |
| Hive | 3.1.2 | 元数据存储在 MySQL |
| HBase | 2.2.7 | 共用独立 ZooKeeper |
| ZooKeeper | 3.6.4 | 独立安装，供 HBase + Kafka 共用 |
| Kafka | 3.2.3 | 使用独立 ZooKeeper |
| Flink | 1.15.4 | Standalone 模式 |
| MySQL | 8.0 | APT 安装，存储 Hive 元数据 |

## 系统要求

- **操作系统**: Ubuntu 20.04 / 22.04 / 24.04 / 26.04 LTS
- **内存**: 建议 8GB 以上
- **磁盘**: 至少 10GB 可用空间
- **网络**: 需要访问 Apache Archive 和 Maven Central
- **权限**: Root 权限（sudo）

## 快速开始

### 1. 克隆仓库

```bash
git clone https://github.com/Raysamatoken/bigdata-oneclick-deploy.git
cd bigdata-oneclick-deploy
```

### 2. 运行安装脚本

```bash
sudo bash install_bigdata.sh
```

安装过程预计 30-60 分钟（取决于网络速度）。

### 3. 加载环境变量

```bash
source /etc/profile
```

### 4. 启动所有服务

```bash
sudo bash startup.sh
```

### 5. 验证安装

```bash
# 检查 HDFS
hdfs dfs -ls /

# 检查 Hive
hive -e "SHOW DATABASES;"

# 检查 HBase
hbase status 'simple'

# 检查 Kafka
kafka-topics.sh --bootstrap-server localhost:9092 --list

# 检查 Flink
flink list
```

## 脚本说明

| 脚本 | 功能 |
|------|------|
| `install_bigdata.sh` | 主安装脚本，一键部署所有组件 |
| `startup.sh` | 一键启动所有服务（按依赖顺序） |
| `shutdown.sh` | 一键停止所有服务（反向顺序） |

## Web UI 地址

| 服务 | 地址 | 端口 |
|------|------|------|
| HDFS NameNode | http://localhost:9870 | 9870 |
| YARN ResourceManager | http://localhost:8088 | 8088 |
| HBase Master | http://localhost:16010 | 16010 |
| Flink Dashboard | http://localhost:8081 | 8081 |
| HiveServer2 | jdbc:hive2://localhost:10000 | 10000 |
| Hive Metastore | thrift://localhost:9083 | 9083 |
| Kafka Broker | PLAINTEXT://localhost:9092 | 9092 |
| ZooKeeper | localhost:2181 | 2181 |
| MySQL | localhost:3306 | 3306 |

## 安装目录结构

```
/opt/bigdata/
├── hadoop-3.1.3/                    # Hadoop 安装目录
├── apache-hive-3.1.2-bin/           # Hive 安装目录
├── hbase-2.2.7/                     # HBase 安装目录
├── apache-zookeeper-3.6.4-bin/      # ZooKeeper 安装目录
├── kafka_2.12-3.2.3/                # Kafka 安装目录
├── flink-1.15.4/                    # Flink 安装目录
├── hadoop-data/                     # Hadoop 数据目录
│   ├── namenode/
│   ├── datanode/
│   └── tmp/
├── zookeeper-data/                  # ZooKeeper 数据目录
├── kafka-logs/                      # Kafka 日志目录
├── mysql-data/                      # MySQL 数据目录
└── packages/                        # 安装包存放目录
```

## 脚本设计特点

### 幂等性设计
- 所有操作支持重复执行
- 下载前检查文件是否已存在
- 解压前检查目录是否已存在
- 格式化 HDFS 前检查是否已格式化
- 初始化 Hive Schema 前检查是否已初始化

### 错误处理
- 使用 `set -euo pipefail` 遇错即停
- 关键步骤检查返回值
- 详细的错误日志输出

### 配置管理
- 使用 `cat <<EOF` 重写生成配置文件
- 不使用 `sed -i` 追加式修改
- 确保配置文件干净无冗余

### 日志规范
- 所有操作带时间戳日志
- 日志文件: `/var/log/bigdata_install.log`

## 默认密码

| 服务 | 用户名 | 密码 |
|------|--------|------|
| MySQL Root | root | Root@123456 |
| MySQL Hive | hive | Hive@123456 |

**建议**: 安装完成后修改默认密码。

## 常见问题

### Q: 下载速度很慢怎么办？
A: 脚本从 Apache Archive 下载安装包，如果网络较慢，可以手动下载安装包放到 `/opt/bigdata/packages/` 目录，然后重新运行脚本。

### Q: 如何重新安装某个组件？
A: 脚本支持幂等性，直接重新运行 `install_bigdata.sh` 即可，已完成的步骤会自动跳过。

### Q: 如何卸载？
A: 停止所有服务后，删除 `/opt/bigdata` 目录和 `/etc/profile` 中的环境变量即可。

```bash
sudo bash shutdown.sh
sudo rm -rf /opt/bigdata
# 编辑 /etc/profile 删除 BigData Environment 部分
```

## 许可证

MIT License

## 贡献

欢迎提交 Issue 和 Pull Request。

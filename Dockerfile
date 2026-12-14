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

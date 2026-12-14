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

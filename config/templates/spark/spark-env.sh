export JAVA_HOME=/opt/module/jdk1.8.0_202
export HADOOP_HOME=/opt/module/hadoop-3.1.3
export HADOOP_CONF_DIR=/opt/module/hadoop-3.1.3/etc/hadoop
export YARN_CONF_DIR=/opt/module/hadoop-3.1.3/etc/hadoop
export SPARK_LOG_DIR=/data/logs/spark
export SPARK_PID_DIR=/data/run/spark
export SPARK_LOCAL_IP=@NODE_IP@
export SPARK_HISTORY_OPTS="-Dspark.history.ui.port=18080 -Dspark.history.fs.logDirectory=hdfs://master:9000/spark-logs"

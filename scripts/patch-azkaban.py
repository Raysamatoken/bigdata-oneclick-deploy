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

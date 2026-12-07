#!/usr/bin/env python3
"""把 Flutter 生成的 Android 脚手架对齐「漫库」的双版本构建要求。

幂等：无论 android/ 是 CI 刚用 flutter create 生成的，还是仓库里已提交的，
每次构建前跑一遍即可。

修正项：
  * defaultConfig applicationId / namespace = com.bilibilicsg.manku（full 版）
  * android 块加 flavorDimensions "edition" + productFlavors full / reader
      - full:   applicationId com.bilibilicsg.manku；        resValue app_name 漫库
      - reader: applicationId com.bilibilicsg.manku.reader； resValue app_name 漫库阅读器
  * AndroidManifest 的 android:label = @string/app_name（文案由 resValue 按 flavor 生成）
  * main manifest 含 INTERNET 权限（release 构建不会合并 debug manifest）
  * minSdk = 23（兼容 Groovy 与 Kotlin DSL 两种模板写法）

用法：python3 scripts/patch_android.py app/android
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

APP_ID = "com.bilibilicsg.manku"
READER_APP_ID = "com.bilibilicsg.manku.reader"
LABEL_FULL = "漫库"
LABEL_READER = "漫库阅读器"
MANIFEST_LABEL = "@string/app_name"
MIN_SDK = 23

# 插在 android { } 里、buildTypes 之前。Groovy DSL（flutter create 3.27 的默认模板）。
FLAVORS_GROOVY = """
    // 双版本：full = 漫库（内置源），reader = 漫库阅读器（纯阅读器，构建加 --dart-define=PURE_READER=true）
    flavorDimensions "edition"
    productFlavors {
        full {
            dimension "edition"
            applicationId "%s"
            resValue "string", "app_name", "%s"
        }
        reader {
            dimension "edition"
            applicationId "%s"
            resValue "string", "app_name", "%s"
        }
    }
""" % (APP_ID, LABEL_FULL, READER_APP_ID, LABEL_READER)

# Kotlin DSL 模板（flutter create 未来默认切换时的兜底）。
FLAVORS_KTS = """
    // 双版本：full = 漫库（内置源），reader = 漫库阅读器（纯阅读器，构建加 --dart-define=PURE_READER=true）
    flavorDimensions += "edition"
    productFlavors {
        create("full") {
            dimension = "edition"
            applicationId = "%s"
            resValue("string", "app_name", "%s")
        }
        create("reader") {
            dimension = "edition"
            applicationId = "%s"
            resValue("string", "app_name", "%s")
        }
    }
""" % (APP_ID, LABEL_FULL, READER_APP_ID, LABEL_READER)


def _update(path: Path, text: str, original: str, label: str) -> None:
    if text != original:
        path.write_text(text, encoding="utf-8")
        print(f"[patch] 已更新 {label}: {path}")
    else:
        print(f"[patch] 无需改动 {label}: {path}")


def patch_gradle(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    original = text
    kts = path.suffix == ".kts"

    # defaultConfig 的 applicationId / namespace 归一到 full 版；只改第一次出现，
    # 不要碰 productFlavors 里已经写好的 reader id。
    for key in ("applicationId", "namespace"):
        text, n = re.subn(
            rf'({key}\s*=?\s*")[^"]*(")',
            rf"\g<1>{APP_ID}\g<2>",
            text,
            count=1,
        )
        if n == 0:
            raise SystemExit(f"[patch] {path}: 找不到 {key} 可改写")

    # minSdk：Groovy `minSdkVersion flutter.minSdkVersion` / KTS `minSdk = flutter.minSdkVersion`
    new_text, n = re.subn(
        r"minSdk(?:Version)?\s*=?\s*flutter\.minSdkVersion",
        f"minSdk = {MIN_SDK}",
        text,
    )
    if n == 0:
        new_text, n = re.subn(
            r"minSdk(?:Version)?\s*=?\s*\d+",
            f"minSdk = {MIN_SDK}",
            text,
        )
    if n == 0:
        # 兜底：插到 defaultConfig 里
        new_text, n = re.subn(
            r"(defaultConfig\s*\{)",
            rf"\g<1>\n        minSdk = {MIN_SDK}",
            text,
            count=1,
        )
    text = new_text
    if n == 0:
        raise SystemExit(f"[patch] {path}: 找不到 minSdk 可改写")

    # 双 flavor：CI 里 flutter create 出来的模板没有，仓库里提交的已有；按内容判断。
    if "productFlavors" in text:
        if READER_APP_ID not in text or LABEL_READER not in text:
            raise SystemExit(
                f"[patch] {path}: 已有 productFlavors 但不含 reader flavor，"
                "为避免破坏手写配置，需要人工处理"
            )
        print(f"[patch] flavor 已存在，跳过注入: {path}")
    else:
        block = FLAVORS_KTS if kts else FLAVORS_GROOVY
        text, n = re.subn(
            r"(\n\s*buildTypes\s*\{)",
            block + r"\g<1>",
            text,
            count=1,
        )
        if n == 0:
            raise SystemExit(f"[patch] {path}: 找不到 buildTypes 块，无法插入 flavors")

    _update(path, text, original, "build.gradle")


def patch_manifest(path: Path) -> None:
    text = path.read_text(encoding="utf-8")
    new_text, n = re.subn(
        r'android:label="[^"]*"', f'android:label="{MANIFEST_LABEL}"', text, count=1
    )
    if n == 0:
        raise SystemExit(f"[patch] {path}: 找不到 android:label")

    # release 构建不含 debug/profile manifest，联网权限必须写进 main manifest
    if "android.permission.INTERNET" not in new_text:
        new_text = re.sub(
            r"(<manifest[^>]*>)",
            r'\g<1>\n    <uses-permission android:name="android.permission.INTERNET"/>',
            new_text,
            count=1,
        )

    _update(path, new_text, text, "AndroidManifest.xml")


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    android = Path(sys.argv[1]).resolve()
    if not android.is_dir():
        raise SystemExit(f"[patch] android 目录不存在：{android}")

    gradle_files = [
        p
        for p in (android / "app" / "build.gradle", android / "app" / "build.gradle.kts")
        if p.is_file()
    ]
    if not gradle_files:
        raise SystemExit(f"[patch] {android}/app 下没有 build.gradle(.kts)")

    for p in gradle_files:
        patch_gradle(p)

    manifest = android / "app" / "src" / "main" / "AndroidManifest.xml"
    if not manifest.is_file():
        raise SystemExit(f"[patch] manifest 不存在：{manifest}")
    patch_manifest(manifest)

    # 最终校验，防止改漏
    gradle_text = "\n".join(p.read_text(encoding="utf-8") for p in gradle_files)
    manifest_text = manifest.read_text(encoding="utf-8")
    problems = []
    if f'applicationId = "{APP_ID}"' not in gradle_text and f'applicationId "{APP_ID}"' not in gradle_text:
        problems.append(f"full applicationId != {APP_ID}")
    if READER_APP_ID not in gradle_text:
        problems.append(f"reader applicationId 缺失（{READER_APP_ID}）")
    if "productFlavors" not in gradle_text or "flavorDimensions" not in gradle_text:
        problems.append("缺 flavorDimensions / productFlavors")
    if f'"app_name", "{LABEL_FULL}"' not in gradle_text:
        problems.append(f'full flavor 缺 resValue app_name="{LABEL_FULL}"')
    if f'"app_name", "{LABEL_READER}"' not in gradle_text:
        problems.append(f'reader flavor 缺 resValue app_name="{LABEL_READER}"')
    if re.search(r"minSdk(?:Version)?\s*=?\s*(?:flutter\.minSdkVersion|\d+)", gradle_text) and not re.search(
        rf"minSdk(?:Version)?\s*=?\s*{MIN_SDK}\b", gradle_text
    ):
        problems.append(f"minSdk != {MIN_SDK}")
    if f'android:label="{MANIFEST_LABEL}"' not in manifest_text:
        problems.append(f'android:label != "{MANIFEST_LABEL}"')
    if "android.permission.INTERNET" not in manifest_text:
        problems.append("main manifest 缺 INTERNET 权限")
    if problems:
        raise SystemExit("[patch] 校验失败：" + "；".join(problems))

    print(
        "[patch] OK: full=%s / reader=%s, label=%s, minSdk=%d"
        % (APP_ID, READER_APP_ID, MANIFEST_LABEL, MIN_SDK)
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

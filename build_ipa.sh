#!/usr/bin/env bash
#
# 小哈锂电扫描 —— IPA 打包脚本（需在 macOS + Xcode 上运行）
#
# 用法：
#   1) 本地真机签名（免费个人 Apple ID，7 天有效）：
#        ./build_ipa.sh
#      说明：先在 Xcode 里打开工程，Signing & Capabilities 里勾选
#            "Automatically manage signing" 并选择你的 Team，
#            再把 ExportOptions.plist 里的 teamID 改成你的 Team ID。
#
#   2) 无签名 IPA（下载后用爱思助手 / Sideloadly / AltStore 自行签名安装）：
#        ./build_ipa.sh unsigned
#
set -euo pipefail
cd "$(dirname "$0")"

PROJECT="XiaohaBatteryScanner.xcodeproj"
SCHEME="XiaohaBatteryScanner"
CONFIG="Release"
DERIVED="build"
MODE="${1:-signed}"

mkdir -p "$DERIVED"

if [ "$MODE" = "unsigned" ]; then
    echo "==> 构建未签名 IPA …"
    xcodebuild \
        -project "$PROJECT" \
        -scheme "$SCHEME" \
        -configuration "$CONFIG" \
        -derivedDataPath "$DERIVED" \
        -destination 'generic/platform=iOS' \
        CODE_SIGNING_ALLOWED=NO \
        CODE_SIGNING_REQUIRED=NO \
        CODE_SIGN_IDENTITY="" \
        build

    APP="$DERIVED/Build/Products/$CONFIG-iphoneos/XiaohaBatteryScanner.app"
    if [ ! -d "$APP" ]; then
        echo "错误：未找到 $APP" >&2
        exit 1
    fi

    rm -rf "$DERIVED/Payload"
    mkdir -p "$DERIVED/Payload"
    cp -R "$APP" "$DERIVED/Payload/"
    (cd "$DERIVED" && zip -r -y "XiaohaBatteryScanner-unsigned.ipa" "Payload")
    echo ""
    echo "完成：$DERIVED/XiaohaBatteryScanner-unsigned.ipa"
    echo "请用爱思助手 / Sideloadly / AltStore 用你自己的 Apple ID 签名后安装。"
else
    echo "==> 归档并导出已签名 IPA …"
    xcodebuild \
        -project "$PROJECT" \
        -scheme "$SCHEME" \
        -configuration "$CONFIG" \
        -archivePath "$DERIVED/XiaohaBatteryScanner.xcarchive" \
        archive

    xcodebuild \
        -exportArchive \
        -archivePath "$DERIVED/XiaohaBatteryScanner.xcarchive" \
        -exportOptionsPlist ExportOptions.plist \
        -exportPath "$DERIVED/export"

    echo ""
    echo "完成：$DERIVED/export/XiaohaBatteryScanner.ipa"
fi

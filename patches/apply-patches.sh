#!/bin/bash
# 补丁应用脚本

set -e

echo "开始应用补丁..."

# 检查是否在正确的目录
if [ ! -d "scripts" ]; then
    echo "错误: 请在仓库根目录运行此脚本"
    exit 1
fi

# 创建备份目录
BACKUP_DIR="backups/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"

# 应用所有补丁文件
PATCH_COUNT=0
PATCH_DIR="patches"

if [ -d "$PATCH_DIR" ]; then
    # 按数字顺序排序补丁文件
    for patch_file in $(ls "$PATCH_DIR"/*.patch 2>/dev/null | sort -V); do
        if [ -f "$patch_file" ]; then
            PATCH_NAME=$(basename "$patch_file")
            echo "应用补丁: $PATCH_NAME"
            
            # 备份原始文件
            TARGET_FILE=$(head -n 10 "$patch_file" | grep -E "^--- " | head -1 | cut -d' ' -f2 | sed 's/^a\///')
            if [ -n "$TARGET_FILE" ] && [ -f "$TARGET_FILE" ]; then
                cp "$TARGET_FILE" "$BACKUP_DIR/$(basename $TARGET_FILE).bak"
            fi
            
            # 应用补丁
            if patch -p1 --forward --dry-run < "$patch_file" 2>&1 | grep -q "Skipping patch"; then
                echo "  补丁已应用或不需要应用"
            elif patch -p1 --forward --dry-run < "$patch_file" 2>&1 | grep -q "FAILED"; then
                echo "  警告: 补丁可能无法应用，尝试强制模式"
                patch -p1 --forward --force < "$patch_file" || echo "  强制应用可能有问题"
            else
                patch -p1 --forward < "$patch_file"
                echo "  补丁应用成功"
                PATCH_COUNT=$((PATCH_COUNT + 1))
            fi
        fi
    done
else
    echo "未找到补丁目录: $PATCH_DIR"
fi

echo "总共应用了 $PATCH_COUNT 个补丁"
echo "原始文件备份在: $BACKUP_DIR"
[file name]: apply-patches-simple.sh
[file content begin]
#!/bin/bash
# 简化的补丁应用脚本

set -e

echo "=== 应用补丁 ==="

# 检查是否在正确的目录
if [ ! -d "scripts" ]; then
    echo "错误: 请在仓库根目录运行此脚本"
    exit 1
fi

# 安装补丁工具
if ! command -v patch &> /dev/null; then
    echo "安装补丁工具..."
    sudo apt-get update && sudo apt-get install -y patch || {
        echo "无法安装补丁工具"
        exit 1
    }
fi

# 备份目录
BACKUP_DIR="backups/$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"

# 备份原始文件
echo "备份原始文件..."
cp -f scripts/*.sh "$BACKUP_DIR/" 2>/dev/null || true
cp -f .github/workflows/*.yml "$BACKUP_DIR/" 2>/dev/null || true

PATCH_COUNT=0

if [ -d "patches" ]; then
    # 按数字顺序应用补丁
    for patch_file in $(ls patches/*.patch 2>/dev/null | sort -V); do
        if [ -f "$patch_file" ]; then
            PATCH_NAME=$(basename "$patch_file")
            echo ""
            echo "应用补丁: $PATCH_NAME"
            
            # 尝试应用补丁
            if patch -p1 --forward < "$patch_file" ; then
                echo "  ✓ 应用成功"
                PATCH_COUNT=$((PATCH_COUNT + 1))
            else
                echo "  ✗ 应用失败（可能已应用或不适用）"
            fi
        fi
    done
else
    echo "未找到补丁目录"
fi

echo ""
echo "=== 补丁应用完成 ==="
echo "成功应用: $PATCH_COUNT 个补丁"
echo "原始文件备份在: $BACKUP_DIR"

# 验证脚本语法
echo ""
echo "=== 验证脚本语法 ==="
for script in scripts/*.sh; do
    if [ -f "$script" ]; then
        if bash -n "$script"; then
            echo "  ✓ $(basename "$script"): 语法正确"
        else
            echo "  ✗ $(basename "$script"): 语法错误"
        fi
    fi
done
[file content end]
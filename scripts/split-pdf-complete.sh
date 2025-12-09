[file name]: split-pdf-complete.sh
[file content begin]
#!/bin/bash

# PDF分割脚本
set -e

PDF_FILE="$1"
MAX_PAGES="${2:-10}"

if [ ! -f "$PDF_FILE" ]; then
    echo "错误: PDF文件未找到: $PDF_FILE"
    exit 1
fi

WORKSPACE="${GITHUB_WORKSPACE}"
OUTPUT_DIR="${WORKSPACE}/output"

echo "PDF分割配置:"
echo "  输入文件: $(basename "$PDF_FILE")"
echo "  分割阈值: $MAX_PAGES 页 (0=不分割)"
echo "  输出目录: $OUTPUT_DIR"

# 如果最大页数为0，则不分割
if [ "$MAX_PAGES" -eq 0 ]; then
    echo "分割页数设置为0，跳过分割。"
    exit 0
fi

# 验证分割页数
if ! [[ "$MAX_PAGES" =~ ^[0-9]+$ ]]; then
    echo "错误: 无效的分割页数: $MAX_PAGES，使用默认值10"
    MAX_PAGES=10
fi

if [ "$MAX_PAGES" -lt 1 ]; then
    echo "错误: 分割页数不能小于1，使用默认值10"
    MAX_PAGES=10
fi

echo "开始分割PDF..."

# 使用Python进行分割
cat > /tmp/split_pdf.py << 'EOF'
import sys
import os
from PyPDF2 import PdfReader, PdfWriter

def split_pdf(input_path, output_dir, max_pages=10):
    """分割PDF文件"""
    
    # 读取PDF
    try:
        reader = PdfReader(input_path)
        total_pages = len(reader.pages)
        
        print(f"PDF信息:")
        print(f"  文件: {os.path.basename(input_path)}")
        print(f"  总页数: {total_pages} 页")
        print(f"  分割阈值: {max_pages} 页/文件")
        
        # 检查是否需要分割
        if total_pages <= max_pages:
            print(f"  ✓ 不需要分割（页数未超过阈值）")
            return False
        
        # 计算分割份数
        num_parts = (total_pages + max_pages - 1) // max_pages
        print(f"  将分割为: {num_parts} 个文件")
        
        # 获取基础文件名
        base_name = os.path.splitext(os.path.basename(input_path))[0]
        
        # 分割PDF
        created_files = []
        for part in range(num_parts):
            start_page = part * max_pages
            end_page = min((part + 1) * max_pages, total_pages)
            
            writer = PdfWriter()
            
            # 添加页面
            for page_num in range(start_page, end_page):
                writer.add_page(reader.pages[page_num])
            
            # 生成文件名
            part_num = part + 1
            output_filename = f"{base_name}_part{part_num:02d}.pdf"
            output_path = os.path.join(output_dir, output_filename)
            
            # 写入文件
            with open(output_path, 'wb') as output_file:
                writer.write(output_file)
            
            created_files.append(output_filename)
            
            # 显示进度
            print(f"  ✓ 创建: {output_filename} (第 {start_page+1}-{end_page} 页)")
            
            # 每处理5个文件显示一次进度
            if (part + 1) % 5 == 0:
                print(f"    进度: {part + 1}/{num_parts}")
        
        # 删除原始文件（分割完成后）
        os.remove(input_path)
        print(f"  ✓ 删除原始文件: {os.path.basename(input_path)}")
        
        print(f"分割完成! 共创建 {len(created_files)} 个文件:")
        for f in created_files:
            print(f"    - {f}")
        
        return True
        
    except Exception as e:
        print(f"分割PDF时出错: {e}")
        return False

def main():
    if len(sys.argv) != 4:
        print("用法: python split_pdf.py <input.pdf> <max_pages> <output_dir>")
        print("示例: python split_pdf.py document.pdf 10 ./output")
        sys.exit(1)
    
    input_pdf = sys.argv[1]
    max_pages = int(sys.argv[2])
    output_dir = sys.argv[3]
    
    # 检查输出目录
    if not os.path.exists(output_dir):
        print(f"创建输出目录: {output_dir}")
        os.makedirs(output_dir, exist_ok=True)
    
    success = split_pdf(input_pdf, output_dir, max_pages)
    
    if success:
        sys.exit(0)
    else:
        sys.exit(1)

if __name__ == "__main__":
    main()
EOF

# 运行Python分割脚本
python3 /tmp/split_pdf.py "$PDF_FILE" "$MAX_PAGES" "$OUTPUT_DIR"

if [ $? -eq 0 ]; then
    echo "✓ PDF分割完成!"
    
    # 显示分割后的文件
    echo "分割后的文件:"
    ls -lh "$OUTPUT_DIR"/$(basename "$PDF_FILE" .pdf)_*.pdf 2>/dev/null || echo "  无分割文件（可能分割失败）"
else
    echo "✗ PDF分割失败或不需要分割"
    exit 1
fi
[file content end]
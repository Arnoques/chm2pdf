#!/bin/bash

# PDF分割脚本
set -e

PDF_FILE="$1"
MAX_PAGES=10

if [ ! -f "$PDF_FILE" ]; then
    echo "Error: PDF file not found: $PDF_FILE"
    exit 1
fi

WORKSPACE="${GITHUB_WORKSPACE}"
OUTPUT_DIR="${WORKSPACE}/output"

# 使用Python进行分割（更可靠）
cat > /tmp/split_pdf.py << 'EOF'
import sys
import os
from PyPDF2 import PdfReader, PdfWriter

def split_pdf(input_path, output_dir, max_pages=10):
    """分割PDF文件"""
    
    reader = PdfReader(input_path)
    total_pages = len(reader.pages)
    
    if total_pages <= max_pages:
        print(f"PDF has {total_pages} pages, no splitting needed")
        return False
    
    # 获取基础文件名
    base_name = os.path.splitext(os.path.basename(input_path))[0]
    
    # 计算需要分成几部分
    num_parts = (total_pages + max_pages - 1) // max_pages
    
    for part in range(num_parts):
        start_page = part * max_pages
        end_page = min((part + 1) * max_pages, total_pages)
        
        writer = PdfWriter()
        
        for page_num in range(start_page, end_page):
            writer.add_page(reader.pages[page_num])
        
        part_num = part + 1
        output_filename = f"{base_name}_{part_num:02d}.pdf"
        output_path = os.path.join(output_dir, output_filename)
        
        with open(output_path, 'wb') as output_file:
            writer.write(output_file)
        
        print(f"Created: {output_filename} (pages {start_page+1}-{end_page})")
    
    # 删除原始文件
    os.remove(input_path)
    print(f"Removed original file: {os.path.basename(input_path)}")
    
    return True

if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("Usage: python split_pdf.py <input.pdf> <max_pages>")
        sys.exit(1)
    
    input_pdf = sys.argv[1]
    max_pages = int(sys.argv[2])
    output_dir = os.path.dirname(input_pdf)
    
    split_pdf(input_pdf, output_dir, max_pages)
EOF

# 运行Python分割脚本
python3 /tmp/split_pdf.py "$PDF_FILE" "$MAX_PAGES"

if [ $? -eq 0 ]; then
    echo "PDF splitting completed!"
else
    echo "PDF splitting failed or not needed"
fi
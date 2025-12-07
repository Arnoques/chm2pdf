#!/bin/bash

# CHM转PDF脚本（支持大文件）
set -e

# 参数：CHM文件路径
CHM_FILE="$1"
CHM_FILE_SIZE=$(stat -c%s "$CHM_FILE" 2>/dev/null || stat -f%z "$CHM_FILE")

echo "=============================================="
echo "Processing: $(basename "$CHM_FILE")"
echo "File size: $((CHM_FILE_SIZE / 1024 / 1024)) MB"

# 环境变量
WORKSPACE="${GITHUB_WORKSPACE}"
INPUT_DIR="${WORKSPACE}/input"
OUTPUT_DIR="${WORKSPACE}/output"
TEMP_DIR="${WORKSPACE}/temp"
MAX_FILE_SIZE_MB=50  # 警告阈值

# 创建临时工作目录
JOB_ID=$(date +%s%N | md5sum | cut -c1-8)
WORK_DIR="${TEMP_DIR}/work_${JOB_ID}"
mkdir -p "${WORK_DIR}"
mkdir -p "${OUTPUT_DIR}"

# 生成输出文件名（不含路径和扩展名）
BASE_NAME=$(basename "$CHM_FILE" .chm)
PDF_OUTPUT="${OUTPUT_DIR}/${BASE_NAME}.pdf"

# 检查文件大小
if [ "$CHM_FILE_SIZE" -gt $((MAX_FILE_SIZE_MB * 1024 * 1024)) ]; then
    echo "Warning: Large CHM file detected (over ${MAX_FILE_SIZE_MB}MB)"
    echo "Using optimized conversion method..."
fi

# 方法1：尝试使用chm2pdf（适用于小文件）
convert_chm2pdf() {
    echo "Method 1: Using chm2pdf..."
    if command -v chm2pdf &> /dev/null; then
        chm2pdf --output "${PDF_OUTPUT}" "$CHM_FILE" && return 0
    fi
    return 1
}

# 方法2：使用7z解压后通过wkhtmltopdf转换（推荐用于大文件）
convert_via_html() {
    echo "Method 2: Extracting CHM and converting HTML to PDF..."
    
    # 解压CHM文件
    echo "Extracting CHM file..."
    7z x "$CHM_FILE" -o"${WORK_DIR}/extracted" -y > /dev/null 2>&1
    
    # 查找主HTML文件（通常是index.html或default.html）
    MAIN_HTML=""
    for html_file in "${WORK_DIR}/extracted"/*.html "${WORK_DIR}/extracted"/*.htm; do
        if [[ -f "$html_file" ]]; then
            filename=$(basename "$html_file")
            if [[ "$filename" =~ ^(index|default|start|main|content)\.(html|htm)$ ]]; then
                MAIN_HTML="$html_file"
                break
            fi
        fi
    done
    
    # 如果没有找到特定名称的文件，找第一个HTML文件
    if [ -z "$MAIN_HTML" ]; then
        for html_file in "${WORK_DIR}/extracted"/*.html "${WORK_DIR}/extracted"/*.htm; do
            if [[ -f "$html_file" ]]; then
                MAIN_HTML="$html_file"
                break
            fi
        done
    fi
    
    if [ -n "$MAIN_HTML" ]; then
        echo "Main HTML found: $(basename "$MAIN_HTML")"
        
        # 生成目录页面
        create_toc "${WORK_DIR}/extracted" "${WORK_DIR}/toc.html"
        
        # 使用wkhtmltopdf转换（优化大文件处理）
        echo "Converting HTML to PDF..."
        wkhtmltopdf \
            --enable-local-file-access \
            --page-size A4 \
            --margin-top 15mm \
            --margin-bottom 15mm \
            --margin-left 10mm \
            --margin-right 10mm \
            --encoding UTF-8 \
            --quiet \
            "${WORK_DIR}/toc.html" \
            "${PDF_OUTPUT}"
        
        return 0
    else
        echo "No HTML files found in extracted CHM"
        return 1
    fi
}

# 方法3：使用Python脚本转换
convert_via_python() {
    echo "Method 3: Using Python for conversion..."
    
    # 创建Python转换脚本
    cat > "${WORK_DIR}/convert.py" << 'EOF'
import os
import sys
import subprocess
import tempfile
from pathlib import Path

def convert_chm_to_pdf(chm_path, pdf_path):
    """使用多种方法尝试转换CHM到PDF"""
    
    # 方法1: 使用ebook-convert (Calibre)
    try:
        print("Trying ebook-convert...")
        subprocess.run(['ebook-convert', chm_path, pdf_path], 
                      check=True, capture_output=True)
        if os.path.exists(pdf_path) and os.path.getsize(pdf_path) > 0:
            return True
    except:
        pass
    
    # 方法2: 使用pychm
    try:
        import pychm
        print("Trying pychm...")
        # 这里需要根据pychm的API实现
    except:
        pass
    
    return False

if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("Usage: python convert.py <input.chm> <output.pdf>")
        sys.exit(1)
    
    chm_file = sys.argv[1]
    pdf_file = sys.argv[2]
    
    if convert_chm_to_pdf(chm_file, pdf_file):
        print(f"Successfully converted to {pdf_file}")
    else:
        print("Conversion failed")
        sys.exit(1)
EOF
    
    python3 "${WORK_DIR}/convert.py" "$CHM_FILE" "$PDF_OUTPUT"
    return $?
}

# 创建目录页面函数
create_toc() {
    local extracted_dir="$1"
    local toc_file="$2"
    
    cat > "$toc_file" << 'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>CHM Document</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 40px; }
        h1 { color: #333; }
        ul { list-style-type: none; padding-left: 20px; }
        li { margin: 10px 0; }
        a { color: #0066cc; text-decoration: none; }
        a:hover { text-decoration: underline; }
        .toc-item { margin: 5px 0; }
    </style>
</head>
<body>
    <h1>Table of Contents</h1>
    <div id="toc">
EOF
    
    # 查找所有HTML文件并添加到目录
    find "$extracted_dir" -name "*.html" -o -name "*.htm" | sort | while read -r html_file; do
        title=$(basename "$html_file")
        relative_path=$(realpath --relative-to="$extracted_dir" "$html_file")
        echo "        <div class='toc-item'><a href='file://$html_file'>$title</a></div>" >> "$toc_file"
    done
    
    cat >> "$toc_file" << 'EOF'
    </div>
</body>
</html>
EOF
}

# 主转换流程
echo "Starting conversion process..."

# 按顺序尝试不同的转换方法
if convert_via_html; then
    echo "Conversion successful using HTML method"
elif convert_chm2pdf; then
    echo "Conversion successful using chm2pdf"
elif convert_via_python; then
    echo "Conversion successful using Python"
else
    echo "All conversion methods failed"
    rm -rf "$WORK_DIR"
    exit 1
fi

# 检查输出文件
if [ -f "$PDF_OUTPUT" ] && [ -s "$PDF_OUTPUT" ]; then
    PDF_SIZE=$(stat -c%s "$PDF_OUTPUT" 2>/dev/null || stat -f%z "$PDF_OUTPUT")
    echo "PDF created successfully: $(basename "$PDF_OUTPUT")"
    echo "PDF size: $((PDF_SIZE / 1024)) KB"
    
    # 检查页数并决定是否分割
    PAGE_COUNT=$(pdfinfo "$PDF_OUTPUT" 2>/dev/null | grep "Pages:" | awk '{print $2}')
    if [ -z "$PAGE_COUNT" ]; then
        PAGE_COUNT=$(pdftk "$PDF_OUTPUT" dump_data 2>/dev/null | grep NumberOfPages | awk '{print $2}')
    fi
    
    if [ -n "$PAGE_COUNT" ] && [ "$PAGE_COUNT" -gt 10 ]; then
        echo "PDF has $PAGE_COUNT pages (more than 10), splitting..."
        "${WORKSPACE}/scripts/split-pdf.sh" "$PDF_OUTPUT"
    else
        echo "PDF has ${PAGE_COUNT:-"unknown"} pages, no splitting needed"
    fi
else
    echo "Failed to create PDF file"
    rm -rf "$WORK_DIR"
    exit 1
fi

# 清理临时文件
rm -rf "$WORK_DIR"
echo "Conversion completed successfully!"
echo "=============================================="
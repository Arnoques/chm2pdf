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

# 方法1：使用Calibre的ebook-convert（最可靠）
convert_with_calibre() {
    echo "Method 1: Using Calibre's ebook-convert..."
    if command -v ebook-convert &> /dev/null; then
        echo "Converting with ebook-convert..."
        # 使用Calibre转换，添加额外参数处理大文件
        ebook-convert "$CHM_FILE" "$PDF_OUTPUT" \
            --paper-size a4 \
            --pdf-page-margin-left 10 \
            --pdf-page-margin-right 10 \
            --pdf-page-margin-top 15 \
            --pdf-page-margin-bottom 15 \
            --pdf-default-font-size 12 \
            --pdf-mono-font-size 12 \
            --pdf-sans-family "WenQuanYi Zen Hei" \
            --embed-all-fonts \
            --subset-embedded-fonts \
            --pdf-add-toc \
            --toc-threshold 0 \
            --linearize-tables \
            --unwrap-lines \
            --preserve-cover-aspect-ratio
        
        if [ $? -eq 0 ] && [ -f "$PDF_OUTPUT" ] && [ -s "$PDF_OUTPUT" ]; then
            echo "Calibre conversion successful"
            return 0
        else
            echo "Calibre conversion failed or produced empty file"
            return 1
        fi
    else
        echo "ebook-convert not found"
        return 1
    fi
}

# 方法2：使用7z解压后通过wkhtmltopdf转换（备用方法）
convert_via_html() {
    echo "Method 2: Extracting CHM and converting HTML to PDF..."
    
    # 解压CHM文件
    echo "Extracting CHM file..."
    7z x "$CHM_FILE" -o"${WORK_DIR}/extracted" -y > /dev/null 2>&1
    
    # 查找主HTML文件
    find_main_html() {
        local dir="$1"
        # 先尝试找常见的索引文件
        local candidates=(
            "$dir/index.html" "$dir/index.htm"
            "$dir/default.html" "$dir/default.htm"
            "$dir/start.html" "$dir/start.htm"
            "$dir/main.html" "$dir/main.htm"
            "$dir/contents.html" "$dir/contents.htm"
        )
        
        for candidate in "${candidates[@]}"; do
            if [ -f "$candidate" ]; then
                echo "$candidate"
                return 0
            fi
        done
        
        # 如果没有找到，找第一个HTML文件
        local first_html=$(find "$dir" -maxdepth 1 -name "*.html" -o -name "*.htm" | head -1)
        if [ -n "$first_html" ]; then
            echo "$first_html"
            return 0
        fi
        
        return 1
    }
    
    # 查找HTML文件
    MAIN_HTML=$(find_main_html "${WORK_DIR}/extracted")
    
    if [ -n "$MAIN_HTML" ]; then
        echo "Main HTML found: $(basename "$MAIN_HTML")"
        
        # 创建Python脚本来处理转换
        cat > "${WORK_DIR}/convert_html.py" << 'EOF'
import os
import sys
import subprocess
from pathlib import Path

def convert_html_to_pdf(html_file, pdf_output, work_dir):
    """使用wkhtmltopdf转换HTML到PDF"""
    
    # 创建目录页面
    toc_html = os.path.join(work_dir, "toc.html")
    
    with open(toc_html, 'w', encoding='utf-8') as f:
        f.write('''<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>Table of Contents</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 40px; }
        h1 { color: #333; }
        .toc { margin: 20px 0; }
        .page { page-break-after: always; }
    </style>
</head>
<body>
    <h1>Table of Contents</h1>
    <div class="toc">
        <p>This document was converted from CHM format.</p>
        <p>Main content starts on next page.</p>
    </div>
    <div class="page"></div>
</body>
</html>''')
    
    # 使用wkhtmltopdf转换
    cmd = [
        'wkhtmltopdf',
        '--enable-local-file-access',
        '--page-size', 'A4',
        '--margin-top', '15mm',
        '--margin-bottom', '15mm',
        '--margin-left', '10mm',
        '--margin-right', '10mm',
        '--encoding', 'UTF-8',
        '--quiet',
        toc_html,
        html_file,
        pdf_output
    ]
    
    try:
        result = subprocess.run(cmd, check=True, capture_output=True, text=True)
        print("wkhtmltopdf output:", result.stdout)
        if result.stderr:
            print("wkhtmltopdf errors:", result.stderr)
        return True
    except subprocess.CalledProcessError as e:
        print(f"wkhtmltopdf failed: {e}")
        print("STDOUT:", e.stdout)
        print("STDERR:", e.stderr)
        return False

if __name__ == "__main__":
    if len(sys.argv) != 4:
        print("Usage: python convert_html.py <html_file> <pdf_output> <work_dir>")
        sys.exit(1)
    
    html_file = sys.argv[1]
    pdf_output = sys.argv[2]
    work_dir = sys.argv[3]
    
    if convert_html_to_pdf(html_file, pdf_output, work_dir):
        print("HTML conversion successful")
    else:
        print("HTML conversion failed")
        sys.exit(1)
EOF
        
        # 运行Python转换脚本
        python3 "${WORK_DIR}/convert_html.py" "$MAIN_HTML" "$PDF_OUTPUT" "$WORK_DIR"
        return $?
    else
        echo "No HTML files found in extracted CHM"
        return 1
    fi
}

# 方法3：使用Python的pychm库（如果可用）
convert_via_python() {
    echo "Method 3: Using Python for conversion..."
    
    # 安装pychm（如果可用）
    pip3 install pychm || echo "pychm not available, skipping..."
    
    cat > "${WORK_DIR}/convert_python.py" << 'EOF'
import os
import sys
import tempfile
import subprocess

def convert_chm_with_python(chm_path, pdf_path):
    """使用Python尝试转换CHM"""
    
    # 尝试使用7z解压然后找HTML文件
    temp_dir = tempfile.mkdtemp(prefix="chm_extract_")
    
    try:
        # 解压CHM
        subprocess.run(['7z', 'x', chm_path, f'-o{temp_dir}', '-y'], 
                      check=True, capture_output=True)
        
        # 查找HTML文件
        html_files = []
        for root, dirs, files in os.walk(temp_dir):
            for file in files:
                if file.lower().endswith(('.html', '.htm')):
                    html_files.append(os.path.join(root, file))
        
        if html_files:
            print(f"Found {len(html_files)} HTML files")
            # 用wkhtmltopdf转换第一个HTML文件
            first_html = html_files[0]
            cmd = [
                'wkhtmltopdf',
                '--enable-local-file-access',
                '--page-size', 'A4',
                '--margin-top', '15mm',
                '--margin-bottom', '15mm',
                '--margin-left', '10mm',
                '--margin-right', '10mm',
                '--encoding', 'UTF-8',
                '--quiet',
                first_html,
                pdf_path
            ]
            
            subprocess.run(cmd, check=True)
            return True
    except Exception as e:
        print(f"Python conversion error: {e}")
    finally:
        # 清理临时文件
        import shutil
        shutil.rmtree(temp_dir, ignore_errors=True)
    
    return False

if __name__ == "__main__":
    if len(sys.argv) != 3:
        print("Usage: python convert_python.py <input.chm> <output.pdf>")
        sys.exit(1)
    
    chm_file = sys.argv[1]
    pdf_file = sys.argv[2]
    
    if convert_chm_with_python(chm_file, pdf_file):
        print("Python conversion successful")
    else:
        print("Python conversion failed")
        sys.exit(1)
EOF
    
    python3 "${WORK_DIR}/convert_python.py" "$CHM_FILE" "$PDF_OUTPUT"
    return $?
}

# 主转换流程
echo "Starting conversion process..."

# 按顺序尝试不同的转换方法
if convert_with_calibre; then
    echo "Conversion successful using Calibre"
elif convert_via_html; then
    echo "Conversion successful using HTML method"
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
    if command -v pdfinfo &> /dev/null; then
        PAGE_COUNT=$(pdfinfo "$PDF_OUTPUT" 2>/dev/null | grep "Pages:" | awk '{print $2}')
    fi
    
    if [ -z "$PAGE_COUNT" ]; then
        # 尝试使用Python获取页数
        python3 -c "
import PyPDF2
try:
    with open('$PDF_OUTPUT', 'rb') as f:
        pdf = PyPDF2.PdfReader(f)
        print(len(pdf.pages))
except:
    print('0')
        " > "${WORK_DIR}/page_count.txt"
        PAGE_COUNT=$(cat "${WORK_DIR}/page_count.txt")
    fi
    
    if [ -n "$PAGE_COUNT" ] && [ "$PAGE_COUNT" -gt 10 ] 2>/dev/null; then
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
#!/bin/bash

# CHM转PDF脚本（完整转换所有页面）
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

# 创建临时工作目录
JOB_ID=$(date +%s%N | md5sum | cut -c1-8)
WORK_DIR="${TEMP_DIR}/work_${JOB_ID}"
mkdir -p "${WORK_DIR}"
mkdir -p "${OUTPUT_DIR}"

# 生成输出文件名
BASE_NAME=$(basename "$CHM_FILE" .chm)
PDF_OUTPUT="${OUTPUT_DIR}/${BASE_NAME}.pdf"

# 创建Python脚本来处理完整转换
cat > "${WORK_DIR}/convert_full.py" << 'EOF'
#!/usr/bin/env python3
"""
CHM完整转换脚本 - 确保转换所有页面
"""

import os
import sys
import tempfile
import subprocess
import re
from pathlib import Path

def extract_chm_to_html(chm_path, output_dir):
    """解压CHM文件并提取所有HTML内容"""
    
    # 确保输出目录存在
    os.makedirs(output_dir, exist_ok=True)
    
    # 使用7z解压CHM文件
    print(f"Extracting {chm_path} to {output_dir}")
    cmd = ['7z', 'x', chm_path, f'-o{output_dir}', '-y']
    result = subprocess.run(cmd, capture_output=True, text=True)
    
    if result.returncode != 0:
        print(f"Extraction failed: {result.stderr}")
        return False
    
    return True

def find_all_html_files(directory):
    """查找目录中的所有HTML文件"""
    html_files = []
    for root, dirs, files in os.walk(directory):
        for file in files:
            if file.lower().endswith(('.html', '.htm')):
                html_files.append(os.path.join(root, file))
    
    # 按路径排序，确保一致性
    html_files.sort()
    return html_files

def find_hhc_file(directory):
    """查找.hhc文件（CHM目录文件）"""
    for root, dirs, files in os.walk(directory):
        for file in files:
            if file.lower().endswith('.hhc'):
                return os.path.join(root, file)
    return None

def parse_hhc_file(hhc_path):
    """解析.hhc文件获取目录结构"""
    try:
        with open(hhc_path, 'r', encoding='utf-8', errors='ignore') as f:
            content = f.read()
        
        # 查找所有URL引用
        urls = re.findall(r'[Uu][Rr][Ll]="([^"]+)"', content)
        return urls
    except Exception as e:
        print(f"Failed to parse HHC file: {e}")
        return []

def create_master_html(html_files, hhc_urls, output_file, extracted_dir):
    """创建主HTML文件，包含所有内容"""
    
    with open(output_file, 'w', encoding='utf-8') as f:
        f.write('''<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>Complete CHM Document</title>
    <style>
        body {
            font-family: Arial, sans-serif;
            margin: 0;
            padding: 0;
            line-height: 1.6;
        }
        .page-break {
            page-break-after: always;
            height: 0;
            margin: 0;
            padding: 0;
        }
        .content-page {
            padding: 20px;
        }
        h1, h2, h3 {
            color: #333;
            margin-top: 30px;
        }
        p {
            margin: 15px 0;
        }
        img {
            max-width: 100%;
            height: auto;
        }
    </style>
</head>
<body>
''')
        
        # 添加标题页
        f.write(f'''
    <div class="content-page">
        <h1>CHM Document Conversion</h1>
        <p>Source: {os.path.basename(html_files[0] if html_files else "Unknown")}</p>
        <p>Converted on: {subprocess.check_output(["date"]).decode().strip()}</p>
        <hr>
    </div>
    <div class="page-break"></div>
''')
        
        # 如果有HHC文件，按照目录顺序添加内容
        if hhc_urls:
            print(f"Found {len(hhc_urls)} entries in HHC file")
            for url in hhc_urls:
                # 尝试找到对应的HTML文件
                for html_file in html_files:
                    if url in html_file or os.path.basename(html_file) in url:
                        try:
                            with open(html_file, 'r', encoding='utf-8', errors='ignore') as hf:
                                html_content = hf.read()
                            
                            # 清理HTML，移除不需要的标签
                            # 这里可以添加更多的HTML清理逻辑
                            f.write(f'    <div class="content-page">\n')
                            f.write(f'        {html_content}\n')
                            f.write(f'    </div>\n')
                            f.write(f'    <div class="page-break"></div>\n')
                            break
                        except Exception as e:
                            print(f"Error processing {html_file}: {e}")
                            continue
        else:
            # 如果没有HHC，按文件顺序添加所有HTML内容
            print(f"Processing {len(html_files)} HTML files in order")
            for i, html_file in enumerate(html_files):
                try:
                    with open(html_file, 'r', encoding='utf-8', errors='ignore') as hf:
                        html_content = hf.read()
                    
                    f.write(f'    <div class="content-page">\n')
                    f.write(f'        <!-- File {i+1}: {os.path.basename(html_file)} -->\n')
                    f.write(f'        {html_content}\n')
                    f.write(f'    </div>\n')
                    f.write(f'    <div class="page-break"></div>\n')
                    
                    # 每处理10个文件报告一次进度
                    if (i + 1) % 10 == 0:
                        print(f"  Processed {i+1}/{len(html_files)} files")
                        
                except Exception as e:
                    print(f"Error reading {html_file}: {e}")
                    continue
        
        f.write('''
</body>
</html>
''')
    
    return True

def convert_to_pdf(html_file, pdf_output):
    """使用wkhtmltopdf将HTML转换为PDF"""
    
    print(f"Converting to PDF: {pdf_output}")
    
    # wkhtmltopdf命令参数
    cmd = [
        'wkhtmltopdf',
        '--enable-local-file-access',
        '--page-size', 'A4',
        '--margin-top', '20mm',
        '--margin-bottom', '20mm',
        '--margin-left', '15mm',
        '--margin-right', '15mm',
        '--encoding', 'UTF-8',
        '--footer-center', '[page]/[toPage]',
        '--footer-font-size', '10',
        '--quiet',
        '--disable-smart-shrinking',
        html_file,
        pdf_output
    ]
    
    try:
        result = subprocess.run(cmd, check=True, capture_output=True, text=True)
        if result.stderr:
            print(f"wkhtmltopdf warnings: {result.stderr}")
        return True
    except subprocess.CalledProcessError as e:
        print(f"PDF conversion failed: {e}")
        print(f"STDERR: {e.stderr}")
        return False

def main():
    if len(sys.argv) != 4:
        print("Usage: python convert_full.py <chm_file> <pdf_output> <work_dir>")
        sys.exit(1)
    
    chm_file = sys.argv[1]
    pdf_output = sys.argv[2]
    work_dir = sys.argv[3]
    
    # 解压CHM文件
    extract_dir = os.path.join(work_dir, "extracted")
    if not extract_chm_to_html(chm_file, extract_dir):
        print("Failed to extract CHM file")
        sys.exit(1)
    
    # 查找所有HTML文件
    html_files = find_all_html_files(extract_dir)
    print(f"Found {len(html_files)} HTML files")
    
    if not html_files:
        print("No HTML files found in extracted CHM")
        sys.exit(1)
    
    # 查找并解析HHC文件（如果有）
    hhc_file = find_hhc_file(extract_dir)
    hhc_urls = []
    if hhc_file:
        print(f"Found HHC file: {hhc_file}")
        hhc_urls = parse_hhc_file(hhc_file)
    
    # 创建主HTML文件
    master_html = os.path.join(work_dir, "master.html")
    if not create_master_html(html_files, hhc_urls, master_html, extract_dir):
        print("Failed to create master HTML")
        sys.exit(1)
    
    # 转换为PDF
    if convert_to_pdf(master_html, pdf_output):
        # 检查生成的PDF
        if os.path.exists(pdf_output) and os.path.getsize(pdf_output) > 0:
            # 尝试获取页数
            try:
                from PyPDF2 import PdfReader
                with open(pdf_output, 'rb') as f:
                    pdf = PdfReader(f)
                    page_count = len(pdf.pages)
                    print(f"Successfully created PDF with {page_count} pages")
            except:
                print("Successfully created PDF (unable to get page count)")
        else:
            print("PDF file was created but is empty")
            sys.exit(1)
    else:
        print("PDF conversion failed")
        sys.exit(1)

if __name__ == "__main__":
    main()
EOF

echo "Starting complete CHM to PDF conversion..."

# 安装必要的Python库
pip3 install PyPDF2 > /dev/null 2>&1 || echo "PyPDF2 already installed"

# 运行完整的转换脚本
python3 "${WORK_DIR}/convert_full.py" "$CHM_FILE" "$PDF_OUTPUT" "$WORK_DIR"

# 检查转换结果
if [ -f "$PDF_OUTPUT" ] && [ -s "$PDF_OUTPUT" ]; then
    PDF_SIZE=$(stat -c%s "$PDF_OUTPUT" 2>/dev/null || stat -f%z "$PDF_OUTPUT")
    echo "PDF created successfully: $(basename "$PDF_OUTPUT")"
    echo "PDF size: $((PDF_SIZE / 1024)) KB"
    
    # 获取页数
    if command -v pdfinfo &> /dev/null; then
        PAGE_COUNT=$(pdfinfo "$PDF_OUTPUT" 2>/dev/null | grep "Pages:" | awk '{print $2}')
    fi
    
    if [ -z "$PAGE_COUNT" ]; then
        # 使用Python获取页数
        python3 -c "
try:
    from PyPDF2 import PdfReader
    with open('$PDF_OUTPUT', 'rb') as f:
        pdf = PdfReader(f)
        print(len(pdf.pages))
except:
    print('0')
        " > "${WORK_DIR}/page_count.txt"
        PAGE_COUNT=$(cat "${WORK_DIR}/page_count.txt")
    fi
    
    echo "PDF page count: ${PAGE_COUNT:-"unknown"}"
    
    # 如果页数大于10，进行分割
    if [ -n "$PAGE_COUNT" ] && [ "$PAGE_COUNT" -gt 10 ] 2>/dev/null; then
        echo "Splitting PDF (more than 10 pages)..."
        "${WORKSPACE}/scripts/split-pdf.sh" "$PDF_OUTPUT"
    elif [ "${PAGE_COUNT:-0}" -eq 0 ]; then
        echo "Warning: PDF appears to have 0 pages. Conversion may have failed."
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
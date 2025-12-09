[file name]: chm-convert-complete.sh
[file content begin]
#!/bin/bash

# CHM转PDF脚本（完整转换所有页面）
set -e

# ==============================================
# 配置部分（从环境变量读取）
# ==============================================
# 读取环境变量，设置默认值
FONT_SIZE="${FONT_SIZE:-12}"
ZOOM_LEVEL="${ZOOM_LEVEL:-1.0}"
SPLIT_PAGES="${SPLIT_PAGES:-10}"

# 验证配置有效性
if ! [[ "$FONT_SIZE" =~ ^[0-9]+$ ]] || [ "$FONT_SIZE" -lt 8 ] || [ "$FONT_SIZE" -gt 24 ]; then
    echo "警告: 字体大小 $FONT_SIZE 无效，使用默认值 12"
    FONT_SIZE=12
fi

if ! [[ "$ZOOM_LEVEL" =~ ^[0-9.]+$ ]] || (( $(echo "$ZOOM_LEVEL < 0.5" | bc -l) )) || (( $(echo "$ZOOM_LEVEL > 2.0" | bc -l) )); then
    echo "警告: 缩放比例 $ZOOM_LEVEL 无效，使用默认值 1.0"
    ZOOM_LEVEL=1.0
fi

if ! [[ "$SPLIT_PAGES" =~ ^[0-9]+$ ]] || [ "$SPLIT_PAGES" -lt 0 ]; then
    echo "警告: 分割页数 $SPLIT_PAGES 无效，使用默认值 10"
    SPLIT_PAGES=10
fi

echo "=============================================="
echo "CHM转PDF转换"
echo "配置参数:"
echo "  - 字体大小: ${FONT_SIZE}pt"
echo "  - 缩放比例: ${ZOOM_LEVEL}"
echo "  - 分割页数: ${SPLIT_PAGES} (0=不分割)"
echo "=============================================="

# 参数：CHM文件路径
CHM_FILE="$1"
CHM_FILE_SIZE=$(stat -c%s "$CHM_FILE" 2>/dev/null || stat -f%z "$CHM_FILE")

echo "处理文件: $(basename "$CHM_FILE")"
echo "文件大小: $((CHM_FILE_SIZE / 1024 / 1024)) MB"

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
CHM完整转换脚本 - 支持字体大小和缩放配置
"""

import os
import sys
import tempfile
import subprocess
import re
import argparse
from pathlib import Path

def extract_chm_to_html(chm_path, output_dir):
    """解压CHM文件并提取所有HTML内容"""
    
    os.makedirs(output_dir, exist_ok=True)
    
    print(f"解压CHM文件到: {output_dir}")
    cmd = ['7z', 'x', chm_path, f'-o{output_dir}', '-y']
    result = subprocess.run(cmd, capture_output=True, text=True)
    
    if result.returncode != 0:
        print(f"解压失败: {result.stderr}")
        return False
    
    return True

def find_all_html_files(directory):
    """查找目录中的所有HTML文件"""
    html_files = []
    for root, dirs, files in os.walk(directory):
        for file in files:
            if file.lower().endswith(('.html', '.htm')):
                html_files.append(os.path.join(root, file))
    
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
        
        urls = re.findall(r'[Uu][Rr][Ll]="([^"]+)"', content)
        return urls
    except Exception as e:
        print(f"解析HHC文件失败: {e}")
        return []

def create_master_html(html_files, hhc_urls, output_file, extracted_dir, font_size, zoom_level):
    """创建主HTML文件，包含所有内容"""
    
    print(f"创建主HTML文件，字体大小: {font_size}pt, 缩放: {zoom_level}")
    
    with open(output_file, 'w', encoding='utf-8', errors='ignore') as f:
        f.write('''<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <title>Complete CHM Document</title>
    <style>
        body {
            font-family: "WenQuanYi Zen Hei", "Microsoft YaHei", Arial, sans-serif;
            font-size: ''' + str(font_size) + '''pt;
            margin: 0;
            padding: 20px;
            line-height: 1.6;
        }
        .page-break {
            page-break-after: always;
            height: 0;
            margin: 0;
            padding: 0;
        }
        img {
            max-width: 100%;
            height: auto;
        }
        table {
            border-collapse: collapse;
            width: 100%;
        }
        td, th {
            border: 1px solid #ddd;
            padding: 8px;
        }
        h1, h2, h3 {
            color: #333;
            margin-top: 20px;
            margin-bottom: 10px;
        }
        p {
            margin: 10px 0;
        }
        pre, code {
            font-family: monospace;
            background-color: #f5f5f5;
            padding: 5px;
            border-radius: 3px;
        }
    </style>
</head>
<body>
''')
        
        # 添加标题页
        f.write(f'''
    <div style="text-align: center; padding: 50px 0;">
        <h1>CHM Document Conversion</h1>
        <p>源文件: {os.path.basename(html_files[0] if html_files else "Unknown")}</p>
        <p>字体大小: {font_size}pt, 缩放: {zoom_level}</p>
        <p>转换时间: {subprocess.check_output(["date"]).decode().strip()}</p>
    </div>
    <div class="page-break"></div>
''')
        
        # 处理HTML内容
        processed_count = 0
        if hhc_urls:
            print(f"按照目录结构处理 {len(hhc_urls)} 个条目")
            for url in hhc_urls:
                for html_file in html_files:
                    if url in html_file or os.path.basename(html_file) in url:
                        try:
                            with open(html_file, 'r', encoding='utf-8', errors='ignore') as hf:
                                html_content = hf.read()
                            
                            f.write(f'    <div style="padding: 20px;">\n')
                            f.write(f'        {html_content}\n')
                            f.write(f'    </div>\n')
                            f.write(f'    <div class="page-break"></div>\n')
                            
                            processed_count += 1
                            if processed_count % 10 == 0:
                                print(f"  已处理 {processed_count} 个文件")
                            break
                        except Exception as e:
                            print(f"处理文件 {html_file} 失败: {e}")
                            continue
        else:
            print(f"按文件顺序处理 {len(html_files)} 个HTML文件")
            for i, html_file in enumerate(html_files):
                try:
                    with open(html_file, 'r', encoding='utf-8', errors='ignore') as hf:
                        html_content = hf.read()
                    
                    f.write(f'    <div style="padding: 20px;">\n')
                    f.write(f'        <!-- 文件 {i+1}: {os.path.basename(html_file)} -->\n')
                    f.write(f'        {html_content}\n')
                    f.write(f'    </div>\n')
                    f.write(f'    <div class="page-break"></div>\n')
                    
                    if (i + 1) % 10 == 0:
                        print(f"  已处理 {i+1}/{len(html_files)} 个文件")
                        
                except Exception as e:
                    print(f"读取文件 {html_file} 失败: {e}")
                    continue
        
        f.write('''
</body>
</html>
''')
    
    print(f"主HTML文件创建完成，共处理 {processed_count if hhc_urls else len(html_files)} 个文件")
    return True

def convert_to_pdf(html_file, pdf_output, zoom_level, font_size):
    """使用wkhtmltopdf将HTML转换为PDF"""
    
    print(f"转换HTML到PDF: {pdf_output}")
    print(f"PDF设置: 缩放={zoom_level}, 字体大小={font_size}pt")
    
    cmd = [
        'wkhtmltopdf',
        '--enable-local-file-access',
        '--page-size', 'A4',
        '--margin-top', '15mm',
        '--margin-bottom', '15mm',
        '--margin-left', '10mm',
        '--margin-right', '10mm',
        '--encoding', 'UTF-8',
        '--zoom', str(zoom_level),
        '--minimum-font-size', '8',
        '--footer-center', '[page]/[toPage]',
        '--footer-font-size', '9',
        '--disable-smart-shrinking',
        '--quiet',
        html_file,
        pdf_output
    ]
    
    try:
        result = subprocess.run(cmd, check=True, capture_output=True, text=True, timeout=300)
        if result.stderr and 'Warning' in result.stderr:
            print(f"wkhtmltopdf警告: {result.stderr}")
        return True
    except subprocess.CalledProcessError as e:
        print(f"PDF转换失败: {e}")
        print(f"错误输出: {e.stderr}")
        return False
    except subprocess.TimeoutExpired:
        print("PDF转换超时（5分钟）")
        return False

def main():
    parser = argparse.ArgumentParser(description='转换CHM文件到PDF')
    parser.add_argument('chm_file', help='输入CHM文件')
    parser.add_argument('pdf_output', help='输出PDF文件')
    parser.add_argument('work_dir', help='工作目录')
    parser.add_argument('--font-size', type=int, default=12, help='字体大小（磅）')
    parser.add_argument('--zoom-level', type=float, default=1.0, help='缩放比例')
    
    args = parser.parse_args()
    
    chm_file = args.chm_file
    pdf_output = args.pdf_output
    work_dir = args.work_dir
    font_size = args.font_size
    zoom_level = args.zoom_level
    
    print("=" * 50)
    print("CHM转PDF转换开始")
    print(f"  输入文件: {os.path.basename(chm_file)}")
    print(f"  输出文件: {os.path.basename(pdf_output)}")
    print(f"  字体大小: {font_size}pt")
    print(f"  缩放比例: {zoom_level}")
    print("=" * 50)
    
    # 解压CHM文件
    extract_dir = os.path.join(work_dir, "extracted")
    if not extract_chm_to_html(chm_file, extract_dir):
        print("CHM文件解压失败")
        sys.exit(1)
    
    # 查找所有HTML文件
    html_files = find_all_html_files(extract_dir)
    print(f"找到 {len(html_files)} 个HTML文件")
    
    if not html_files:
        print("解压的文件中没有找到HTML文件")
        sys.exit(1)
    
    # 查找并解析HHC文件（如果有）
    hhc_file = find_hhc_file(extract_dir)
    hhc_urls = []
    if hhc_file:
        print(f"找到目录文件: {hhc_file}")
        hhc_urls = parse_hhc_file(hhc_file)
        print(f"目录条目数: {len(hhc_urls)}")
    
    # 创建主HTML文件
    master_html = os.path.join(work_dir, "master.html")
    if not create_master_html(html_files, hhc_urls, master_html, extract_dir, font_size, zoom_level):
        print("创建主HTML文件失败")
        sys.exit(1)
    
    # 转换为PDF
    if convert_to_pdf(master_html, pdf_output, zoom_level, font_size):
        # 检查生成的PDF
        if os.path.exists(pdf_output) and os.path.getsize(pdf_output) > 0:
            try:
                from PyPDF2 import PdfReader
                with open(pdf_output, 'rb') as f:
                    pdf = PdfReader(f)
                    page_count = len(pdf.pages)
                    print(f"✓ PDF创建成功，共 {page_count} 页")
                    print(f"文件大小: {os.path.getsize(pdf_output) / 1024:.1f} KB")
            except:
                print("✓ PDF创建成功（无法获取页数）")
                print(f"文件大小: {os.path.getsize(pdf_output) / 1024:.1f} KB")
            return True
        else:
            print("✗ PDF文件创建失败或为空")
            return False
    else:
        print("✗ PDF转换失败")
        return False

if __name__ == "__main__":
    main()
EOF

echo "开始CHM到PDF转换..."
echo "使用配置: 字体大小=${FONT_SIZE}pt, 缩放=${ZOOM_LEVEL}, 分割页数=${SPLIT_PAGES}"

# 安装必要的Python库
echo "安装Python依赖..."
pip3 install PyPDF2 beautifulsoup4 lxml > /dev/null 2>&1 || echo "Python库安装失败或已安装"

# 运行完整的转换脚本
echo "运行转换脚本..."
python3 "${WORK_DIR}/convert_full.py" "$CHM_FILE" "$PDF_OUTPUT" "$WORK_DIR" --font-size "$FONT_SIZE" --zoom-level "$ZOOM_LEVEL"

# 检查转换结果
if [ -f "$PDF_OUTPUT" ] && [ -s "$PDF_OUTPUT" ]; then
    PDF_SIZE=$(stat -c%s "$PDF_OUTPUT" 2>/dev/null || stat -f%z "$PDF_OUTPUT")
    echo "✓ PDF创建成功: $(basename "$PDF_OUTPUT")"
    echo "  PDF大小: $((PDF_SIZE / 1024)) KB"
    
    # 获取页数
    PAGE_COUNT=""
    if command -v pdfinfo &> /dev/null; then
        PAGE_COUNT=$(pdfinfo "$PDF_OUTPUT" 2>/dev/null | grep "Pages:" | awk '{print $2}')
    fi
    
    if [ -z "$PAGE_COUNT" ]; then
        # 使用Python获取页数
        PAGE_COUNT=$(python3 -c "
try:
    from PyPDF2 import PdfReader
    with open('$PDF_OUTPUT', 'rb') as f:
        pdf = PdfReader(f)
        print(len(pdf.pages))
except:
    print('0')
        " 2>/dev/null || echo "0")
    fi
    
    echo "  PDF页数: ${PAGE_COUNT}页"
    
    # 根据分割页数设置决定是否分割
    echo "分割设置: ${SPLIT_PAGES}页 (0=不分割)"
    
    if [ "$SPLIT_PAGES" -eq 0 ]; then
        echo "分割页数设置为0，不进行分割。"
    elif [ -n "$PAGE_COUNT" ] && [ "$PAGE_COUNT" -gt "$SPLIT_PAGES" ] 2>/dev/null; then
        echo "PDF有${PAGE_COUNT}页，超过分割阈值${SPLIT_PAGES}页，开始分割..."
        "${WORKSPACE}/scripts/split-pdf.sh" "$PDF_OUTPUT" "$SPLIT_PAGES"
    elif [ "${PAGE_COUNT:-0}" -eq 0 ]; then
        echo "警告: PDF似乎有0页，转换可能失败。"
    else
        echo "PDF页数(${PAGE_COUNT})未超过分割阈值(${SPLIT_PAGES})，不进行分割。"
    fi
else
    echo "✗ 创建PDF文件失败"
    rm -rf "$WORK_DIR"
    exit 1
fi

# 清理临时文件
rm -rf "$WORK_DIR"
echo "✓ 转换成功完成!"
echo "=============================================="
[file content end]
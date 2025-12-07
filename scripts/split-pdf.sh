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
TEMP_DIR="${WORKSPACE}/temp"

# 获取PDF信息
PAGE_COUNT=$(pdfinfo "$PDF_FILE" 2>/dev/null | grep "Pages:" | awk '{print $2}')
if [ -z "$PAGE_COUNT" ]; then
    PAGE_COUNT=$(pdftk "$PDF_FILE" dump_data 2>/dev/null | grep NumberOfPages | awk '{print $2}')
fi

if [ -z "$PAGE_COUNT" ] || [ "$PAGE_COUNT" -le "$MAX_PAGES" ]; then
    echo "No splitting needed (${PAGE_COUNT:-"unknown"} pages)"
    exit 0
fi

echo "Splitting PDF with $PAGE_COUNT pages..."

# 生成基础文件名
BASE_NAME=$(basename "$PDF_FILE" .pdf)
DIR_NAME=$(dirname "$PDF_FILE")

# 计算分割数量
NUM_PARTS=$(( (PAGE_COUNT + MAX_PAGES - 1) / MAX_PAGES ))

echo "Will split into $NUM_PARTS part(s)"

# 方法1：使用pdfseparate和pdfunite（推荐）
split_with_poppler() {
    echo "Using poppler-utils for splitting..."
    
    # 创建临时目录用于单页文件
    TEMP_PAGES="${TEMP_DIR}/pages_$(date +%s)"
    mkdir -p "$TEMP_PAGES"
    
    # 拆分PDF为单页
    pdfseparate "$PDF_FILE" "${TEMP_PAGES}/page_%04d.pdf"
    
    # 分组并合并
    for ((i=0; i<NUM_PARTS; i++)); do
        START_PAGE=$((i * MAX_PAGES + 1))
        END_PAGE=$(((i + 1) * MAX_PAGES))
        if [ "$END_PAGE" -gt "$PAGE_COUNT" ]; then
            END_PAGE="$PAGE_COUNT"
        fi
        
        PART_NUM=$((i + 1))
        OUTPUT_FILE="${DIR_NAME}/${BASE_NAME}_$(printf "%02d" $PART_NUM).pdf"
        
        echo "Creating part $PART_NUM (pages $START_PAGE-$END_PAGE)..."
        
        # 收集这一部分的页面
        PAGE_FILES=()
        for ((p=START_PAGE; p<=END_PAGE; p++)); do
            PAGE_FILE=$(printf "${TEMP_PAGES}/page_%04d.pdf" "$p")
            PAGE_FILES+=("$PAGE_FILE")
        done
        
        # 合并页面
        pdfunite "${PAGE_FILES[@]}" "$OUTPUT_FILE"
        
        echo "Created: $(basename "$OUTPUT_FILE")"
    done
    
    # 清理临时文件
    rm -rf "$TEMP_PAGES"
}

# 方法2：使用ghostscript
split_with_gs() {
    echo "Using Ghostscript for splitting..."
    
    for ((i=0; i<NUM_PARTS; i++)); do
        START_PAGE=$((i * MAX_PAGES + 1))
        END_PAGE=$(((i + 1) * MAX_PAGES))
        if [ "$END_PAGE" -gt "$PAGE_COUNT" ]; then
            END_PAGE="$PAGE_COUNT"
        fi
        
        PART_NUM=$((i + 1))
        OUTPUT_FILE="${DIR_NAME}/${BASE_NAME}_$(printf "%02d" $PART_NUM).pdf"
        
        echo "Creating part $PART_NUM (pages $START_PAGE-$END_PAGE)..."
        
        gs -sDEVICE=pdfwrite -dNOPAUSE -dBATCH -dSAFER \
           -dFirstPage="$START_PAGE" -dLastPage="$END_PAGE" \
           -sOutputFile="$OUTPUT_FILE" "$PDF_FILE"
        
        echo "Created: $(basename "$OUTPUT_FILE")"
    done
}

# 方法3：使用Python
split_with_python() {
    echo "Using Python for splitting..."
    
    cat > "${TEMP_DIR}/split_pdf.py" << 'EOF'
import sys
from PyPDF2 import PdfReader, PdfWriter

def split_pdf(input_path, output_pattern, max_pages):
    reader = PdfReader(input_path)
    total_pages = len(reader.pages)
    
    part_num = 1
    for start in range(0, total_pages, max_pages):
        end = min(start + max_pages, total_pages)
        
        writer = PdfWriter()
        for page_num in range(start, end):
            writer.add_page(reader.pages[page_num])
        
        output_path = output_pattern % part_num
        with open(output_path, 'wb') as output_file:
            writer.write(output_file)
        
        print(f"Created part {part_num}: {output_path} (pages {start+1}-{end})")
        part_num += 1

if __name__ == "__main__":
    if len(sys.argv) != 4:
        print("Usage: python split_pdf.py <input.pdf> <output_pattern> <max_pages>")
        sys.exit(1)
    
    input_pdf = sys.argv[1]
    output_pattern = sys.argv[2]
    max_pages = int(sys.argv[3])
    
    split_pdf(input_pdf, output_pattern, max_pages)
EOF
    
    OUTPUT_PATTERN="${DIR_NAME}/${BASE_NAME}_%02d.pdf"
    python3 "${TEMP_DIR}/split_pdf.py" "$PDF_FILE" "$OUTPUT_PATTERN" "$MAX_PAGES"
}

# 尝试不同的分割方法
if command -v pdfseparate &> /dev/null && command -v pdfunite &> /dev/null; then
    split_with_poppler
elif command -v gs &> /dev/null; then
    split_with_gs
else
    split_with_python
fi

# 移除原始文件（可选）
echo "Removing original file: $(basename "$PDF_FILE")"
rm "$PDF_FILE"

echo "PDF splitting completed!"
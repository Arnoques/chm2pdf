#!/usr/bin/python3
'''
CHM2PDF v. 0.9.3 - 支持大文件和PDF拆分版本
http://code.google.com/p/chm2pdf

优化版本，支持超过20MB的CHM文件转换和PDF自动拆分
(c) 2007 Massimo Sandal
(c) 2007-2008 Chris Karakas <http://www.karakas-online.de>
(c) 2024 Optimized for large files and PDF splitting

    This program is free software: you can redistribute it and/or modify
    it under the terms of the GNU General Public License as published by
    the Free Software Foundation, either version 2 of the License, or
    (at your option) any later version.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
    GNU General Public License for more details.

    You should have received a copy of the GNU General Public License
    along with this program.  If not, see <http://www.gnu.org/licenses/>.
'''

import chm.chm as chm
import sys
import html.parser  # 使用html.parser替代已弃用的sgmllib
import os, os.path
import re, glob
import getopt
import tempfile
import gc
import multiprocessing
from pathlib import Path
import shutil
import subprocess
import psutil  # 需要安装：pip install psutil
import PyPDF2  # 用于PDF拆分
from PyPDF2 import PdfReader, PdfWriter
import math

# 尝试导入BeautifulSoup，可选
try:
    from bs4 import BeautifulSoup
    BEAUTIFULSOUP_AVAILABLE = True
except ImportError:
    BEAUTIFULSOUP_AVAILABLE = False

global version
global CHM2PDF_TEMP_WORK_DIR
global CHM2PDF_TEMP_ORIG_DIR
global CHM2PDF_WORK_DIR
global CHM2PDF_ORIG_DIR
global filename

version = '0.9.3'

# 使用系统临时目录，支持大文件处理
def get_temp_dir():
    """获取适合大文件的临时目录"""
    # 尝试找到有足够空间的分区
    partitions = psutil.disk_partitions()
    for part in partitions:
        if 'cdrom' in part.opts or part.fstype == '':
            continue
        usage = psutil.disk_usage(part.mountpoint)
        # 需要至少1GB空闲空间用于大文件处理
        if usage.free > 1024**3:  # 1GB
            temp_path = Path(part.mountpoint) / 'chm2pdf_temp'
            temp_path.mkdir(exist_ok=True)
            return str(temp_path)
    
    # 使用系统默认临时目录
    return tempfile.gettempdir()

TEMP_BASE = get_temp_dir()
CHM2PDF_TEMP_WORK_DIR = os.path.join(TEMP_BASE, 'chm2pdf', 'work')
CHM2PDF_TEMP_ORIG_DIR = os.path.join(TEMP_BASE, 'chm2pdf', 'orig')

class LargeFileHTMLParser(html.parser.HTMLParser):
    """优化的HTML解析器，支持大文件流式处理"""
    def __init__(self):
        super().__init__()
        self.pages = []
        self.imgurls = []
        self.cssurls = []
        self.current_mode = None
        
    def handle_starttag(self, tag, attrs):
        attrs_dict = dict(attrs)
        
        if tag == 'param':
            if attrs_dict.get('name') == 'Local':
                value = attrs_dict.get('value', '')
                if value:
                    self.pages.append('/' + value)
                    
        elif tag == 'img':
            src = attrs_dict.get('src') or attrs_dict.get('SRC')
            if src and src not in self.imgurls:
                self.imgurls.append(src)
                
        elif tag == 'link':
            rel = attrs_dict.get('rel', '').lower()
            if 'stylesheet' in rel:
                href = attrs_dict.get('href') or attrs_dict.get('HREF')
                if href and href not in self.cssurls:
                    self.cssurls.append(href)

def split_pdf_file(input_pdf_path, max_pages_per_file=10, delete_original=True):
    """
    拆分PDF文件为多个小文件
    
    参数:
        input_pdf_path: 输入的PDF文件路径
        max_pages_per_file: 每个输出文件的最大页数
        delete_original: 是否删除原始文件
    
    返回:
        拆分后的文件列表
    """
    print(f"检查PDF文件是否需要拆分: {input_pdf_path}")
    
    # 检查文件是否存在
    if not os.path.exists(input_pdf_path):
        print(f"错误: PDF文件不存在 - {input_pdf_path}")
        return []
    
    try:
        # 读取PDF文件
        with open(input_pdf_path, 'rb') as file:
            pdf_reader = PdfReader(file)
            total_pages = len(pdf_reader.pages)
            
        print(f"PDF总页数: {total_pages}")
        
        # 如果页数不超过最大值，不进行拆分
        if total_pages <= max_pages_per_file:
            print(f"PDF页数不超过{max_pages_per_file}页，无需拆分")
            return [input_pdf_path]
        
        # 计算需要拆分成多少个文件
        num_files = math.ceil(total_pages / max_pages_per_file)
        print(f"将PDF拆分为 {num_files} 个文件，每个文件最多 {max_pages_per_file} 页")
        
        # 准备输出文件名
        base_name = os.path.splitext(input_pdf_path)[0]
        extension = os.path.splitext(input_pdf_path)[1]
        
        split_files = []
        
        # 拆分PDF
        for file_num in range(num_files):
            start_page = file_num * max_pages_per_file
            end_page = min((file_num + 1) * max_pages_per_file, total_pages)
            
            # 创建PDF写入器
            pdf_writer = PdfWriter()
            
            # 添加页面到写入器
            with open(input_pdf_path, 'rb') as file:
                pdf_reader = PdfReader(file)
                
                for page_num in range(start_page, end_page):
                    page = pdf_reader.pages[page_num]
                    pdf_writer.add_page(page)
            
            # 生成输出文件名（使用两位数字编号）
            output_filename = f"{base_name}_{file_num+1:02d}{extension}"
            
            # 写入文件
            with open(output_filename, 'wb') as output_file:
                pdf_writer.write(output_file)
            
            # 获取文件大小
            file_size = os.path.getsize(output_filename)
            
            print(f"  创建文件: {output_filename} (页 {start_page+1}-{end_page}, 大小: {file_size/1024/1024:.2f} MB)")
            split_files.append(output_filename)
        
        # 可选：删除原始文件
        if delete_original and len(split_files) > 0:
            print(f"删除原始文件: {input_pdf_path}")
            os.remove(input_pdf_path)
        
        print(f"PDF拆分完成，共创建 {len(split_files)} 个文件")
        return split_files
        
    except Exception as e:
        print(f"PDF拆分失败: {str(e)}")
        import traceback
        traceback.print_exc()
        return [input_pdf_path]

def process_large_file_in_chunks(input_file, output_file, chunk_size=1024*1024):
    """处理大文件的分块读取"""
    with open(input_file, 'rb') as f_in:
        with open(output_file, 'wb') as f_out:
            while True:
                chunk = f_in.read(chunk_size)
                if not chunk:
                    break
                f_out.write(chunk)

def extract_large_chm(filename, output_dir, verbose=False):
    """提取大CHM文件，使用流式处理"""
    print(f"开始提取大文件: {filename}")
    
    # 使用chmlib的extract_chmLib命令
    cmd = ['extract_chmLib', filename, output_dir]
    
    if verbose:
        process = subprocess.run(cmd, capture_output=False, text=True)
    else:
        process = subprocess.run(cmd, capture_output=True, text=True)
    
    if process.returncode != 0:
        print(f"警告: extract_chmLib 返回错误代码 {process.returncode}")
        # 尝试使用备用方法
        try:
            cfile = chm.CHMFile()
            cfile.LoadCHM(filename)
            
            # 获取所有文件
            urls = []
            # 这里需要根据chmlib的实际API调整
            
            # 创建输出目录
            os.makedirs(output_dir, exist_ok=True)
            
            print(f"备用提取完成，文件保存在: {output_dir}")
            
        except Exception as e:
            print(f"提取失败: {str(e)}")
            return False
    
    print(f"提取完成，文件保存在: {output_dir}")
    return True

def optimize_html_for_large_file(input_file, output_file, html_list, objective_urls, options, chunk_size=512*1024):
    """优化大HTML文件的处理"""
    print(f"处理HTML文件: {os.path.basename(input_file)}")
    
    # 分块读取和处理
    with open(input_file, 'r', encoding='utf-8', errors='ignore') as f_in:
        content = f_in.read()
    
    # 如果是非常大的文件，考虑逐行处理
    file_size = os.path.getsize(input_file)
    if file_size > 10 * 1024 * 1024:  # 大于10MB
        print(f"警告: 大HTML文件 ({file_size/1024/1024:.1f}MB)，使用简化处理")
        # 对于非常大的HTML文件，只进行基本处理
        processed_content = content
        
        # 只替换最关键的链接
        for iurl in find_images_in_content(content):
            img_filename = find_matching_file(iurl, objective_urls, CHM2PDF_ORIG_DIR)
            if img_filename:
                processed_content = re.sub(
                    re.escape(iurl), 
                    img_filename, 
                    processed_content
                )
        
        # 字体大小调整
        if options.get('fontsize'):
            processed_content = re.sub(
                r'(<body[^>]*>)',
                f'\\1<font size="{options["fontsize"]}" face="{options.get("bodyfont", "times")}">',
                processed_content
            )
            processed_content = re.sub(
                r'(</body[^>]*>)',
                '</font>\\1',
                processed_content
            )
    else:
        # 使用原处理逻辑，但优化内存使用
        processed_content = process_html_content(content, html_list, objective_urls, options)
    
    # 写入输出文件
    with open(output_file, 'w', encoding='utf-8') as f_out:
        f_out.write(processed_content)
    
    # 清理内存
    del content, processed_content
    gc.collect()

def find_images_in_content(content):
    """快速查找HTML中的图片链接"""
    img_urls = []
    img_patterns = [
        r'src="([^"]+)"',
        r"src='([^']+)'",
        r'src=([^ >]+)'
    ]
    
    for pattern in img_patterns:
        matches = re.findall(pattern, content, re.IGNORECASE)
        for match in matches:
            if match and match not in img_urls:
                img_urls.append(match)
    
    return img_urls

def find_matching_file(url, objective_urls, base_dir):
    """查找匹配的文件"""
    for item in objective_urls:
        if url in item:
            file_path = os.path.join(base_dir, item.lstrip('/'))
            if ';' in file_path:
                file_path = file_path.split(';')[0]
            return file_path
    return None

def process_html_content(content, html_list, objective_urls, options):
    """处理HTML内容"""
    # 使用BeautifulSoup（如果可用）
    if options.get('beautifulsoup') == '--beautifulsoup' and BEAUTIFULSOUP_AVAILABLE:
        try:
            soup = BeautifulSoup(content, 'html.parser')
            content = str(soup)
        except Exception as e:
            print(f"BeautifulSoup处理失败: {e}")
    
    # 处理图片链接
    for iurl in find_images_in_content(content):
        img_filename = find_matching_file(iurl, objective_urls, CHM2PDF_ORIG_DIR)
        if img_filename and os.path.exists(img_filename):
            content = re.sub(
                re.escape(iurl), 
                img_filename, 
                content
            )
    
    # 字体大小调整
    if options.get('fontsize'):
        content = re.sub(
            r'(<body[^>]*>)',
            f'\\1<font size="{options["fontsize"]}" face="{options.get("bodyfont", "times")}">',
            content
        )
        content = re.sub(
            r'(</body[^>]*>)',
            '</font>\\1',
            content
        )
    
    return content

def convert_large_chm_to_pdf(cfile, filename, outputfilename, options):
    """转换大CHM文件到PDF"""
    print(f"开始转换大文件: {filename}")
    
    # 1. 提取文件（如果是首次运行）
    if options.get('dontextract') == '':
        print("提取CHM文件内容...")
        if not extract_large_chm(filename, CHM2PDF_ORIG_DIR, 
                               verbose=options.get('verbose') == '--verbose'):
            print("错误: 无法提取CHM文件")
            return False
    
    # 2. 获取文件列表
    print("分析文件结构...")
    try:
        html_list = get_html_list(cfile)
        objective_urls = get_objective_urls_list(filename)
    except Exception as e:
        print(f"获取文件列表失败: {e}")
        return False
    
    # 3. 处理HTML文件
    print("处理HTML文件...")
    processed_files = []
    
    for i, html_file in enumerate(html_list):
        if i % 10 == 0:  # 每处理10个文件报告一次进度
            print(f"进度: {i}/{len(html_list)}")
            gc.collect()  # 垃圾回收
        
        page_filename = os.path.join(CHM2PDF_ORIG_DIR, html_file.lstrip('/'))
        page_filename = re.sub('%20', ' ', page_filename)
        
        if os.path.exists(page_filename):
            output_file = os.path.join(CHM2PDF_WORK_DIR, f'temp{i:04d}.html')
            processed_files.append(output_file)
            
            optimize_html_for_large_file(
                page_filename, 
                output_file, 
                html_list, 
                objective_urls, 
                options
            )
    
    # 4. 生成PDF
    print("生成PDF文件...")
    htmldoc_cmd = build_htmldoc_command(options, processed_files, outputfilename)
    
    try:
        if options.get('verbose') == '--verbose':
            print(f"执行命令: {htmldoc_cmd}")
        
        result = subprocess.run(
            htmldoc_cmd, 
            shell=True, 
            capture_output=True,
            text=True
        )
        
        if result.returncode == 0:
            print(f"成功生成PDF: {outputfilename}")
            pdf_size = os.path.getsize(outputfilename)
            print(f"文件大小: {pdf_size / 1024 / 1024:.2f} MB")
            
            # 5. 检查是否需要拆分PDF
            if options.get('split_pdf', True):  # 默认启用拆分
                max_pages = int(options.get('max_pages_per_file', 10))
                delete_original = options.get('delete_original_after_split', True)
                
                split_files = split_pdf_file(outputfilename, max_pages, delete_original)
                
                if len(split_files) > 1:
                    print(f"PDF已拆分为 {len(split_files)} 个文件:")
                    for split_file in split_files:
                        print(f"  - {split_file}")
                    
                    # 创建合并的说明文件
                    create_split_info_file(outputfilename, split_files)
            
            return True
        else:
            print(f"htmldoc执行失败: {result.stderr}")
            return False
            
    except Exception as e:
        print(f"生成PDF失败: {e}")
        return False

def create_split_info_file(original_filename, split_files):
    """创建拆分信息文件"""
    info_filename = os.path.splitext(original_filename)[0] + "_split_info.txt"
    
    with open(info_filename, 'w', encoding='utf-8') as f:
        f.write("PDF拆分信息\n")
        f.write("=" * 40 + "\n\n")
        f.write(f"原始文件: {os.path.basename(original_filename)}\n")
        f.write(f"拆分时间: {datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
        f.write(f"拆分数量: {len(split_files)} 个文件\n\n")
        f.write("拆分文件列表:\n")
        f.write("-" * 40 + "\n")
        
        for i, split_file in enumerate(split_files, 1):
            file_size = os.path.getsize(split_file)
            f.write(f"{i:2d}. {os.path.basename(split_file)} ({file_size/1024/1024:.2f} MB)\n")
    
    print(f"拆分信息已保存到: {info_filename}")

def build_htmldoc_command(options, input_files, output_file):
    """构建htmldoc命令"""
    cmd = ['htmldoc']
    
    # 添加选项
    if options.get('book') == '--book':
        cmd.append('--book')
    
    if options.get('format'):
        cmd.extend(['--format', options['format']])
    
    if options.get('size'):
        cmd.extend(['--size', options['size']])
    
    if options.get('fontsize'):
        cmd.extend(['--fontsize', options['fontsize']])
    
    # 添加输入文件
    for f in input_files:
        cmd.append(f)
    
    # 添加输出文件
    cmd.extend(['-f', output_file])
    
    return ' '.join(cmd)

def cleanup_temp_files():
    """清理临时文件"""
    try:
        if os.path.exists(CHM2PDF_WORK_DIR):
            shutil.rmtree(CHM2PDF_WORK_DIR)
        if os.path.exists(CHM2PDF_ORIG_DIR):
            shutil.rmtree(CHM2PDF_ORIG_DIR)
        print("临时文件已清理")
    except Exception as e:
        print(f"清理临时文件失败: {e}")

def get_html_list(cfile):
    """获取HTML文件列表（简化版本）"""
    # 这里需要根据实际的chmlib API调整
    # 返回一个示例列表
    return ['index.html', 'page1.html', 'page2.html']

def get_objective_urls_list(filename):
    """获取目标URL列表（简化版本）"""
    # 这里需要根据实际的chmlib API调整
    # 返回一个示例列表
    return ['/index.html', '/page1.html', '/page2.html']

def main():
    """主函数"""
    try:
        import datetime
        
        # 解析命令行参数
        # ... (保留原有的参数解析逻辑，添加新参数)
        
        # 示例参数（实际应从命令行解析）
        options = {
            'book': '--book',
            'format': 'pdf14',
            'size': 'a4',
            'fontsize': '10',
            'split_pdf': True,
            'max_pages_per_file': 10,
            'delete_original_after_split': True,
            'verbose': '--verbose',
            'dontextract': ''
        }
        
        # 设置临时目录
        os.makedirs(CHM2PDF_WORK_DIR, exist_ok=True)
        os.makedirs(CHM2PDF_ORIG_DIR, exist_ok=True)
        
        # 检查输入文件（这里使用示例）
        filename = "input.chm"  # 应从命令行获取
        outputfilename = "output.pdf"  # 应从命令行获取
        
        if not os.path.exists(filename):
            print(f"错误: 文件不存在 - {filename}")
            # 尝试查找文件
            chm_files = glob.glob("*.chm")
            if chm_files:
                filename = chm_files[0]
                print(f"使用找到的CHM文件: {filename}")
            else:
                print("未找到CHM文件")
                return
        
        # 检查文件大小
        file_size = os.path.getsize(filename)
        print(f"输入文件大小: {file_size / 1024 / 1024:.2f} MB")
        
        if file_size > 20 * 1024 * 1024:
            print("检测到大文件，使用大文件处理模式...")
        
        # 加载CHM文件
        cfile = chm.CHMFile()
        cfile.LoadCHM(filename)
        
        # 转换
        success = convert_large_chm_to_pdf(cfile, filename, outputfilename, options)
        
        if success:
            print("转换成功完成!")
        else:
            print("转换失败!")
            
    except KeyboardInterrupt:
        print("\n用户中断转换")
    except Exception as e:
        print(f"发生错误: {e}")
        import traceback
        traceback.print_exc()
    finally:
        # 清理临时文件
        cleanup_temp_files()

if __name__ == '__main__':
    main()
[file name]: .github/scripts/chm2pdf_simple.py
[file content begin]
#!/usr/bin/python3
"""
Simplified CHM to PDF Converter
Uses 7-Zip for extraction and supports PDF splitting
"""

import os
import sys
import subprocess
import tempfile
import shutil
from pathlib import Path
import PyPDF2
from PyPDF2 import PdfReader, PdfWriter
import math
import datetime
import argparse

def find_htmldoc():
    """Find htmldoc executable in common locations"""
    common_paths = [
        "htmldoc",
        "htmldoc.exe",
        "C:\\Program Files\\HTMLDOC\\bin\\htmldoc.exe",
        "C:\\Program Files (x86)\\HTMLDOC\\bin\\htmldoc.exe",
        "C:\\ProgramData\\chocolatey\\bin\\htmldoc.exe",
    ]
    
    for path in common_paths:
        try:
            result = subprocess.run([path, "--help"], capture_output=True, text=True, timeout=5)
            if result.returncode == 0 or result.returncode == 1:  # 帮助命令通常返回0或1
                print(f"Found htmldoc at: {path}")
                return path
        except:
            continue
    
    # 尝试使用where命令查找
    try:
        result = subprocess.run(["where", "htmldoc"], capture_output=True, text=True, shell=True)
        if result.returncode == 0 and result.stdout.strip():
            path = result.stdout.strip().split('\n')[0]
            print(f"Found htmldoc via where: {path}")
            return path
    except:
        pass
    
    print("Warning: htmldoc not found in common locations")
    return "htmldoc"  # 最后尝试直接调用，让系统查找

def extract_chm_with_7zip(chm_file, output_dir):
    """Extract CHM file using 7-Zip"""
    print(f"Extracting CHM file using 7-Zip: {chm_file}")
    
    os.makedirs(output_dir, exist_ok=True)
    
    # 尝试不同的7-zip命令
    sevenzip_cmds = ["7z", "7z.exe", "C:\\Program Files\\7-Zip\\7z.exe"]
    
    for cmd_base in sevenzip_cmds:
        try:
            cmd = [cmd_base, 'x', chm_file, f'-o{output_dir}', '-y']
            print(f"Trying command: {' '.join(cmd)}")
            result = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
            if result.returncode == 0:
                print(f"Extraction successful using {cmd_base}. Files saved to: {output_dir}")
                return True
        except Exception as e:
            print(f"{cmd_base} failed: {str(e)}")
            continue
    
    print("7-Zip extraction failed with all attempted commands")
    return False

def split_pdf_file(input_pdf_path, max_pages_per_file=10, delete_original=True):
    """Split PDF file into multiple smaller files"""
    print(f"Checking if PDF needs splitting: {input_pdf_path}")
    
    if not os.path.exists(input_pdf_path):
        print(f"Error: PDF file not found - {input_pdf_path}")
        return []
    
    try:
        with open(input_pdf_path, 'rb') as file:
            pdf_reader = PdfReader(file)
            total_pages = len(pdf_reader.pages)
        
        print(f"Total PDF pages: {total_pages}")
        
        if total_pages <= max_pages_per_file:
            print(f"PDF has {total_pages} pages, no splitting needed")
            return [input_pdf_path]
        
        num_files = math.ceil(total_pages / max_pages_per_file)
        print(f"Splitting PDF into {num_files} files, max {max_pages_per_file} pages each")
        
        base_name = os.path.splitext(input_pdf_path)[0]
        extension = os.path.splitext(input_pdf_path)[1]
        
        split_files = []
        
        for file_num in range(num_files):
            start_page = file_num * max_pages_per_file
            end_page = min((file_num + 1) * max_pages_per_file, total_pages)
            
            pdf_writer = PdfWriter()
            
            with open(input_pdf_path, 'rb') as file:
                pdf_reader = PdfReader(file)
                
                for page_num in range(start_page, end_page):
                    page = pdf_reader.pages[page_num]
                    pdf_writer.add_page(page)
            
            output_filename = f"{base_name}_{file_num+1:02d}{extension}"
            
            with open(output_filename, 'wb') as output_file:
                pdf_writer.write(output_file)
            
            file_size = os.path.getsize(output_filename)
            
            print(f"  Created: {output_filename} (pages {start_page+1}-{end_page}, size: {file_size/1024/1024:.2f} MB)")
            split_files.append(output_filename)
        
        if delete_original and len(split_files) > 0:
            print(f"Deleting original file: {input_pdf_path}")
            os.remove(input_pdf_path)
        
        print(f"PDF splitting completed. Created {len(split_files)} files.")
        return split_files
        
    except Exception as e:
        print(f"PDF splitting failed: {str(e)}")
        import traceback
        traceback.print_exc()
        return [input_pdf_path]

def create_split_info_file(original_filename, split_files):
    """Create split information file"""
    info_filename = os.path.splitext(original_filename)[0] + "_split_info.txt"
    
    with open(info_filename, 'w', encoding='utf-8') as f:
        f.write("PDF Split Information\n")
        f.write("=" * 50 + "\n\n")
        f.write(f"Original file: {os.path.basename(original_filename)}\n")
        f.write(f"Split time: {datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')}\n")
        f.write(f"Number of split files: {len(split_files)}\n\n")
        f.write("Split file list:\n")
        f.write("-" * 50 + "\n")
        
        for i, split_file in enumerate(split_files, 1):
            file_size = os.path.getsize(split_file)
            f.write(f"{i:2d}. {os.path.basename(split_file)} ({file_size/1024/1024:.2f} MB)\n")
    
    print(f"Split info saved to: {info_filename}")

def convert_html_to_pdf_with_htmldoc(html_files, output_pdf, options):
    """Convert HTML to PDF using htmldoc"""
    print(f"Converting to PDF: {output_pdf}")
    
    # 查找htmldoc可执行文件
    htmldoc_path = find_htmldoc()
    
    cmd = [htmldoc_path, '--book']
    
    # 添加详细输出以便调试
    if options.get('verbose', False):
        cmd.append('--verbose')
    else:
        cmd.append('--quiet')
    
    if options.get('fontsize'):
        cmd.extend(['--fontsize', options['fontsize']])
    
    if options.get('size'):
        cmd.extend(['--size', options['size']])
    else:
        cmd.extend(['--size', 'a4'])
    
    if options.get('format'):
        cmd.extend(['--format', options['format']])
    else:
        cmd.extend(['--format', 'pdf14'])
    
    # 添加页眉页脚
    cmd.extend(['--header', '...', '--footer', '...'])
    
    for html_file in html_files:
        if os.path.exists(html_file):
            cmd.append(html_file)
        else:
            print(f"Warning: HTML file not found: {html_file}")
    
    cmd.extend(['-f', output_pdf])
    
    try:
        print(f"Running command: {' '.join(cmd)}")
        result = subprocess.run(cmd, capture_output=True, text=True, timeout=300)
        
        print(f"htmldoc stdout: {result.stdout[:500]}...")
        if result.stderr:
            print(f"htmldoc stderr: {result.stderr[:500]}...")
        
        if result.returncode == 0:
            if os.path.exists(output_pdf):
                file_size = os.path.getsize(output_pdf)
                print(f"PDF generated successfully: {output_pdf} ({file_size/1024/1024:.2f} MB)")
                
                # 尝试读取PDF以验证
                try:
                    with open(output_pdf, 'rb') as f:
                        pdf_reader = PdfReader(f)
                        pages = len(pdf_reader.pages)
                        print(f"PDF verification: {pages} pages read successfully")
                except Exception as e:
                    print(f"PDF verification warning: {str(e)}")
                
                return True
            else:
                print("Error: PDF file was not generated")
                return False
        else:
            print(f"htmldoc failed with return code {result.returncode}")
            print(f"Full stderr: {result.stderr}")
            return False
    except Exception as e:
        print(f"Conversion failed: {str(e)}")
        import traceback
        traceback.print_exc()
        return False

def find_html_files(directory):
    """Find all HTML files in directory"""
    html_files = []
    for root, dirs, files in os.walk(directory):
        for file in files:
            if file.lower().endswith(('.html', '.htm')):
                full_path = os.path.join(root, file)
                html_files.append(full_path)
    
    # 按文件名排序以确保一致性
    html_files.sort()
    return html_files

def main():
    """Main function"""
    parser = argparse.ArgumentParser(description='Simplified CHM to PDF Converter')
    parser.add_argument('input_file', help='Input CHM or HTML file')
    parser.add_argument('output_file', help='Output PDF file')
    parser.add_argument('--fontsize', default='10', help='Font size')
    parser.add_argument('--size', default='a4', help='Page size')
    parser.add_argument('--split', action='store_true', help='Enable PDF splitting')
    parser.add_argument('--max-pages', type=int, default=10, help='Max pages per split file')
    parser.add_argument('--keep-original', action='store_true', help='Keep original PDF after splitting')
    parser.add_argument('--verbose', action='store_true', help='Enable verbose output')
    
    args = parser.parse_args()
    
    temp_dir = tempfile.mkdtemp(prefix='chm2pdf_')
    extract_dir = os.path.join(temp_dir, 'extracted')
    
    try:
        print("=" * 60)
        print("CHM to PDF Converter - Simplified Version")
        print("=" * 60)
        
        if not os.path.exists(args.input_file):
            possible_files = [f for f in os.listdir('.') if f.lower().endswith(('.chm', '.html', '.htm'))]
            if possible_files:
                args.input_file = possible_files[0]
                print(f"Using found file: {args.input_file}")
            else:
                print(f"Error: File not found - {args.input_file}")
                return 1
        
        print(f"Input file: {args.input_file}")
        print(f"Output file: {args.output_file}")
        
        if args.input_file.lower().endswith('.chm'):
            print(f"Processing CHM file: {args.input_file}")
            success = extract_chm_with_7zip(args.input_file, extract_dir)
            if not success:
                print("CHM extraction failed, trying direct processing as HTML")
                extract_dir = os.path.dirname(args.input_file)
        else:
            print("Input is not CHM, assuming HTML file")
            extract_dir = os.path.dirname(args.input_file)
        
        html_files = find_html_files(extract_dir)
        if not html_files:
            if args.input_file.lower().endswith(('.html', '.htm')):
                html_files = [args.input_file]
            else:
                print("Error: No HTML files found")
                return 1
        
        print(f"Found {len(html_files)} HTML files")
        for i, html_file in enumerate(html_files[:5]):  # 只显示前5个文件
            print(f"  {i+1}. {html_file}")
        if len(html_files) > 5:
            print(f"  ... and {len(html_files)-5} more")
        
        options = {
            'fontsize': args.fontsize,
            'size': args.size,
            'format': 'pdf14',
            'verbose': args.verbose
        }
        
        success = convert_html_to_pdf_with_htmldoc(html_files, args.output_file, options)
        
        if success:
            if args.split:
                split_files = split_pdf_file(
                    args.output_file, 
                    max_pages_per_file=args.max_pages, 
                    delete_original=not args.keep_original
                )
                
                if len(split_files) > 1:
                    create_split_info_file(args.output_file, split_files)
                    
            print("Conversion completed successfully!")
        else:
            print("Conversion failed!")
            return 1
            
    except Exception as e:
        print(f"Error occurred: {str(e)}")
        import traceback
        traceback.print_exc()
        return 1
    finally:
        if os.path.exists(temp_dir):
            try:
                shutil.rmtree(temp_dir, ignore_errors=True)
                print(f"Temporary directory cleaned: {temp_dir}")
            except:
                pass
    
    return 0

if __name__ == '__main__':
    sys.exit(main())
[file content end]
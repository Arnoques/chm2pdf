[file name]: .github/scripts/run-conversion.ps1
[file content begin]
param(
    [string]$input_filename = "output",
    [string]$fontsize = "10",
    [string]$pagesize = "a4",
    [string]$enable_split = "true",
    [int]$max_pages_per_file = 10,
    [string]$keep_original = "false",
    [switch]$verbose = $false
)

Write-Host "Starting CHM to PDF conversion..." -ForegroundColor Green
Write-Host "==========================================" -ForegroundColor Cyan

# 确定输入文件
$input_file = ""

# 首先查找CHM文件
if (Test-Path "input.chm") {
    $input_file = "input.chm"
    Write-Host "Found CHM file: input.chm" -ForegroundColor Green
} elseif (Test-Path "input.html") {
    $input_file = "input.html"
    Write-Host "Found HTML file: input.html" -ForegroundColor Green
} else {
    # 查找任何CHM或HTML文件
    $chm_files = Get-ChildItem -Filter "*.chm"
    $html_files = Get-ChildItem -Filter "*.html"
    
    if ($chm_files.Count -gt 0) {
        $input_file = $chm_files[0].Name
        Write-Host "Found CHM file: $input_file" -ForegroundColor Green
    } elseif ($html_files.Count -gt 0) {
        $input_file = $html_files[0].Name
        Write-Host "Found HTML file: $input_file" -ForegroundColor Green
    }
}

if (-not $input_file) {
    Write-Host "Error: No input file found" -ForegroundColor Red
    Write-Host "Current directory contents:" -ForegroundColor Yellow
    Get-ChildItem
    exit 1
}

$output_file = "$input_filename.pdf"

Write-Host "Input file: $input_file" -ForegroundColor Cyan
Write-Host "Output file: $output_file" -ForegroundColor Cyan
Write-Host "Font size: $fontsize" -ForegroundColor Cyan
Write-Host "Page size: $pagesize" -ForegroundColor Cyan
Write-Host "PDF splitting: $enable_split" -ForegroundColor Cyan
if ($enable_split -eq "true") {
    Write-Host "Max pages per file: $max_pages_per_file" -ForegroundColor Cyan
    Write-Host "Keep original: $keep_original" -ForegroundColor Cyan
}

# 创建日志文件
$log_file = "conversion_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
Start-Transcript -Path $log_file -Append

# 构建命令行参数
$cmd_args = "python .\.github\scripts\chm2pdf_simple.py `"$input_file`" `"$output_file`" --fontsize $fontsize --size $pagesize"

if ($verbose) {
    $cmd_args += " --verbose"
}

# 添加拆分选项
if ($enable_split -eq "true") {
    $cmd_args += " --split --max-pages $max_pages_per_file"
    if ($keep_original -eq "false") {
        $cmd_args += " --delete-original"
    } else {
        $cmd_args += " --keep-original"
    }
}

Write-Host "`nRunning command: $cmd_args" -ForegroundColor Yellow
Write-Host ""

# 运行转换
$startTime = Get-Date
Invoke-Expression $cmd_args
$conversionResult = $LASTEXITCODE
$endTime = Get-Date
$duration = $endTime - $startTime

Stop-Transcript

Write-Host ""
Write-Host "Conversion completed in: $($duration.TotalSeconds.ToString('0.0')) seconds" -ForegroundColor Cyan

# 检查结果
$pdf_files = Get-ChildItem -Filter "*.pdf"
if ($pdf_files.Count -gt 0) {
    Write-Host "`n✅ PDF files generated:" -ForegroundColor Green
    foreach ($pdf in $pdf_files) {
        $size = $pdf.Length / 1MB
        Write-Host "  📄 $($pdf.Name) ($($size.ToString('0.00')) MB)" -ForegroundColor Green
        
        # 尝试获取PDF页数
        try {
            $pdfInfo = python -c "from PyPDF2 import PdfReader; r = PdfReader('$($pdf.Name)'); print(f'    Pages: {len(r.pages)}')"
            Write-Host $pdfInfo -ForegroundColor Cyan
        } catch {
            Write-Host "    (Page count not available)" -ForegroundColor Yellow
        }
    }
    
    # 显示拆分信息
    $info_files = Get-ChildItem -Filter "*_split_info.txt"
    if ($info_files.Count -gt 0) {
        Write-Host "`n📋 Split information files:" -ForegroundColor Cyan
        foreach ($info in $info_files) {
            Write-Host "  📄 $($info.Name)" -ForegroundColor Cyan
            Write-Host "  ---" -ForegroundColor Gray
            Get-Content $info | Select-Object -First 15
            Write-Host ""
        }
    }
    
    Write-Host "`nLog file: $log_file" -ForegroundColor Gray
    exit 0
} else {
    Write-Host "`n❌ Error: No PDF files were generated" -ForegroundColor Red
    Write-Host "Current directory contents:" -ForegroundColor Yellow
    Get-ChildItem
    Write-Host "`nLog file: $log_file" -ForegroundColor Gray
    exit 1
}
[file content end]
[file name]: .github/scripts/setup-environment.ps1
[file content begin]
param(
    [string]$chm_url = ""
)

Write-Host "Setting up conversion environment..." -ForegroundColor Green

# 创建测试HTML文件（无论是否有URL都创建，作为后备）
Write-Host "Creating test HTML file..." -ForegroundColor Cyan

# 创建简单的HTML文件
$htmlContent = @'
<!DOCTYPE html>
<html>
<head>
    <title>Test CHM to PDF Conversion</title>
    <meta charset="UTF-8">
    <style>
        body {
            font-family: Arial, sans-serif;
            margin: 40px;
            line-height: 1.6;
        }
        h1 { color: #333; }
        h2 { color: #555; }
        ul { margin-left: 20px; }
        .page-break {
            page-break-before: always;
            margin-top: 50px;
            padding-top: 50px;
            border-top: 1px solid #ccc;
        }
    </style>
</head>
<body>
    <h1>Test Document for PDF Conversion</h1>
    <p>This is a test document to verify the CHM to PDF conversion workflow.</p>
    <p>If everything is working correctly, this document will be converted to a PDF file.</p>
    
    <h2>Table of Contents</h2>
    <ul>
        <li><a href="#section1">Introduction</a></li>
        <li><a href="#section2">Features</a></li>
        <li><a href="#section3">Usage Examples</a></li>
        <li><a href="#section4">Conclusion</a></li>
    </ul>
    
    <div class="page-break" id="section1">
        <h2>Introduction</h2>
        <p>This section demonstrates how the PDF conversion handles multiple pages and formatting.</p>
        <p>The document contains various elements to test the conversion process:</p>
        <ul>
            <li>Headings at different levels</li>
            <li>Paragraphs with text</li>
            <li>Lists (both ordered and unordered)</li>
            <li>Page breaks</li>
            <li>Links and formatting</li>
        </ul>
    </div>
    
    <div class="page-break" id="section2">
        <h2>Features</h2>
        <p>The PDF conversion tool includes the following features:</p>
        <ol>
            <li><strong>Automatic PDF splitting</strong> - When the PDF exceeds 10 pages, it automatically splits into multiple files</li>
            <li><strong>Custom font sizes</strong> - Adjustable font size for better readability</li>
            <li><strong>Multiple page sizes</strong> - Support for A4, Letter, and other standard sizes</li>
            <li><strong>HTML to PDF conversion</strong> - Converts HTML files directly to PDF</li>
            <li><strong>7-Zip integration</strong> - Extracts CHM files without external dependencies</li>
        </ol>
        
        <p>This ensures that the converted PDF files are:</p>
        <ul>
            <li>Well-formatted and readable</li>
            <li>Properly paginated</li>
            <li>Searchable (text is preserved)</li>
            <li>Suitable for printing or digital distribution</li>
        </ul>
    </div>
    
    <div class="page-break" id="section3">
        <h2>Usage Examples</h2>
        <h3>Basic Conversion</h3>
        <p>To convert an HTML file to PDF:</p>
        <pre><code>python chm2pdf_simple.py input.html output.pdf</code></pre>
        
        <h3>With PDF Splitting</h3>
        <p>To convert with automatic PDF splitting:</p>
        <pre><code>python chm2pdf_simple.py input.html output.pdf --split --max-pages 5</code></pre>
        
        <h3>Custom Font Size</h3>
        <p>To adjust the font size:</p>
        <pre><code>python chm2pdf_simple.py input.html output.pdf --fontsize 12</code></pre>
    </div>
    
    <div class="page-break" id="section4">
        <h2>Conclusion</h2>
        <p>This test document demonstrates the capabilities of the PDF conversion workflow.</p>
        <p>If you can read this in a PDF file, the conversion was successful!</p>
        
        <h3>Notes:</h3>
        <ul>
            <li>The PDF should maintain all formatting and structure</li>
            <li>Page breaks should be preserved</li>
            <li>Links and lists should be properly rendered</li>
            <li>If the document is long enough, it should be split into multiple PDF files</li>
        </ul>
        
        <p><em>Thank you for testing the PDF conversion workflow!</em></p>
    </div>
</body>
</html>
'@

$htmlContent | Out-File -FilePath "test.html" -Encoding UTF8
Copy-Item "test.html" "input.html"
Write-Host "Test HTML file created: test.html (also saved as input.html)" -ForegroundColor Green

# 如果有URL，尝试下载CHM文件
if ($chm_url -ne "" -and $chm_url -ne "''") {
    Write-Host "Attempting to download CHM file from: $chm_url" -ForegroundColor Cyan
    try {
        $downloaded = $false
        
        # 方法1: 使用Invoke-WebRequest
        try {
            Invoke-WebRequest -Uri $chm_url -OutFile "input.chm" -UserAgent "Mozilla/5.0"
            if (Test-Path "input.chm") {
                $file_size = (Get-Item "input.chm").Length
                Write-Host "Download successful via Invoke-WebRequest. File size: $($file_size / 1MB) MB" -ForegroundColor Green
                $downloaded = $true
            }
        } catch {
            Write-Host "Invoke-WebRequest failed: $_" -ForegroundColor Yellow
        }
        
        # 方法2: 使用wget（如果可用）
        if (-not $downloaded) {
            try {
                wget $chm_url -O "input.chm"
                if (Test-Path "input.chm") {
                    $file_size = (Get-Item "input.chm").Length
                    Write-Host "Download successful via wget. File size: $($file_size / 1MB) MB" -ForegroundColor Green
                    $downloaded = $true
                }
            } catch {
                Write-Host "wget failed: $_" -ForegroundColor Yellow
            }
        }
        
        if (-not $downloaded) {
            Write-Host "CHM download failed, will use HTML file instead" -ForegroundColor Yellow
        }
    } catch {
        Write-Host "Download error: $_" -ForegroundColor Red
        Write-Host "Will use HTML file instead" -ForegroundColor Yellow
    }
}

Write-Host "Environment setup completed!" -ForegroundColor Green
[file content end]
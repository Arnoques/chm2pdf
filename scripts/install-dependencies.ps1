[file name]: .github/scripts/install-dependencies.ps1
[file content begin]
# 安装系统依赖
Write-Host "Installing system dependencies..." -ForegroundColor Green

# 安装必要的系统工具
# 安装7-Zip用于提取CHM文件
Write-Host "Installing 7-Zip..." -ForegroundColor Cyan
choco install 7zip -y --force --no-progress

# 安装htmldoc
Write-Host "Installing htmldoc..." -ForegroundColor Cyan
choco install htmldoc -y --force --no-progress

# 手动将htmldoc添加到PATH（如果Chocolatey没有自动添加）
$htmldocPath = "C:\Program Files\HTMLDOC\bin"
if (Test-Path $htmldocPath) {
    $env:PATH = "$htmldocPath;$env:PATH"
    echo "$htmldocPath" | Out-File -FilePath $env:GITHUB_PATH -Append
}

# 验证安装
Write-Host "`nVerifying installations..." -ForegroundColor Green
Write-Host "7-Zip version:" -ForegroundColor Yellow
try {
    7z | Select-Object -First 2
} catch {
    Write-Host "7-Zip verification failed: $_" -ForegroundColor Red
}

Write-Host "`nChecking htmldoc installation..." -ForegroundColor Yellow
$htmldocCommands = @("htmldoc", "htmldoc.exe")
foreach ($cmd in $htmldocCommands) {
    try {
        $result = Get-Command $cmd -ErrorAction Stop
        Write-Host "htmldoc found at: $($result.Source)" -ForegroundColor Green
        break
    } catch {
        # 继续尝试下一个命令
    }
}

# 如果找不到，尝试通过where命令查找
if (-not $result) {
    $whereResult = where.exe htmldoc 2>$null
    if ($whereResult) {
        Write-Host "htmldoc found via where: $whereResult" -ForegroundColor Green
    } else {
        Write-Host "Warning: htmldoc not found in common locations" -ForegroundColor Yellow
        # 列出PATH中的htmldoc
        Write-Host "Searching for htmldoc in PATH..."
        Get-Command htmldoc* -ErrorAction SilentlyContinue | ForEach-Object {
            Write-Host "Found: $($_.Source)" -ForegroundColor Cyan
        }
    }
}

Write-Host "`nSystem dependencies installation completed!" -ForegroundColor Green
[file content end]
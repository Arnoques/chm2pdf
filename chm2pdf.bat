@echo off
REM Windows批处理脚本用于运行CHM转PDF（带PDF拆分功能）

REM 检查Python
python --version >nul 2>&1
if errorlevel 1 (
    echo Python未安装或不在PATH中
    pause
    exit /b 1
)

REM 检查依赖
echo 检查Python依赖...
python -c "import chm" >nul 2>&1
if errorlevel 1 (
    echo 缺少pychm库，请运行: pip install pychm
)

python -c "import PyPDF2" >nul 2>&1
if errorlevel 1 (
    echo 缺少PyPDF2库，请运行: pip install PyPDF2
)

python -c "import psutil" >nul 2>&1
if errorlevel 1 (
    echo 缺少psutil库，请运行: pip install psutil
)

REM 显示帮助信息
if "%1"=="--help" (
    echo.
    echo CHM2PDF 转换工具 - 支持PDF自动拆分
    echo =====================================
    echo 用法: chm2pdf [选项] input.chm [output.pdf]
    echo.
    echo 选项:
    echo   --split             自动拆分PDF（超过10页时）
    echo   --max-pages N       设置每个PDF文件的最大页数（默认: 10）
    echo   --keep-original     拆分后保留原始PDF文件
    echo   --no-split          禁用PDF拆分
    echo   --fontsize N        设置字体大小（默认: 10）
    echo   --size SIZE         设置页面大小（letter, a4等，默认: a4）
    echo   --verbose           显示详细信息
    echo.
    echo 示例:
    echo   chm2pdf --split --max-pages 5 input.chm output.pdf
    echo   chm2pdf --no-split manual.chm
    echo.
    goto :end
)

REM 解析参数
set PYTHON_ARGS=%*
set SPLIT_ENABLED=--split-pdf
set MAX_PAGES=10
set KEEP_ORIGINAL=

:parse_args
if "%1"=="" goto :run_conversion

if "%1"=="--split" (
    set SPLIT_ENABLED=--split-pdf
    shift
    goto :parse_args
)

if "%1"=="--no-split" (
    set SPLIT_ENABLED=--no-split-pdf
    shift
    goto :parse_args
)

if "%1"=="--max-pages" (
    set MAX_PAGES=%2
    shift
    shift
    goto :parse_args
)

if "%1"=="--keep-original" (
    set KEEP_ORIGINAL=--keep-original
    shift
    goto :parse_args
)

if "%1"=="--fontsize" (
    set FONT_SIZE=%2
    shift
    shift
    goto :parse_args
)

if "%1"=="--size" (
    set PAGE_SIZE=%2
    shift
    shift
    goto :parse_args
)

if "%1"=="--verbose" (
    set VERBOSE=--verbose
    shift
    goto :parse_args
)

set INPUT_FILE=%1
shift
if not "%1"=="" set OUTPUT_FILE=%1

goto :parse_args

:run_conversion
echo.
echo 开始CHM转PDF转换...
echo 输入文件: %INPUT_FILE%
if defined OUTPUT_FILE (
    echo 输出文件: %OUTPUT_FILE%
)

REM 构建Python命令
set PYTHON_CMD=python chm2pdf_optimized.py --book --size a4

if defined FONT_SIZE (
    set PYTHON_CMD=%PYTHON_CMD% --fontsize %FONT_SIZE%
) else (
    set PYTHON_CMD=%PYTHON_CMD% --fontsize 10
)

if defined PAGE_SIZE (
    set PYTHON_CMD=%PYTHON_CMD% --size %PAGE_SIZE%
)

if defined VERBOSE (
    set PYTHON_CMD=%PYTHON_CMD% --verbose
)

if "%SPLIT_ENABLED%"=="--split-pdf" (
    echo PDF拆分已启用，最大页数: %MAX_PAGES%
    set PYTHON_CMD=%PYTHON_CMD% --split-pdf --max-pages %MAX_PAGES%
    if not defined KEEP_ORIGINAL (
        set PYTHON_CMD=%PYTHON_CMD% --delete-original
    )
) else (
    echo PDF拆分已禁用
)

set PYTHON_CMD=%PYTHON_CMD% %INPUT_FILE%
if defined OUTPUT_FILE (
    set PYTHON_CMD=%PYTHON_CMD% %OUTPUT_FILE%
)

echo.
echo 执行命令: %PYTHON_CMD%
echo.

REM 运行转换
%PYTHON_CMD%

if errorlevel 0 (
    echo.
    echo 转换成功完成!
    
    REM 显示生成的PDF文件
    echo.
    echo 生成的PDF文件:
    echo -----------------
    for %%f in (*.pdf) do (
        for /f "tokens=1 delims=:" %%a in ('python -c "import os; print(os.path.getsize('%%f') / 1024 / 1024)"') do (
            echo %%f (%%a MB)
        )
    )
    
    REM 检查是否有拆分信息文件
    if exist "*_split_info.txt" (
        echo.
        echo 拆分信息文件:
        echo -----------------
        for %%f in (*_split_info.txt) do (
            echo %%f
        )
    )
) else (
    echo.
    echo 转换失败!
)

:end
echo.
pause
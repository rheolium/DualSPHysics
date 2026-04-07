@echo off
setlocal enabledelayedexpansion

:: DualSPHysics Build Script
:: Usage: build.bat [gpu|cpu|both] [release|debug]
:: Default: gpu release

set BUILD_TYPE=%1
set BUILD_CONFIG=%2

if "%BUILD_TYPE%"=="" set BUILD_TYPE=gpu
if "%BUILD_CONFIG%"=="" set BUILD_CONFIG=release

:: Find MSBuild
set MSBUILD=
for %%v in (Professional Enterprise Community) do (
    if exist "C:\Program Files\Microsoft Visual Studio\2022\%%v\MSBuild\Current\Bin\MSBuild.exe" (
        set "MSBUILD=C:\Program Files\Microsoft Visual Studio\2022\%%v\MSBuild\Current\Bin\MSBuild.exe"
        goto :found_msbuild
    )
)

:: Try vswhere as fallback
for /f "usebackq tokens=*" %%i in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -requires Microsoft.Component.MSBuild -find MSBuild\**\Bin\MSBuild.exe 2^>nul`) do (
    set "MSBUILD=%%i"
    goto :found_msbuild
)

echo ERROR: Could not find MSBuild. Please install Visual Studio 2022.
exit /b 1

:found_msbuild
echo Using MSBuild: %MSBUILD%

:: Handle "both" option
if /i "%BUILD_TYPE%"=="both" (
    call :build_one gpu %BUILD_CONFIG%
    if !ERRORLEVEL! NEQ 0 exit /b !ERRORLEVEL!
    call :build_one cpu %BUILD_CONFIG%
    exit /b !ERRORLEVEL!
)

:: Single build
call :build_one %BUILD_TYPE% %BUILD_CONFIG%
exit /b %ERRORLEVEL%

:build_one
:: %1 = gpu or cpu, %2 = release or debug
if /i "%1"=="cpu" (
    set "SOLUTION=%~dp0src\VS\DualSPHysics5ReCpu_vs2022.sln"
    set "PROJECT_NAME=DualSPHysics CPU-only"
    if /i "%2"=="debug" (
        set CONFIG=DebugCPU
    ) else (
        set CONFIG=ReleaseCPU
    )
) else (
    set "SOLUTION=%~dp0src\VS\DualSPHysics5Re_vs2022.sln"
    set "PROJECT_NAME=DualSPHysics GPU"
    if /i "%2"=="debug" (
        set CONFIG=Debug
    ) else (
        set CONFIG=Release
    )
)

echo.
echo ========================================
echo Building %PROJECT_NAME% - %CONFIG%^|x64
echo ========================================
echo Solution: %SOLUTION%
echo.

"%MSBUILD%" "%SOLUTION%" /p:Configuration=%CONFIG% /p:Platform=x64 /m /v:minimal

if %ERRORLEVEL% EQU 0 (
    echo.
    echo %PROJECT_NAME% BUILD SUCCEEDED
    echo Output: %~dp0bin\windows\
) else (
    echo.
    echo %PROJECT_NAME% BUILD FAILED
)
exit /b %ERRORLEVEL%

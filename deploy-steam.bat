@echo off
setlocal EnableExtensions

set "script_dir=%~dp0"
if "%script_dir:~-1%"=="\" set "script_dir=%script_dir:~0,-1%"

set "config_path=%script_dir%\steam-deploy.config.json"
set "template_dir=%script_dir%\templates"
set "helper_ps1=%script_dir%\steam-deploy.internal.ps1"
set "working_dir=%script_dir%\.steam-deploy\generated"
set "app_build_file=%working_dir%\app_build_generated.vdf"

set "dry_run="
set "force_preview="
set "override_set_live="
set "override_desc="

:parse_args
if "%~1"=="" goto args_done
if /I "%~1"=="--dry-run" (
    set "dry_run=1"
    shift
    goto parse_args
)
if /I "%~1"=="--preview" (
    set "force_preview=1"
    shift
    goto parse_args
)
if /I "%~1"=="--set-live" (
    shift
    if "%~1"=="" (
        echo error: --set-live requires a branch name.
        exit /b 1
    )
    set "override_set_live=%~1"
    shift
    goto parse_args
)
if /I "%~1"=="--desc" (
    shift
    if "%~1"=="" (
        echo error: --desc requires a value.
        exit /b 1
    )
    set "override_desc=%~1"
    shift
    goto parse_args
)
if /I "%~1"=="--sdk-path" (
    shift
    if "%~1"=="" (
        echo error: --sdk-path requires a path value.
        exit /b 1
    )
    set "steamworks_sdk_path=%~1"
    shift
    goto parse_args
)
if /I "%~1"=="--help" goto show_help

echo error: unknown argument %~1
goto show_help

:args_done
if "%steamworks_sdk_path%"=="" set "steamworks_sdk_path=C:\apps\steamworks-sdk"

set "steamcmd_path=%steamworks_sdk_path%\tools\ContentBuilder\builder\steamcmd.exe"
if not exist "%config_path%" (
    echo error: config file not found at "%config_path%"
    exit /b 1
)
if not exist "%template_dir%\app_build.template.vdf" (
    echo error: template file missing: "%template_dir%\app_build.template.vdf"
    exit /b 1
)
if not exist "%template_dir%\depot_build.template.vdf" (
    echo error: template file missing: "%template_dir%\depot_build.template.vdf"
    exit /b 1
)
if not exist "%helper_ps1%" (
    echo error: helper script missing: "%helper_ps1%"
    exit /b 1
)
if not exist "%steamcmd_path%" (
    echo error: steamcmd.exe not found at "%steamcmd_path%"
    exit /b 1
)

set "effective_steam_username=%steam_username%"
if "%effective_steam_username%"=="" (
    for /f "usebackq delims=" %%I in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$cfg=Get-Content -LiteralPath \"%config_path%\" -Raw | ConvertFrom-Json; if ($cfg.steam_username) { [Console]::Out.Write($cfg.steam_username) }"`) do set "effective_steam_username=%%I"
)
set "effective_steam_password=%steam_password%"
if "%effective_steam_password%"=="" (
    for /f "usebackq delims=" %%I in (`powershell -NoProfile -ExecutionPolicy Bypass -Command "$cfg=Get-Content -LiteralPath \"%config_path%\" -Raw | ConvertFrom-Json; if ($cfg.steam_password) { [Console]::Out.Write($cfg.steam_password) }"`) do set "effective_steam_password=%%I"
)

if not defined dry_run (
    if "%effective_steam_username%"=="" (
        echo error: steam_username is required.
        echo set steam_username in steam-deploy.config.json or as an environment variable.
        exit /b 1
    )
    if "%effective_steam_password%"=="" (
        echo error: steam_password is required.
        echo set steam_password in steam-deploy.config.json or as an environment variable.
        exit /b 1
    )
)

if not exist "%working_dir%" mkdir "%working_dir%"

set "ps_args="
if defined dry_run set "ps_args=%ps_args% -DryRun"
if defined force_preview set "ps_args=%ps_args% -ForcePreview"
if defined override_set_live set "ps_args=%ps_args% -OverrideSetLive ""%override_set_live%"""
if defined override_desc set "ps_args=%ps_args% -OverrideDescription ""%override_desc%"""

powershell -NoProfile -ExecutionPolicy Bypass -File "%helper_ps1%" -ConfigPath "%config_path%" -TemplateDir "%template_dir%" -OutputDir "%working_dir%" -AppBuildFile "%app_build_file%" -GameRoot "%script_dir%"%ps_args%
if errorlevel 1 (
    echo error: failed to generate vdf files.
    exit /b 1
)

if defined dry_run (
    echo dry run complete. no upload executed.
    echo generated app build file: "%app_build_file%"
    exit /b 0
)

echo running steamcmd upload...
if "%steam_guard_code%"=="" (
    "%steamcmd_path%" +login "%effective_steam_username%" "%effective_steam_password%" +run_app_build "%app_build_file%" +quit
) else (
    "%steamcmd_path%" +login "%effective_steam_username%" "%effective_steam_password%" "%steam_guard_code%" +run_app_build "%app_build_file%" +quit
)

if errorlevel 1 (
    echo error: steamcmd upload failed.
    exit /b 1
)

echo upload completed successfully.
exit /b 0

:show_help
echo usage: deploy-steam.bat [options]
echo.
echo options:
echo   --dry-run              generate and validate vdf files without uploading
echo   --preview              force preview mode in app build
echo   --set-live BRANCH      override set_live branch from config
echo   --desc TEXT            override build description from config
echo   --sdk-path PATH        override steamworks sdk location
echo   --help                 show this help
echo.
echo required for uploads:
echo   steam_password ^(config or env var^)
echo optional:
echo   steam_username ^(if not set in config file^)
echo   steam_guard_code
exit /b 1

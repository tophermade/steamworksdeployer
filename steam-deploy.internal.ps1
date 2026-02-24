param(
    [Parameter(Mandatory = $true)]
    [string]$ConfigPath,

    [Parameter(Mandatory = $true)]
    [string]$TemplateDir,

    [Parameter(Mandatory = $true)]
    [string]$OutputDir,

    [Parameter(Mandatory = $true)]
    [string]$AppBuildFile,

    [Parameter(Mandatory = $true)]
    [string]$GameRoot,

    [switch]$ForcePreview,
    [switch]$DryRun,
    [string]$OverrideSetLive,
    [string]$OverrideDescription
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Assert-FileExists {
    param([string]$PathToCheck, [string]$Label)
    if (-not (Test-Path -LiteralPath $PathToCheck -PathType Leaf)) {
        throw "$Label not found: $PathToCheck"
    }
}

function Assert-DirectoryExists {
    param([string]$PathToCheck, [string]$Label)
    if (-not (Test-Path -LiteralPath $PathToCheck -PathType Container)) {
        throw "$Label not found: $PathToCheck"
    }
}

function To-VdfString {
    param([AllowNull()][object]$Value)
    if ($null -eq $Value) {
        return ""
    }
    return [string]$Value
}

function Resolve-GamePath {
    param(
        [string]$RootPath,
        [string]$InputPath
    )

    if ([string]::IsNullOrWhiteSpace($InputPath)) {
        return $RootPath
    }

    if ([System.IO.Path]::IsPathRooted($InputPath)) {
        return $InputPath
    }

    return [System.IO.Path]::GetFullPath((Join-Path -Path $RootPath -ChildPath $InputPath))
}

Assert-FileExists -PathToCheck $ConfigPath -Label "config file"
Assert-DirectoryExists -PathToCheck $TemplateDir -Label "template directory"

$appTemplatePath = Join-Path -Path $TemplateDir -ChildPath "app_build.template.vdf"
$depotTemplatePath = Join-Path -Path $TemplateDir -ChildPath "depot_build.template.vdf"

Assert-FileExists -PathToCheck $appTemplatePath -Label "app template"
Assert-FileExists -PathToCheck $depotTemplatePath -Label "depot template"

$config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
if ($null -eq $config) {
    throw "failed to parse config json"
}

if (-not $config.app_id) {
    throw "config is missing app_id"
}

if (-not $config.depots -or $config.depots.Count -lt 1) {
    throw "config must include at least one depot entry"
}

New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null

$resolvedGameRoot = [System.IO.Path]::GetFullPath($GameRoot)
$resolvedContentRoot = Resolve-GamePath -RootPath $resolvedGameRoot -InputPath (To-VdfString $config.content_root)
$resolvedBuildOutput = Resolve-GamePath -RootPath $resolvedGameRoot -InputPath (To-VdfString $config.build_output)

Assert-DirectoryExists -PathToCheck $resolvedContentRoot -Label "content_root"
New-Item -ItemType Directory -Path $resolvedBuildOutput -Force | Out-Null

$desc = if ([string]::IsNullOrWhiteSpace($OverrideDescription)) { To-VdfString $config.build_description } else { $OverrideDescription }
if ([string]::IsNullOrWhiteSpace($desc)) {
    $desc = "upload $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
}

$setLive = if ([string]::IsNullOrWhiteSpace($OverrideSetLive)) { To-VdfString $config.set_live } else { $OverrideSetLive }
$previewEnabled = $false
if ($ForcePreview.IsPresent -or $DryRun.IsPresent) {
    $previewEnabled = $true
} elseif ($config.preview -eq $true) {
    $previewEnabled = $true
}

$depotTemplate = Get-Content -LiteralPath $depotTemplatePath -Raw
$appTemplate = Get-Content -LiteralPath $appTemplatePath -Raw

$depotBlocks = @()
foreach ($depot in $config.depots) {
    if (-not $depot.depot_id) {
        throw "each depot must include depot_id"
    }

    $localPath = To-VdfString $depot.local_path
    if ([string]::IsNullOrWhiteSpace($localPath)) {
        throw "depot $($depot.depot_id) is missing local_path"
    }

    $recursiveValue = "1"
    if ($depot.recursive -eq $false) {
        $recursiveValue = "0"
    }

    $excludeBlocks = @()
    if ($depot.exclude) {
        foreach ($pattern in $depot.exclude) {
            if (-not [string]::IsNullOrWhiteSpace([string]$pattern)) {
                $excludeBlocks += "    `"FileExclusion`" `"$pattern`""
            }
        }
    }

    $depotContent = $depotTemplate
    $depotContent = $depotContent.Replace("__DEPOT_ID__", (To-VdfString $depot.depot_id))
    $depotContent = $depotContent.Replace("__CONTENT_ROOT__", $resolvedContentRoot)
    $depotContent = $depotContent.Replace("__LOCAL_PATH__", $localPath)
    $depotContent = $depotContent.Replace("__DEPOT_PATH__", (To-VdfString $depot.depot_path))
    $depotContent = $depotContent.Replace("__RECURSIVE__", $recursiveValue)
    $depotContent = $depotContent.Replace("__EXCLUDE_BLOCKS__", ($excludeBlocks -join "`r`n"))

    $depotFileName = "depot_build_$($depot.depot_id).vdf"
    $depotFilePath = Join-Path -Path $OutputDir -ChildPath $depotFileName
    Set-Content -LiteralPath $depotFilePath -Value $depotContent -Encoding UTF8

    $depotBlocks += "        `"$($depot.depot_id)`" `"$depotFileName`""
}

$setLiveBlock = ""
if (-not [string]::IsNullOrWhiteSpace($setLive)) {
    $setLiveBlock = "    `"SetLive`" `"$setLive`""
}

$appContent = $appTemplate
$appContent = $appContent.Replace("__APP_ID__", (To-VdfString $config.app_id))
$appContent = $appContent.Replace("__DESC__", $desc)
$appContent = $appContent.Replace("__PREVIEW__", $(if ($previewEnabled) { "1" } else { "0" }))
$appContent = $appContent.Replace("__BUILD_OUTPUT__", $resolvedBuildOutput)
$appContent = $appContent.Replace("__SET_LIVE_BLOCK__", $setLiveBlock)
$appContent = $appContent.Replace("__DEPOT_BLOCKS__", ($depotBlocks -join "`r`n"))

Set-Content -LiteralPath $AppBuildFile -Value $appContent -Encoding UTF8

Write-Host "generated app build file: $AppBuildFile"
Write-Host "generated depot files:"
Get-ChildItem -LiteralPath $OutputDir -Filter "depot_build_*.vdf" | ForEach-Object { Write-Host "  $($_.FullName)" }
Write-Host "preview mode: $(if ($previewEnabled) { "on" } else { "off" })"

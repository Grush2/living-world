param(
    [ValidateSet('A','B','C')][string]$Preset = 'B',
    [string]$Root = 'G:/GameDev/Assets/Characters/MPFB-002.2',
    [string]$Blender = 'G:/GameDev/Tools/blender.exe'
)
$ErrorActionPreference = 'Stop'
$run = $Preset + '-' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff')
$prior = @{}
$paths = @{
    BLENDER_USER_RESOURCES = "$Root/profile"
    BLENDER_USER_CONFIG = "$Root/profile/config"
    BLENDER_USER_EXTENSIONS = "$Root/profile/extensions"
}
if (!(Test-Path -LiteralPath "$Root/profile/extensions/user_default/mpfb/blender_manifest.toml")) {
    throw 'Isolated MPFB installation missing'
}
try {
    foreach ($key in $paths.Keys) {
        $prior[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
        [Environment]::SetEnvironmentVariable($key,$paths[$key],'Process')
    }
    $ErrorActionPreference = 'Continue'
    & $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 --python "$PSScriptRoot/build.py" -- $Root "$PSScriptRoot/$Preset.json" $run *> "$Root/logs/$run.txt"
    if ($LASTEXITCODE -ne 0 -or !(Test-Path "$Root/builds/$run/metrics.json")) {
        throw "Build failed. See $Root/logs/$run.txt"
    }
    Write-Output "$Root/builds/$run"
} finally {
    foreach ($key in $prior.Keys) {
        [Environment]::SetEnvironmentVariable($key,$prior[$key],'Process')
    }
}

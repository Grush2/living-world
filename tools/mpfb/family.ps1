# Run from the repository root. Always use a new destination.
param(
    [Parameter(Mandatory)][string]$Destination,
    [string]$Blender = "G:/GameDev/Tools/blender.exe",
    [string]$Godot = "G:/GameDev/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe",
    [string]$Python = "$env:LOCALAPPDATA/Programs/comfy-env/.pixi/envs/trellis2-nodes/python.exe",
    [string]$FFmpeg = (Join-Path (Split-Path $Python) 'Library/bin/ffmpeg.exe')
)
$ErrorActionPreference = 'Stop'
$r = [IO.Path]::GetFullPath($Destination)
if (Test-Path -LiteralPath $r) { throw "Destination already exists: $r" }
$source = Join-Path (Split-Path $r) 'MPFB-002.5.2'
foreach ($program in $Blender,$Godot,$Python,$FFmpeg,"$source/build/candidate.blend") {
    if (!(Test-Path -LiteralPath $program -PathType Leaf)) { throw "Missing $program" }
}
foreach ($s in 'build','godot','frames','review','logs','manifests','recipes','update','rollback') {
    New-Item -ItemType Directory -Path "$r/$s" | Out-Null
}
Copy-Item "$source/godot/project.godot",tools/mpfb/v03_view.gd,tools/mpfb/family_view.gd "$r/godot"
Copy-Item "$source/build/motion.json" "$r/build"
& $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 --python tools/mpfb/family_audit.py -- $r *> "$r/logs/audit.log"
if ($LASTEXITCODE) { throw "Blender: $r/logs/audit.log" }
& $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 --python tools/mpfb/family_compare.py -- $r *> "$r/logs/compare.log"
if ($LASTEXITCODE) { throw 'Comparison failed' }
Copy-Item "$r/build/*.glb" "$r/godot"
foreach ($id in 'Abase','Bboth','C04') {
    Copy-Item "$r/update/$id.glb" "$r/godot/new$id.glb"
    Copy-Item "$r/rollback/$id.glb" "$r/godot/old$id.glb"
}
& $Godot --headless --path "$r/godot" --import *> "$r/logs/import.log"
if ($LASTEXITCODE) { throw 'Import failed' }
& $Godot --path "$r/godot" --rendering-method gl_compatibility --script res://family_view.gd --quit-after 2200 *> "$r/logs/view.log"
if ($LASTEXITCODE -or !(Test-Path "$r/manifests/import.json")) { throw "Preview failed: $r/logs/view.log" }
& $Python tools/mpfb/family_review.py $r $FFmpeg
if ($LASTEXITCODE) { throw 'Review failed' }
$report = Get-Content "$r/manifests/results.json" -Raw | ConvertFrom-Json
if ($report.failed) { Write-Warning "$($report.failed) failures, see $r/manifests/results.json" }

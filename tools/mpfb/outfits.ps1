# Из корня проекта в новый каталог рядом с MPFB-002.5.3
param(
    [Parameter(Mandatory)][string]$Destination,
    [string]$Blender = 'G:/GameDev/Tools/blender.exe',
    [string]$Godot = 'G:/GameDev/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe',
    [string]$Python = "$env:LOCALAPPDATA/Programs/comfy-env/.pixi/envs/trellis2-nodes/python.exe",
    [string]$FFmpeg = (Join-Path (Split-Path $Python) 'Library/bin/ffmpeg.exe')
)
$ErrorActionPreference = 'Stop'
$r = [IO.Path]::GetFullPath($Destination)
& "$PSScriptRoot/family.ps1" -Destination $r -Blender $Blender -Godot $Godot -Python $Python -FFmpeg $FFmpeg
& $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 --python tools/mpfb/loose.py -- $r *> "$r/logs/loose.log"
if ($LASTEXITCODE) { throw 'Blender: logs/loose.log' }
Copy-Item tools/mpfb/loose_view.gd,"$r/loose/drop*base.glb","$r/loose/looseBbase.glb","$r/loose/rigidBbase.glb" "$r/godot"
& $Godot --headless --path "$r/godot" --import *> "$r/logs/cloth_import.log"
if ($LASTEXITCODE) { throw 'Godot: logs/cloth_import.log' }
& $Godot --path "$r/godot" --rendering-method gl_compatibility --script res://loose_view.gd --quit-after 1700 *> "$r/logs/cloth_view.log"
if ($LASTEXITCODE -or !(Test-Path "$r/loose/import.json")) { throw 'Godot: logs/cloth_view.log' }
& $Python tools/mpfb/loose_review.py $r $FFmpeg
if ($LASTEXITCODE) { throw 'Review failed' }
if ((Get-Content "$r/loose/results.json" -Raw | ConvertFrom-Json).failed) { Write-Warning 'See loose/results.json' }

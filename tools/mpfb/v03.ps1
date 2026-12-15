# Run from the repository root. Always use a new destination.
param(
    [Parameter(Mandatory)][string]$Destination,
    [string]$Blender = "G:/GameDev/Tools/blender.exe",
    [string]$Godot = "G:/GameDev/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe",
    [string]$Python = "$env:LOCALAPPDATA/Programs/comfy-env/.pixi/envs/trellis2-nodes/python.exe",
    [string]$FFmpeg = (Join-Path (Split-Path $Python) 'Library/bin/ffmpeg.exe')
)
$ErrorActionPreference = 'Stop'
$source = 'G:/GameDev/Assets/Characters/MPFB-002.5'
$r = [IO.Path]::GetFullPath($Destination)
if (Test-Path -LiteralPath $r) { throw "Destination already exists: $r" }
foreach ($program in $Blender,$Godot,$Python,$FFmpeg) {
    if (!(Test-Path -LiteralPath $program -PathType Leaf)) { throw "Missing $program" }
}
foreach ($s in 'sources','licenses','build','logs','godot','frames','review','manifests','repeat') {
    New-Item -ItemType Directory -Path "$r/$s" | Out-Null
}
Copy-Item "$source/sources/corrected.blend","$source/builds/B/character.glb" "$r/sources"
Copy-Item art_sources/characters/human_male_reference_v03 "$r/sources" -Recurse
Copy-Item "$source/licenses/sources.json" "$r/licenses"
Copy-Item "$r/sources/character.glb" "$r/godot/Previous.glb"
Copy-Item "$source/godot/project.godot",tools/mpfb/v03_view.gd "$r/godot"
foreach ($folder in 'build','repeat') {
    & $Blender -b --factory-startup --disable-autoexec "$r/sources/corrected.blend" --python-exit-code 1 --python tools/mpfb/v03_build.py -- "$r/$folder" *> "$r/logs/$folder.log"
    if ($LASTEXITCODE) { throw "Blender: $folder" }
}
Copy-Item "$r/build/candidate.glb" "$r/godot/Candidate.glb"
& $Godot --headless --path "$r/godot" --import *> "$r/logs/import.log"
if ($LASTEXITCODE) { throw 'Import failed' }
& $Godot --path "$r/godot" --rendering-method gl_compatibility --script res://v03_view.gd --quit-after 900 *> "$r/logs/view.log"
if ($LASTEXITCODE -or !(Test-Path "$r/manifests/import.json")) { throw 'Godot preview failed' }
& $Python tools/mpfb/v03_review.py $r $FFmpeg
if ($LASTEXITCODE) { throw 'Review failed' }
$report = Get-Content "$r/manifests/results.json" -Raw | ConvertFrom-Json
if ($report.failed) { Write-Warning "$($report.failed) failed checks. See $r/manifests/results.json" }

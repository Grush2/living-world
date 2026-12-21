# Run in a new sibling of MPFB-003.5-universal-continuous. Never reuse an earlier result.
param(
    [Parameter(Mandatory)][string]$Destination,
    [Parameter(Mandatory)][string]$Blender,
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][string]$Python,
    [Parameter(Mandatory)][string]$Ffmpeg,
    [switch]$Hands,
    [switch]$Stable,
    [switch]$ReplayExport,
    [switch]$CleanRun
)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
$dir=[IO.Path]::GetFullPath($Destination)
$base=Join-Path (Split-Path $dir) 'MPFB-003.1'
$prior=Join-Path (Split-Path $dir) 'MPFB-003.5-universal-continuous'
$flags=@()
if($Stable){
    if(!$CleanRun -or $ReplayExport){throw 'Use -CleanRun with -Stable'}
    $Hands=$true
}
if($Hands){$flags=@('--hands')}
if($Stable){$flags+='--stable'}
if(!$ReplayExport){
$r=Join-Path $dir 'v3'
if($CleanRun){
    $r=Join-Path $dir 'full'
    if(Test-Path $r){throw 'Use a new full run directory'}
    New-Item -ItemType Directory $r | Out-Null
    & $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/rig004.py" -- $base $r
}else{
if(Test-Path $dir){
    if(!$Hands -or (Test-Path "$dir/audit.json") -or (Test-Path "$dir/v3")){throw 'Use an empty new destination'}
}else{New-Item -ItemType Directory $dir | Out-Null}
& $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/rig004.py" -- $base $dir
}
New-Item -ItemType Directory "$r/frames","$r/review" | Out-Null
foreach($folder in @($r,"$r/repeat")){
    New-Item -ItemType Directory "$folder/godot" | Out-Null
    Copy-Item "$prior/contract.json" $folder
    $profiles=if($folder -eq $r){'B','A','C'}else{'B'}
    foreach($profile in $profiles){
        & $Blender -b --threads 5 --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/garment_audit.py" -- --library --fit --hybrid --layers --cache --sections --continuous @flags $folder $base $profile
    }
    & $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/pack004.py" -- $folder
}
}else{
    $r=Join-Path $dir 'verified'
    if(Test-Path $r){throw 'Use a new replay directory'}
    New-Item -ItemType Directory "$r/frames","$r/review","$r/godot" | Out-Null
    Copy-Item "$dir/v3/*.json","$dir/v3/*.bin" $r
    Copy-Item "$dir/v3/godot/*.glb" "$r/godot"
    Copy-Item "$dir/v3/repeat" "$r/repeat" -Recurse
}
Copy-Item "$prior/godot/project.godot" "$r/godot"
foreach($file in 'v03_view','family_view','garment_view','library004','grip004','bench004'){
    Copy-Item "$PSScriptRoot/$file.gd" "$r/godot"
}
$f="$r/godot/Library.glb.import"
@'
[remap]
importer="scene"
type="PackedScene"
[params]
animation/fps=24
_subresources={"nodes":{"PATH:AnimationPlayer":{"optimizer/enabled":false}}}
'@ | Set-Content $f -Encoding utf8
& $Godot --headless --path "$r/godot" --import
if(!(Select-String -Path $f -Pattern '^animation/fps=24$')){throw 'Import rate does not match the library'}
foreach($script in 'library004','grip004','bench004'){
    & $Godot --path "$r/godot" --rendering-method gl_compatibility --disable-vsync --script "$script.gd" -- @flags
    if($script -eq 'library004' -and (Get-Content "$r/play.json" -Raw | ConvertFrom-Json).max_m -ge .001){
        throw 'Imported joint positions differ by at least 1 mm'
    }
}
if($Stable){
    foreach($half in 'keys','half'){
        $opts=@('--stable')
        if($half -eq 'half'){$opts+='--mid'}
        foreach($p in 'ABC'.ToCharArray()){
            & $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/contacts041.py" -- @opts $r $r $p
        }
        & $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/gripcheck041.py" -- --tips @opts $r $r $r
    }
    & $Blender -b --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/audit042.py" -- $r
    & $Python "$PSScriptRoot/review042.py" $r $Ffmpeg
}elseif($Hands){
    & $Python "$PSScriptRoot/review041.py" $r $Ffmpeg
}else{
    & $Python "$PSScriptRoot/review004.py" $r $Ffmpeg
}
& $Python "$PSScriptRoot/verify004.py" $r

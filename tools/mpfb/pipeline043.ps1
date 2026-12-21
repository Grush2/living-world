param([Parameter(Mandatory)][string]$Destination,[string]$Blender,[string]$Godot,[string]$Python,[string]$Ffmpeg)
$ErrorActionPreference='Stop'
$PSNativeCommandUseErrorActionPreference=$true
$base=Join-Path (Split-Path $Destination) 'MPFB-003.1'
$prior=Join-Path (Split-Path $Destination) 'ART-PIPE-004.2/verified'
$r=Join-Path $Destination 'verified'
if(Test-Path $r){throw 'Use a fresh destination'}
New-Item -ItemType Directory "$r/godot","$r/review","$r/frames","$r/repeat/godot"|Out-Null
$watch=[Diagnostics.Stopwatch]::StartNew()
$common=@('-b','--threads','4','--factory-startup','--disable-autoexec','--python-exit-code','1','-P')
function Start-AuditJob($label,$script,$options){
    Start-Process $Blender -WindowStyle Hidden -PassThru -ArgumentList "$common `"$PSScriptRoot/$script.py`" -- $options" -RedirectStandardOutput "$r/$label.log" -RedirectStandardError "$r/$label.err"
}
function Wait-AuditJobs($jobs){
    foreach($job in $jobs){$job.WaitForExit();if($job.ExitCode -ne 0){throw "Worker $($job.Id) failed"}}
}
& $Blender @common "$PSScriptRoot/rig004.py" -- $base $r
$jobs=foreach($p in 'B','A','C','repeat'){
    $folder=$r
    $prof=$p
    if($p -eq 'repeat'){$folder="$r/repeat";$prof='B'}
    Start-AuditJob $p garment_audit "--library --fit --hybrid --layers --cache --sections --continuous --hands --stable --alternative `"$folder`" `"$base`" $prof"
}
Wait-AuditJobs $jobs
foreach($folder in $r,"$r/repeat"){& $Blender @common "$PSScriptRoot/pack004.py" -- $folder}
$watch.Elapsed.TotalSeconds|Set-Content "$r/build_seconds.txt"
$jobs=foreach($opt in '--key','--mid'){
    foreach($p in 'A','B','C'){Start-AuditJob "$p$opt" contacts041 "--stable $opt `"$r`" `"$r`" $p"}
    Start-AuditJob "solid$opt" gripcheck041 "--tips $opt `"$r`" `"$r`" `"$r`""
}
Copy-Item "$prior/godot/project.godot" "$r/godot"
foreach($file in 'v03_view','family_view','garment_view','library004', 'grip004','bench004','travel043'){
    Copy-Item "$PSScriptRoot/$file.gd" "$r/godot"
}
@'
[remap]
importer="scene"
type="PackedScene"
[params]
animation/fps=24
_subresources={"nodes":{"PATH:AnimationPlayer":{"optimizer/enabled":false}}}
'@ | Set-Content "$r/godot/Library.glb.import" -Encoding utf8
& $Godot --headless --path "$r/godot" --import *> "$r/import.log"
Wait-AuditJobs $jobs
& $Blender @common "$PSScriptRoot/audit042.py" -- $r
foreach($script in 'library004','grip004','travel043','bench004'){
    & $Godot --path "$r/godot" --rendering-method gl_compatibility --disable-vsync --script "$script.gd" -- --hands --large *> "$r/$script.log"
    if(Select-String -Path "$r/$script.log" -Pattern 'ERROR:'){throw "$script failed"}
}
& $Python "$PSScriptRoot/review043.py" $r $Ffmpeg
& $Python "$PSScriptRoot/verify004.py" $r
$watch.Elapsed.TotalSeconds|Set-Content "$r/total_seconds.txt"
& $Python "$PSScriptRoot/compare043.py" $r
& $Blender @common "$PSScriptRoot/ground043.py" -- $r

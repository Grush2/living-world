# A2 laboratory only. Use a fresh sibling of stage_a and a verified local WebXR copy.
param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Target,
 [Parameter(Mandatory)][string]$Python,[Parameter(Mandatory)][string]$Godot,
 [Parameter(Mandatory)][string]$Blender,[Parameter(Mandatory)][string]$WebXR)
$ErrorActionPreference='Stop'
$env:OPENBLAS_NUM_THREADS=1
$env:PYTHONDONTWRITEBYTECODE='1'
$env:PYTHONPATH=$PSScriptRoot
$env:PATH="$(Split-Path $Python)/Library/bin;$env:PATH"
$R="$Root/ART-PIPE-004.5"
$D="$Root/ART-PIPE-004.6/004.6.1"
$S="$D.1/$Target"
if($Target -notmatch '^stage_a2_[A-Za-z0-9_-]+$' -or (Test-Path $S)){throw 'Use a new stage_a2_NAME directory'}
$T="$S/technical"
$Lab="$S/godot"
foreach($dir in $Lab,$T,"$S/intermediate","$S/archive","$S/manual_review"){New-Item $dir -ItemType Directory | Out-Null}
Copy-Item "$WebXR/right.glb","$WebXR/assets-MIT.txt" "$S/archive"
function Invoke-HandStudy([string]$Script,[string]$Mode){
 & $Python "$PSScriptRoot/$Script.py" $R $D $Mode $S
 if($LASTEXITCODE){throw $Script}
}
function Invoke-HandBVH([string]$Script,[string[]]$Params){
 & $Blender -b -t 3 --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/$Script.py" -- @Params
 if($LASTEXITCODE){throw $Script}
}
Invoke-HandStudy anatomy_a2 build
Invoke-HandStudy anatomy_a2 repeat
'verified'|Set-Content "$T/repeat.txt"
foreach($key in 'old','v3','A','B','C'){
 foreach($m in 'fist','grip'){Invoke-HandBVH intersections04611 @($T,"$key$m")}
}
& $Python -B -c "from anatomy_a2 import *;np.savez(t/'rod.npz',v=rv,f=rf)" $R $D probe $S
if($LASTEXITCODE){throw 'rod'}
Invoke-HandBVH contact_a2 @($T)
Invoke-HandStudy capture_a2 capture
foreach($export in 'export_a2','crowd_a2'){
 Invoke-HandStudy $export build
 Invoke-HandStudy $export repeat
}
Invoke-HandBVH blender_a2 @($T)
'[application]
config/name="A2"
[display]
window/size/viewport_width=1280
window/size/viewport_height=640
window/vsync/vsync_mode=0'|Set-Content "$Lab/project.godot"
foreach($label in 'capture','hand','full'){
 $script=if($label -eq 'capture'){'capture_a2.gd'}else{'bat_a2.gd'}
 Copy-Item "$PSScriptRoot/$script" $Lab
 $p=Start-Process $Godot.Replace('_console.exe','.exe') -WindowStyle Hidden -ArgumentList "--path `"$Lab`" --rendering-method gl_compatibility --disable-vsync --script $script -- $label" -PassThru -RedirectStandardOutput "$T/$label.log" -RedirectStandardError "$T/$label.err"
 $lines=@()
 while(!$p.HasExited){
  if($label -ne 'capture'){
   $p.Refresh()
   $gpu=nvidia-smi --query-gpu=utilization.gpu,memory.used --format=csv,noheader,nounits
   $lines+="$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()),$($p.WorkingSet64),$($p.CPU),$gpu"
  }
  Start-Sleep -Milliseconds 150
 }
 if($p.ExitCode -or (Select-String 'ERROR' "$T/$label.err")){throw $label}
 if($label -eq 'hand'){$lines|Set-Content "$T/samples.csv"}
 if($label -eq 'full'){$lines|Set-Content "$T/fullsamples.csv"}
}
Invoke-HandStudy metrics_a2 check
Invoke-HandStudy depth_a2 check
Invoke-HandStudy review_a2 movies
# Decision scores and figure captions are specific to the reviewed measurements.
Write-Output 'Compare summary.csv and resources.csv with the original study before running review_a2.py in finish mode.'

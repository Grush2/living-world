param([string]$Root='G:/GameDev/Assets/Characters',[string]$Target='stage_a3',
[string]$Python='G:/GameDev/Tools/5.3/python/bin/python.exe',[string]$Blender='G:/GameDev/Tools/blender.exe',
[string]$Godot=(Get-ChildItem G:/GameDev/Godot*/*console.exe).FullName)
$ErrorActionPreference='Stop'
if($Target -notmatch '^stage_a3(_[A-Za-z0-9]+)?$'){throw 'Use stage_a3 or a fresh stage_a3_NAME'}
$r="$Root/ART-PIPE-004.5"
$d="$Root/ART-PIPE-004.6/004.6.1"
$base="$d.1/stage_a3"
$s="$d.1/$Target"
$t="$s/technical"
$lab="$s/godot"
if(Test-Path "$s/manual_review/media.json"){throw 'Completed study exists. Use a fresh Target.'}
$hash=(Get-FileHash "$r/godot/Bfitted.glb").Hash
if($hash -ne '4165f716e7d6a46af4c4f787b243d6cb20def777e1e7c70244620d281277a8f6'){throw 'B source'}
foreach($folder in $lab,$t,"$s/archive","$s/manual_review","$s/intermediate"){New-Item $folder -ItemType Directory -Force|Out-Null}
if($base -ne $s){Copy-Item "$base/archive/*.json","$base/archive/LICENSE.md" "$s/archive"}
$env:OPENBLAS_NUM_THREADS='1'
$env:PYTHONDONTWRITEBYTECODE='1'
$env:PYTHONPATH="$PSScriptRoot;$base/technical/deps"
function Invoke-A3Python([string]$name,[string]$mode){
 & $Python -B "$PSScriptRoot/$name.py" $r $d $mode $s T U X
 if($LASTEXITCODE){throw $name}
}
function Invoke-A3Blender([string]$name,[string]$label){
 $params=@($t)
 if($label){$params+=$label}
 & $Blender -b -t 4 --factory-startup --disable-autoexec --python-exit-code 1 -P "$PSScriptRoot/$name.py" -- @params *> "$t/$name$label.log"
 if($LASTEXITCODE){throw "$name $label"}
}
foreach($prev in 'stage_a','stage_a2'){
 foreach($line in Get-Content "$d.1/$prev/technical/review.sha256"){
  $h,$file=$line -split '\s+',2
  if((Get-FileHash "$d.1/$prev/manual_review/$file").Hash -ne $h){throw $file}
 }
}
$ref=@{Flat='8F3389A6866778395F3CFCCEB5BE50FA0EC0DE1CB5BA18834D897B87BCA75BA6';Grab='84089E4AA13837310C842B672E27CAC20C11BA062BD0543EB03DBC65F7AB62E9'}
foreach($pose in $ref.Keys){if((Get-FileHash "$s/archive/$pose.json").Hash -ne $ref[$pose]){throw $pose}}
if(!(Select-String 'MIT License' "$s/archive/LICENSE.md")){throw 'license'}
foreach($label in 'Afist','Agrip','oldfist','oldgrip','v3fist','v3grip'){
 Copy-Item "$d.1/stage_a2/technical/$label.npz" "$s/archive/$label.npz"
}
Invoke-A3Python poses_a3 generate
Invoke-A3Python poses_a3 repeat
Invoke-A3Python export_a3 generate
Invoke-A3Python export_a3 repeat
foreach($k in 'T','U','X'){
 foreach($m in 'fist','grip'){Invoke-A3Blender intersections04611 "$k$m"}
}
Invoke-A3Blender contact_a3 ''
Invoke-A3Blender blender_a3 ''
'[application]
config/name="A3"
[display]
window/size/viewport_width=1280
window/size/viewport_height=640
window/vsync/vsync_mode=0'|Set-Content "$lab/project.godot"
foreach($label in 'hand','full','capture'){
 $script=if($label -eq 'capture'){'capture_a3.gd'}else{'bat_a3.gd'}
 Copy-Item "$PSScriptRoot/$script" $lab
 $p=Start-Process $Godot.Replace('_console.exe','.exe') -WindowStyle Hidden -ArgumentList "--path `"$lab`" --rendering-method gl_compatibility --disable-vsync --script $script -- $label" -PassThru -RedirectStandardOutput "$t/$label.log" -RedirectStandardError "$t/$label.err"
 $lines=@()
 while(!$p.HasExited){
  if($label -eq 'full'){
   $p.Refresh()
   $gpu=nvidia-smi --query-gpu=utilization.gpu,memory.used --format=csv,noheader,nounits
   $lines+="$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()),$($p.WorkingSet64),$($p.CPU),$gpu"
  }
  Start-Sleep -Milliseconds 150
 }
 if($p.ExitCode -or (Select-String 'ERROR' "$t/$label.err")){Get-Content "$t/$label.err" -First 10;throw $label}
 if($label -eq 'full'){$lines|Set-Content "$t/fullsamples.csv"}
}
Invoke-A3Python audit_a3 check
Invoke-A3Python review_a3 finish
if((Get-FileHash "$r/godot/Bfitted.glb").Hash -ne $hash){throw 'source changed'}
"Full A3 pipeline completed: $hash"|Tee-Object -FilePath "$t/complete.txt"

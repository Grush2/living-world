# Запускать из корня проекта в новый каталог. Проект игры не открывается.
param([Parameter(Mandatory)][string]$r,[Parameter(Mandatory)][string]$god,
      [Parameter(Mandatory)][string]$python,[Parameter(Mandatory)][string]$ffmpeg,
      [string]$old='G:/GameDev/Assets/Characters/ART-PIPE-004.3/verified')
$ErrorActionPreference='Stop'
function Confirm-LabRun([string]$name) {
    if($LASTEXITCODE -ne 0 -or (Select-String 'ERROR:' "$r/$name.log")){throw $name}
}
if(Test-Path $r){throw 'Use a new folder'}
New-Item -ItemType Directory "$r/frames","$r/atlas","$r/godot","$r/review"|Out-Null
foreach($p in 'A','B','C','registry','contract','motion'){Copy-Item "$old/$p.json" $r}
Copy-Item "$old/*.bin" $r
Copy-Item "$old/godot/*.glb","$old/godot/project.godot","$old/godot/Library.glb.import" "$r/godot"
foreach($k in 'v03_view','family_view','garment_view','library004'){Copy-Item "$old/godot/$k.gd" "$r/godot"}
Copy-Item tools/mpfb/atlas044.gd "$r/godot"
& $god --headless --path "$r/godot" --import *> "$r/import.log"

Confirm-LabRun import
Copy-Item tools/mpfb/lab044.gd,tools/mpfb/batch044.gd,tools/mpfb/show044.gd "$r/godot"
& $god --path "$r/godot" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script atlas044.gd *> "$r/bake.log"
Confirm-LabRun bake
foreach($tag in 'probe','A','normalA','C','normalC','finalB','normal2B','finalD','normal2D','limitA','limitB','show'){
    $script=if($tag -eq 'show'){'show044.gd'}elseif($tag -eq 'probe' -or $tag.EndsWith('A')){'lab044.gd'}else{'batch044.gd'}
    $flags=if($tag.StartsWith('normal')){@('--rendering-method','gl_compatibility')}else{@('--rendering-method','gl_compatibility','--disable-vsync','--max-fps','0')}
    & $god --path "$r/godot" @flags --script $script -- $tag *> "$r/$tag.log"
    Confirm-LabRun $tag
}
Copy-Item tools/mpfb/lab044.gd,tools/mpfb/batch044.gd "$r/godot"
foreach($tag in 'costA','costB','costC','costD'){
    $script=if($tag -eq 'costA'){'lab044.gd'}else{'batch044.gd'}
    $p=Start-Process -FilePath ($god.Replace('_console.exe','.exe')) -WindowStyle Hidden -ArgumentList "--path `"$r/godot`" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script $script -- $tag" -RedirectStandardOutput "$r/$tag.log" -RedirectStandardError "$r/$tag.err" -PassThru
    $peak=0
    while(!$p.HasExited){$p.Refresh();$peak=[Math]::Max([long]$peak,$p.WorkingSet64);Start-Sleep -Milliseconds 50}
    "$tag $peak" | Tee-Object -FilePath "$r/$tag.ram"
    if($p.ExitCode -ne 0 -or (Select-String 'ERROR' "$r/$tag.err")){throw $tag}
}
& $python tools/mpfb/results044.py $r
if($LASTEXITCODE){throw 'results'}
& $python tools/mpfb/review044.py $r $ffmpeg
if($LASTEXITCODE){throw 'review'}

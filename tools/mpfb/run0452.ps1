# Из корня репозитория. Нужна отдельная копия подготовленного окружения 004.5 с импортированными GLB.
param([Parameter(Mandatory)][string]$r,[Parameter(Mandatory)][string]$god,
      [Parameter(Mandatory)][string]$bl,[Parameter(Mandatory)][string]$python,
      [Parameter(Mandatory)][string]$ffmpeg)
$ErrorActionPreference='Stop'
$q="$r/corrections_review"
if(Test-Path $q){throw "Use a fresh copy without corrections_review"}
New-Item -ItemType Directory "$q/frames","$q/data" | Out-Null
Copy-Item tools/mpfb/*0452.gd "$r/godot"
$source=Get-Content -Raw -Encoding UTF8 tools/mpfb/equipment_gpu045.gd
$code='extends "res://correct0452.gd"'+[Environment]::NewLine+$source.Substring($source.IndexOf('func run()')).Replace('initialize_lab()', 'initialize_lab()'+[Environment]::NewLine+[char]9+'capacity += EXTRA.size()').Replace('../equipment_review/', '../corrections_review/gear/')
Set-Content -Encoding utf8 "$r/godot/regression0452.gd" $code
foreach($name in 'show0452','regression0452'){
    & $god --path "$r/godot" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script "$name.gd" *> "$q/$name.log"
    if($LASTEXITCODE -or (Select-String 'ERROR:' "$q/$name.log")){throw $name}
}
& $bl -b -t 4 --factory-startup --disable-autoexec --python-exit-code 1 --python tools/mpfb/audit0452.py -- $q *> "$q/audit.log"
Get-Content "$q/audit.log" -Tail 10
if($LASTEXITCODE){throw 'geometry'}
Copy-Item tools/mpfb/correct0452.gd "$r/godot"
foreach($tag in 'on452','off452'){
$p=Start-Process -FilePath ($god.Replace('_console.exe','.exe')) -WindowStyle Hidden -ArgumentList "--path `"$r/godot`" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script correct0452.gd -- $tag" -RedirectStandardOutput "$q/$tag.log" -RedirectStandardError "$q/$tag.err" -PassThru
$peak=0
while(!$p.HasExited){$p.Refresh();$peak=[Math]::Max([long]$peak,$p.WorkingSet64);Start-Sleep -Milliseconds 50}
"$tag $peak" | Tee-Object -FilePath "$q/$tag.ram"
if($p.ExitCode -ne 0 -or (Select-String 'ERROR' "$q/$tag.err")){throw $tag}
}
& $god --path "$r/godot" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script paired0452.gd -- paired *> "$q/paired.log"
if($LASTEXITCODE -or (Select-String 'ERROR:' "$q/paired.log")){throw 'paired'}
& $python tools/mpfb/checks0452.py $q
if($LASTEXITCODE){throw 'checks'}
& $python tools/mpfb/review0452.py $q $ffmpeg
if($LASTEXITCODE){throw 'review'}

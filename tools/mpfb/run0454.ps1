param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Godot,
      [Parameter(Mandatory)][string]$Python,[Parameter(Mandatory)][string]$FFmpeg,
      [string]$Blender='G:/GameDev/Tools/blender.exe', [ValidateSet('build','bench','capture','review','gear','all')][string]$Stage='all')
$ErrorActionPreference='Stop'
$q="$Root/lod_review"
New-Item -ItemType Directory -Force "$q/frames" | Out-Null
Copy-Item "$PSScriptRoot/*0454.gd","$PSScriptRoot/identity0453.gd","$PSScriptRoot/validate0453.gd" "$Root/godot"
function Invoke-LodScene([string]$SceneName) {
    & $Godot --path "$Root/godot" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script "$SceneName.gd" -- capture *> "$q/$SceneName.log"
    if($LASTEXITCODE -or (Select-String 'ERROR' "$q/$SceneName.log")){throw $SceneName}
}
if($Stage -in 'build','all'){
    Invoke-LodScene export0454
    foreach($task in 'reduce0454','audit0454'){
        & $Blender -b -t 4 --factory-startup --disable-autoexec --python-exit-code 1 --python "$PSScriptRoot/$task.py" -- $q *> "$q/$task.log"
        if($LASTEXITCODE){throw $task}
    }
}
if($Stage -in 'bench','all'){
    $app=$Godot.Replace('_console.exe','.exe')
    $p=Start-Process $app -WindowStyle Hidden -ArgumentList "--path `"$Root/godot`" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script lod0454.gd -- bench" -RedirectStandardOutput "$q/bench.log" -RedirectStandardError "$q/bench.err" -PassThru
    $samples=[Collections.Generic.List[string]]::new()
    while(!$p.HasExited){
        $p.Refresh()
        $samples.Add("$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()),$($p.WorkingSet64)")
        Start-Sleep -Milliseconds 50
    }
    $samples | Set-Content "$q/ram.csv" -Encoding ascii
    if($p.ExitCode -or (Select-String 'ERROR' "$q/bench.err")){throw 'bench'}
}

if($Stage -in 'capture','all'){Invoke-LodScene capture0454}
if($Stage -in 'gear','all'){
    $src=Get-Content -Raw -Encoding utf8 "$PSScriptRoot/equipment_gpu045.gd"
    $body=$src.Substring($src.IndexOf('func run()')).Replace('initialize_lab()', 'initialize_lab()'+[Environment]::NewLine+[char]9+'capacity += EXTRA.size()')
    $code='extends "res://lod0454.gd"'+[Environment]::NewLine+$body.Replace('../equipment_review/', '../lod_review/gear/')
    Set-Content "$Root/godot/geartest454.gd" $code -Encoding utf8NoBOM
    Invoke-LodScene geartest454
}
if($Stage -in 'review','all'){
    & $Python -B "$PSScriptRoot/review0454.py" $q $FFmpeg
    if($LASTEXITCODE){throw 'review'}
}


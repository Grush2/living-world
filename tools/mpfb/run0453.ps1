param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Godot,
      [Parameter(Mandatory)][string]$Python,[Parameter(Mandatory)][string]$FFmpeg,
      [ValidateSet('bench','capture','review','all')][string]$Stage='all')
$ErrorActionPreference='Stop'
$q="$Root/individuality_review"
New-Item -ItemType Directory -Force "$q/frames" | Out-Null
Copy-Item "$PSScriptRoot/*0453.gd" "$Root/godot"
if($Stage -in 'bench','all'){
    $app=$Godot.Replace('_console.exe','.exe')
    $p=Start-Process $app -WindowStyle Hidden -ArgumentList "--path `"$Root/godot`" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script validate0453.gd -- bench" -RedirectStandardOutput "$q/bench.log" -RedirectStandardError "$q/bench.err" -PassThru
    $samples=[Collections.Generic.List[string]]::new()
    while(!$p.HasExited){
        $p.Refresh()
        $samples.Add("$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()),$($p.WorkingSet64)")
        Start-Sleep -Milliseconds 50
    }
    $samples | Set-Content "$q/ram.csv" -Encoding ascii
    if($p.ExitCode -or (Select-String 'ERROR' "$q/bench.err")){throw 'bench'}
    & $Godot --path "$Root/godot" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script changes0453.gd *> "$q/changes.log"
    if($LASTEXITCODE -or (Select-String 'ERROR' "$q/changes.log") -or (Get-Content "$q/changes.json" -Raw | ConvertFrom-Json).failures.Count){throw 'changes'}
}
if($Stage -in 'capture','all'){
    & $Godot --path "$Root/godot" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script capture0453.gd *> "$q/capture.log"
    if($LASTEXITCODE -or (Select-String 'ERROR' "$q/capture.log")){throw 'capture'}
}
if($Stage -in 'review','all'){
    & $Python "$PSScriptRoot/review0453.py" $q $FFmpeg
    if($LASTEXITCODE){throw 'review'}
}

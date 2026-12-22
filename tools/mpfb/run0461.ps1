param([string]$Mode,[string]$Root,[string]$Godot)
$ErrorActionPreference='Stop'
$d="$Root/technical"
Copy-Item "$PSScriptRoot/grip0461.gd" "$Root/godot"
$p=Start-Process $Godot.Replace('_console.exe','.exe') -WindowStyle Hidden -ArgumentList "--path `"$Root/godot`" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script grip0461.gd -- $Mode" -RedirectStandardOutput "$d/$Mode.log" -RedirectStandardError "$d/$Mode.err" -PassThru
$ram=[IO.StreamWriter]::new("$d/$Mode.ram")
try {
 while(!$p.HasExited){
    $p.Refresh()
    $ram.WriteLine("$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()),$($p.WorkingSet64)")
    Start-Sleep -Milliseconds 100
 }
} finally {$ram.Dispose()}
Get-Content "$d/$Mode.log" -Tail 4
if($p.ExitCode -or (Select-String 'ERROR' "$d/$Mode.err")){Get-Content "$d/$Mode.err" -First 16;throw $Mode}

param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Godot,[string]$Script='baseline0455',[string]$Mode='base')
$ErrorActionPreference='Stop'
$q="$Root/performance_review"
foreach($dir in 'manual_review','technical','archive','intermediate'){
    New-Item -ItemType Directory -Force "$q/$dir" | Out-Null
}
Copy-Item "$PSScriptRoot/*0455.gd" "$Root/godot"
$prefix="$q/technical/$Mode"
$app=$Godot.Replace('_console.exe','.exe')
$p=Start-Process $app -WindowStyle Hidden -ArgumentList "--path `"$Root/godot`" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script $Script.gd -- $Mode" -RedirectStandardOutput "$prefix.log" -RedirectStandardError "$prefix.err" -PassThru
$writer=[System.IO.StreamWriter]::new("$prefix.ram")
try {
    while(!$p.HasExited){
        $p.Refresh()
        $writer.WriteLine("$([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()),$($p.WorkingSet64),$($p.PeakWorkingSet64)")
        Start-Sleep -Milliseconds 100
    }
} finally {$writer.Dispose()}
Get-Content "$prefix.log" -Tail 4
if($p.ExitCode -or (Select-String 'ERROR' "$prefix.err")){Get-Content "$prefix.err" -First 16;throw $Mode}

param([string[]]$Stages=@('hand','full','capture'))
$ErrorActionPreference='Stop'
$s='G:/GameDev/Assets/Characters/ART-PIPE-004.6/004.6.1.1/stage_a5'
$t="$s/technical"
$lab="$s/godot"
$Godot=(Get-ChildItem G:/GameDev/Godot*/*console.exe).FullName
foreach($label in $Stages){
 $script=if($label -eq 'capture'){'capture_a5.gd'}else{'bat_a5.gd'}
 Copy-Item "$PSScriptRoot/$script" $lab
 $p=Start-Process $Godot.Replace('_console.exe','.exe') -WindowStyle Hidden -ArgumentList "--path `"$lab`" --rendering-method gl_compatibility --disable-vsync --script $script -- $label" -PassThru -RedirectStandardOutput "$t/$label.log" -RedirectStandardError "$t/$label.err"
 $lines=@()
 while(!$p.HasExited){
  if((Get-Item "$t/$label.err").Length -gt 100000 -or ((Get-Date)-$p.StartTime).TotalSeconds -gt 300){$p.Kill();throw 'A5 watchdog'}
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

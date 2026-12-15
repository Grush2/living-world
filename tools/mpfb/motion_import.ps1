param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Run)
$ErrorActionPreference='Stop'
if($Run -notmatch '^[a-zA-Z0-9]+$'){throw 'Invalid run'}
$p="$Root/godot-$Run"
New-Item -ItemType Directory $p | Out-Null
Set-Content "$p/project.godot" -Value 'config_version=5' -Encoding ascii
foreach ($s in '01','04'){
    foreach ($id in 'A','B','C'){
        $label=$id
        if($s -eq '04'){$label+='04'}
        Copy-Item "$Root/builds/$Run$s/$id/character.glb" "$p/$label.glb"
        Copy-Item "$Root/builds/$Run$s/$id/transfer.json" "$p/$label.motion.json"
    }
}
$godot='G:/GameDev/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe'
Copy-Item "$PSScriptRoot/motion_check.gd" $p
& $godot --path $p --headless --import --log-file "$p/import.log"
if($LASTEXITCODE){throw 'Import failed'}
& $godot --path $p --rendering-method gl_compatibility --script res://motion_check.gd --quit-after 1500 --log-file "$p/motion.log"
if($LASTEXITCODE -or !(Test-Path "$p/comparison.json") -or (Select-String -Path "$p/*.log" -Pattern 'ERROR:')){throw "Inspect $p"}

param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Godot,[Parameter(Mandatory)][string]$Blender)
$ErrorActionPreference='Stop'
$q="$Root/individuality_review"
New-Item -ItemType Directory -Force "$q/data" | Out-Null
Copy-Item "$PSScriptRoot/identity0453.gd" "$Root/godot"
$source=Get-Content -Raw -Encoding utf8 "$PSScriptRoot/equipment_gpu045.gd"
$gear='extends "res://identity0453.gd"'+[Environment]::NewLine+$source.Substring($source.IndexOf('func run()')).Replace('initialize_lab()', 'initialize_lab()'+[Environment]::NewLine+[char]9+'capacity += EXTRA.size()').Replace('../equipment_review/', '../individuality_review/gear/')
Set-Content "$Root/godot/gearcheck0453.gd" $gear -Encoding utf8NoBOM
$compare=(Get-Content -Raw "$PSScriptRoot/show0452.gd").Replace('correct0452.gd','identity0453.gd').Replace('review_dir=folder','folder=out_dir'+[Environment]::NewLine+'    review_dir=folder')
Set-Content "$Root/godot/neutral0453.gd" $compare -Encoding utf8NoBOM
foreach($name in 'gearcheck0453','neutral0453'){
    & $Godot --path "$Root/godot" --rendering-method gl_compatibility --disable-vsync --max-fps 0 --script "$name.gd" *> "$q/$name.log"
    if($LASTEXITCODE -or (Select-String 'ERROR:' "$q/$name.log")){throw $name}
}
& $Blender -b -t 4 --factory-startup --disable-autoexec --python-exit-code 1 --python "$PSScriptRoot/audit0452.py" -- $q *> "$q/audit.log"
if($LASTEXITCODE){throw 'geometry'}

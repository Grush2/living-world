# Launch in a fresh PowerShell process. Input contains the isolated profile and both suits.
param(
    [Parameter(Mandatory)][string]$Destination,
    [switch]$VerifyCandidate,
    [switch]$PrimaryOnly,
    [string]$Sleeves,
    [string]$InputRoot='G:/GameDev/Assets/Characters/MPFB-002.3',
    [string]$Blender='G:/GameDev/Tools/blender.exe',
    [string]$Godot='G:/GameDev/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe'
)
$ErrorActionPreference='Stop'
$root=[IO.Path]::GetFullPath($Destination)
if ((Test-Path -LiteralPath $root) -or !$root.StartsWith('G:\GameDev\Assets\Characters\',[StringComparison]::OrdinalIgnoreCase)) {
    throw 'Use a new folder under G:/GameDev/Assets/Characters'
}
if ((Get-FileHash "$InputRoot/source/clothes/male_casualsuit04/male_casualsuit04.obj").Hash -ne '9A56B7B1CB27589233DC048E8CCF1FD93D03F3A5C01A668F0E8A189EBDEA7A34' -or
    (Get-FileHash "$InputRoot/source/clothes/male_casualsuit04/male_casualsuit04.mhclo").Hash -ne '8C1A2D3272CD51BA03F0840D593EDDC6325D3D2C4C8529F8203D2C2CAD3D0CEF') {throw 'Check the CC0 input files'}
$p="$root/godot"
New-Item -ItemType Directory $root,$p,"$root/logs" | Out-Null
Copy-Item "$InputRoot/profile","$InputRoot/source" $root -Recurse
$env:BLENDER_USER_RESOURCES="$root/profile"
$env:BLENDER_USER_CONFIG="$root/profile/config"
$env:BLENDER_USER_EXTENSIONS="$root/profile/extensions"
function Invoke-RecordedProcess($exe,$argv,$log) {
    $ErrorActionPreference='Continue'
    & $exe @argv *> "$root/logs/$log.txt"
    if ($LASTEXITCODE -ne 0) {throw "Stopped at $log"}
}
foreach($series in 'samples01','samples04','final','second'){
    $suffix=''
    $flags=@('--study')
    if ($VerifyCandidate) {$flags+=@('--primary','--ease')}
    elseif ($PrimaryOnly) {$flags+='--primary'}
    if ($Sleeves) {$flags+=@('--sleeves',$Sleeves)}
    if ($series -in 'samples04','second') {$flags+='--second'; $suffix='04'}
    $ids=@('B','A','C')
    if ($series.StartsWith('samples')) {$flags+='--samples'} else {$ids+='Brepeat'}
    foreach($id in $ids){
        $kind=$id.Substring(0,1)
        $params=@('-b','--factory-startup','--disable-autoexec','--python-exit-code','1','--python',"$PSScriptRoot/build.py",'--',$root,"$PSScriptRoot/$kind.json","$series/$id")+$flags
        Invoke-RecordedProcess $Blender $params "$series-$id"
        if ($series -in 'final','second' -and $id -ne 'Brepeat'){
            Copy-Item "$root/builds/$series/$id/character.glb" "$p/$id$suffix.glb"
            Copy-Item "$root/builds/$series/$id/frames.json" "$p/$id$suffix.json"
        }
    }
}
Copy-Item "$root/builds/final/B/low.glb" "$p/low.glb"
Set-Content "$p/project.godot" -Value 'config_version=5' -Encoding ascii
Invoke-RecordedProcess $Godot @('--path',$p,'--headless','--import') 'import'
foreach ($name in 'check','pose_check'){
    Copy-Item "$PSScriptRoot/$name.gd" "$p/$name.gd"
    Invoke-RecordedProcess $Godot @('--path',$p,'--rendering-method','gl_compatibility','--script',"res://$name.gd",'--quit-after','240') $name
}
Invoke-RecordedProcess 'G:/GameDev/Tools/ComfyUI/python_embeded/python.exe' @('-B',"$PSScriptRoot/deform_plates.py",$root) 'plates'
$failed=0
foreach ($name in 'audit','deform_audit'){
    & 'G:/GameDev/Tools/5.3/python/bin/python.exe' -B "$PSScriptRoot/$name.py" $root
    $failed+=$LASTEXITCODE
}
if ($failed) {throw "Review $root/manifests for failed checks"}

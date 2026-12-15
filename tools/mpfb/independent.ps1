param([Parameter(Mandatory)][string]$Root,[Parameter(Mandatory)][string]$Run,[switch]$Primary,[switch]$Ease,[string]$Sleeves)
$ErrorActionPreference='Stop'
if ($Run -notmatch '^[a-zA-Z0-9]+$' -or !(Test-Path "$Root/manifests/extra.json")) {throw 'Expected completed series and fresh run label'}
$env:BLENDER_USER_RESOURCES="$Root/profile"
$env:BLENDER_USER_CONFIG="$Root/profile/config"
$env:BLENDER_USER_EXTENSIONS="$Root/profile/extensions"
foreach ($s in '04','01'){
    foreach ($id in 'B','A','C'){
        $dest="$Run$s/$id"
        if(Test-Path "$Root/builds/$dest"){throw 'Use a fresh run label'}
        $params=@('-b','--factory-startup','--disable-autoexec','--python-exit-code','1','--python',"$PSScriptRoot/independent.py",'--',$Root,"$PSScriptRoot/$id.json",$dest,'--study')
        if($s -eq '04'){$params+='--second'}
        if($Primary){$params+='--primary'}
        if($Ease){$params+='--ease'}
        if($Sleeves){$params+=@('--sleeves',$Sleeves)}
        $log="$Root/logs/$Run$s$id.log"
        $ErrorActionPreference='Continue'
        & G:/GameDev/Tools/blender.exe @params *> $log
        $ErrorActionPreference='Stop'
        if($LASTEXITCODE -ne 0 -or !(Test-Path "$Root/builds/$dest/transfer.json")){throw "Inspect $log"}
    }
}

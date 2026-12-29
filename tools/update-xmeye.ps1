[CmdletBinding()]
param([string]$VlcDirectory, [string]$RestoreFrom)
$ErrorActionPreference='Stop'
$principal=New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $argsList=@('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $PSCommandPath))
    if ($VlcDirectory) { $argsList+=@('-VlcDirectory',('"{0}"' -f $VlcDirectory)) }
    if ($RestoreFrom) { $argsList+=@('-RestoreFrom',('"{0}"' -f $RestoreFrom)) }
    $p=Start-Process powershell.exe -Verb RunAs -ArgumentList $argsList -Wait -PassThru
    exit $p.ExitCode
}
if (-not [Environment]::Is64BitProcess) { throw 'Usa PowerShell de 64 bits.' }
function Test-Vlc([string]$dir) {
    if (-not $dir) { return $false }
    return [IO.File]::Exists([IO.Path]::Combine($dir,'libvlc.dll')) -and
           [IO.File]::Exists([IO.Path]::Combine($dir,'plugins\demux\libxmeye_plugin.dll'))
}
if (-not $VlcDirectory) {
    $c=@()
    $config=Join-Path $env:LOCALAPPDATA 'XmEyeThumbnails\vlc-path.txt'
    if (Test-Path $config) { $c+=([IO.File]::ReadAllText($config).Trim()) }
    if ($env:ProgramFiles) {
        $c+=[IO.Path]::Combine($env:ProgramFiles,'VideoLAN','VLC')
        $c+=[IO.Path]::Combine($env:ProgramFiles,'VideoLAN.VLC')
    }
    foreach ($key in @('HKCU:\Software\VideoLAN\VLC','HKLM:\Software\VideoLAN\VLC')) {
        $entry=Get-ItemProperty $key -ErrorAction SilentlyContinue
        if ($entry -and $entry.InstallDir) { $c+=[string]$entry.InstallDir }
    }
    $VlcDirectory=$c | Where-Object { Test-Vlc $_ } | Select-Object -First 1
}
if (-not (Test-Vlc $VlcDirectory)) { throw 'Indica -VlcDirectory con la carpeta de VLC x64 que contiene el modulo XMEye.' }
if (Get-Process | Where-Object { $_.ProcessName -in @('vlc','thumb-worker') }) { throw 'Cierra VLC y espera a que terminen las miniaturas antes de actualizar.' }
$source=if ($RestoreFrom) { $RestoreFrom } else { Join-Path $PSScriptRoot 'libxmeye_plugin.dll' }
if (-not (Test-Path -LiteralPath $source -PathType Leaf)) { throw 'No se encuentra la DLL de origen.' }
$dest=Join-Path $VlcDirectory 'plugins\demux\libxmeye_plugin.dll'
$oldHash=(Get-FileHash -LiteralPath $dest -Algorithm SHA256).Hash
$newHash=(Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
if ($oldHash -eq $newHash) { Write-Output 'La DLL ya esta actualizada.'; exit 0 }
$backupDir=Join-Path $env:ProgramData ('XmEyeDemux\Backups\'+[guid]::NewGuid().ToString())
New-Item -ItemType Directory -Force $backupDir | Out-Null
$backup=Join-Path $backupDir 'libxmeye_plugin.dll'
Copy-Item -LiteralPath $dest -Destination $backup
if ((Get-FileHash $backup -Algorithm SHA256).Hash -ne $oldHash) { throw 'La copia de seguridad no coincide.' }
try {
    Copy-Item -LiteralPath $source -Destination $dest -Force
    if ((Get-FileHash $dest -Algorithm SHA256).Hash -ne $newHash) { throw 'Hash de destino incorrecto.' }
} catch {
    Copy-Item -LiteralPath $backup -Destination $dest -Force
    throw
}
@{date=(Get-Date).ToString('o'); destination=$dest; backup=$backup; previousSha256=$oldHash; installedSha256=$newHash} |
    ConvertTo-Json | Set-Content (Join-Path $backupDir 'receipt.json') -Encoding UTF8
Write-Output "Actualizacion verificada. Copia anterior: $backup"

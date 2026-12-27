# Instala OpenGlass ARM64 a mano (Windows 11 24H2). Ejecutar como administradora.
# Repite los pasos del instalador oficial, con una diferencia: el servicio queda
# en arranque MANUAL, para que un fallo se cure con solo reiniciar.
param([switch]$Siempre, [switch]$Quitar)
$ErrorActionPreference = 'Stop'

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole('Administrators')
if (-not $admin) { Write-Host 'Abre PowerShell como administradora y vuelve a intentar.' -ForegroundColor Yellow; return }

$app  = "$env:ProgramFiles\OpenGlass"
$data = "$env:ProgramData\OpenGlass"
$svc  = 'OpenGlassHost'

if ($Quitar) {
    if (Get-Service $svc -ErrorAction SilentlyContinue) {
        Stop-Service $svc -Force -ErrorAction SilentlyContinue
        sc.exe delete $svc | Out-Null
    }
    Write-Host 'Servicio quitado. Reinicia y luego puedes borrar:' -ForegroundColor Green
    Write-Host "  $app`n  $data"
    return
}

if ($Siempre) {
    sc.exe config $svc start= auto | Out-Null
    if ($LASTEXITCODE) { Write-Host 'No encontre el servicio. Instala primero.' -ForegroundColor Yellow; return }
    Write-Host 'Listo: el vidrio arrancara solo con Windows.' -ForegroundColor Green
    return
}

# --- Comprobaciones ---
$build = [Environment]::OSVersion.Version.Build
if ($build -ne 26100) { Write-Host "Esto es para 24H2 (26100) y tienes $build. No hago nada." -ForegroundColor Yellow; return }
if (Get-Service $svc -ErrorAction SilentlyContinue) { Write-Host 'Ya esta instalado. Usa -Quitar primero.' -ForegroundColor Yellow; return }

$host_exe = Get-ChildItem $PSScriptRoot -Recurse -Filter 'OpenGlassHost.exe' | Select-Object -First 1
if (-not $host_exe) { Write-Host 'No encuentro OpenGlassHost.exe. Pon este script dentro de la carpeta descomprimida.' -ForegroundColor Yellow; return }
$src = $host_exe.DirectoryName
$files = "$src\OpenGlassHost.exe", "$src\OpenGlassGUI.exe", "$src\legacy\OpenGlass.dll"
foreach ($f in $files) {
    if (-not (Test-Path $f)) { Write-Host "Falta $f" -ForegroundColor Yellow; return }
    $b = [IO.File]::ReadAllBytes($f)
    $pe = [BitConverter]::ToInt32($b, 0x3C)
    if ([BitConverter]::ToUInt16($b, $pe + 4) -ne 0xAA64) { Write-Host "$f no es ARM64. No instalo nada." -ForegroundColor Red; return }
}

# --- Archivos ---
New-Item $app -ItemType Directory -Force | Out-Null
Copy-Item $files $app -Force
'symbols','dumps','Presets','Configuration' | ForEach-Object { New-Item "$data\$_" -ItemType Directory -Force | Out-Null }

# --- Permisos, los mismos del instalador oficial ---
$sys = '*S-1-5-18:(OI)(CI)F'; $adm = '*S-1-5-32-544:(OI)(CI)F'
$rx  = '*S-1-5-32-545:(OI)(CI)RX', '*S-1-5-90-0:(OI)(CI)RX'
function Permisos($ruta, [string[]]$reglas) {
    icacls.exe $ruta /inheritance:r /grant:r $reglas | Out-Null
    if ($LASTEXITCODE) { throw "No pude poner permisos en $ruta" }
}
Permisos $app  (@($sys, $adm) + $rx)
Permisos $data (@($sys, $adm) + $rx)
Permisos "$data\symbols" @($sys, $adm, '*S-1-5-32-545:(OI)(CI)R', '*S-1-5-90-0:(OI)(CI)RWD')
Permisos "$data\dumps"   @($sys, $adm, '*S-1-5-90-0:(OI)(CI)M')
Permisos "$data\Presets" (@($sys, $adm) + $rx)
Permisos "$data\Configuration" (@($sys, $adm) + $rx)
Permisos "$app\OpenGlassHost.exe" @('*S-1-5-18:F', '*S-1-5-32-544:D')

# --- Servicio ---
New-Service -Name $svc -BinaryPathName "`"$app\OpenGlassHost.exe`"" -DisplayName 'OpenGlass Host Service' -StartupType Manual | Out-Null
Write-Host 'Instalado. Enciendo el vidrio: no muevas nada por un minuto.' -ForegroundColor Cyan
Start-Service $svc
Start-Sleep 5
Get-Service $svc | Format-Table Name, Status, StartType
Write-Host 'Si se ve bien, abre OpenGlassGUI en C:\Program Files\OpenGlass.'
Write-Host 'Si se vuelve loco, reinicia: no arranca solo hasta que uses -Siempre.'

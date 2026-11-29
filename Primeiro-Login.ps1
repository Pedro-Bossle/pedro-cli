<#
    Primeiro login após formatar — devbossle
    Fica no pendrive (pasta pedro) e roda sozinho no 1º login quando a instalação foi feita
    com o pendrive preparado pelo "pedro --pendrive".

    1. Instala drivers SEM internet:
         - tudo da pasta pedro\drivers de qualquer pendrive/HD conectado
         - os drivers de um backup do pedro feito NESTE MESMO MODELO de PC (pedro-backup)
    2. Espera a internet (Wi-Fi/cabo)
    3. Instala o comando pedro e abre o menu
#>

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`""
    exit
}

$Host.UI.RawUI.WindowTitle = 'pedro • primeiro login'
Write-Host ''
Write-Host '   >devbossle_  primeiro login' -ForegroundColor Green
Write-Host '  ─────────────────────────────────────────────' -ForegroundColor DarkGray

$model = (Get-CimInstance Win32_ComputerSystem).Model
Write-Host "  PC: $((Get-CimInstance Win32_ComputerSystem).Manufacturer) $model" -ForegroundColor DarkGray

# 1. Drivers offline
$dirs = @()
foreach ($root in (Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Root -ne "$env:SystemDrive\" } | ForEach-Object Root)) {
    $generic = Join-Path $root 'pedro\drivers'
    if (Get-ChildItem $generic -Recurse -Filter *.inf -ErrorAction SilentlyContinue | Select-Object -First 1) { $dirs += $generic }
    foreach ($b in Get-ChildItem (Join-Path $root 'pedro-backup') -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending) {
        $manifest = Join-Path $b.FullName 'backup.json'
        $drv = Join-Path $b.FullName 'drivers'
        if (-not (Test-Path $manifest) -or -not (Test-Path $drv)) { continue }
        $m = Get-Content $manifest -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($m.Modelo -and $m.Modelo -eq $model) { $dirs += $drv; Write-Host "  Backup deste modelo encontrado: $($b.Name)" -ForegroundColor Cyan; break }
    }
}

if ($dirs.Count -eq 0) {
    Write-Host '  Nenhum driver offline encontrado (pedro\drivers ou backup deste modelo).' -ForegroundColor DarkGray
} else {
    foreach ($d in $dirs) {
        Write-Host "  Instalando drivers de $d ..." -ForegroundColor Cyan
        pnputil /add-driver "$d\*.inf" /subdirs /install | Out-Null
        Write-Host '    ✓ pronto' -ForegroundColor Green
    }
    Start-Sleep 5   # dá tempo do Wi-Fi aparecer
}

# 2. Esperar internet
function Test-Net { try { (Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com' -Method Head -TimeoutSec 5) | Out-Null; $true } catch { Test-Connection 1.1.1.1 -Count 1 -Quiet } }
if (-not (Test-Net)) {
    Write-Host ''
    Write-Host '  Sem internet. Conecte no Wi-Fi (ícone de rede na barra de tarefas) ou no cabo.' -ForegroundColor Yellow
    Write-Host '  Se o Wi-Fi não aparecer: falta o driver de rede. Coloque-o na pasta pedro\drivers do pendrive' -ForegroundColor DarkGray
    Write-Host '  (baixe no site do fabricante em outro PC) e rode este arquivo de novo.' -ForegroundColor DarkGray
    Start-Process 'ms-availablenetworks:' -ErrorAction SilentlyContinue
    while (-not (Test-Net)) { Write-Host '  Aguardando internet...' -ForegroundColor DarkGray; Start-Sleep 5 }
}
Write-Host '  ✓ Internet conectada' -ForegroundColor Green

# 3. Instalar o pedro e abrir o menu
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Invoke-RestMethod https://devbossle.com.br/pedro | Invoke-Expression

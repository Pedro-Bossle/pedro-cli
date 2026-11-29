<#
    Backup e restauração — devbossle
    pedro --backup      salva tudo do PC num pendrive/HD externo antes de formatar
    pedro --restaurar   devolve o backup no PC já formatado

    O que entra no backup:
      - Área de Trabalho, Documentos, Imagens, Vídeos, Músicas e Downloads de cada usuário
      - Favoritos do Chrome, Edge e Firefox
      - Redes Wi-Fi salvas (com as senhas)
      - Lista de programas instalados (+ arquivo para reinstalar pelo winget)
      - Drivers do PC
      - Chave de recuperação do BitLocker e chave do Windows gravada na BIOS
#>

$Modo = if ($args -contains '--restaurar') { 'restaurar' } else { 'backup' }

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList ("-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" " + ($args -join ' '))
    exit
}

$Host.UI.RawUI.WindowTitle = "pedro --$Modo"
$Folders = @(
    @{ Name = 'Área de Trabalho'; Dir = 'Desktop';   Known = 'Desktop' }
    @{ Name = 'Documentos';       Dir = 'Documents'; Known = 'MyDocuments' }
    @{ Name = 'Imagens';          Dir = 'Pictures';  Known = 'MyPictures' }
    @{ Name = 'Vídeos';           Dir = 'Videos';    Known = 'MyVideos' }
    @{ Name = 'Músicas';          Dir = 'Music';     Known = 'MyMusic' }
    @{ Name = 'Downloads';        Dir = 'Downloads'; Known = 'Downloads' }
)

# ---------- Saída ----------
$script:Step = 0
$script:LogFile = $null
function Write-Log([string]$m) { if ($script:LogFile) { Add-Content -Path $script:LogFile -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $m) -Encoding UTF8 } }
function Step([string]$t) { $script:Step++; Write-Host ''; Write-Host ("  [{0}] {1}" -f $script:Step, $t) -ForegroundColor Cyan; Write-Log "== $t" }
function Ok([string]$m)   { Write-Host "      ✓ $m" -ForegroundColor Green;  Write-Log "OK  $m" }
function Info([string]$m) { Write-Host "      • $m" -ForegroundColor Gray;   Write-Log "    $m" }
function Warn([string]$m) { Write-Host "      ! $m" -ForegroundColor Yellow; Write-Log "!!  $m" }
function Fail([string]$m) { Write-Host ''; Write-Host "  ✗ $m" -ForegroundColor Red; Write-Host ''; Read-Host '  Enter para sair' | Out-Null; exit 1 }
function Ask([string]$q, [bool]$default = $true) {
    $hint = if ($default) { 'S/n' } else { 's/N' }
    $r = Read-Host "  $q ($hint)"
    if ([string]::IsNullOrWhiteSpace($r)) { return $default }
    return $r -match '^[sSyY]'
}
function Format-Size([double]$bytes) {
    if ($bytes -ge 1GB) { '{0:N1} GB' -f ($bytes / 1GB) } else { '{0:N0} MB' -f ($bytes / 1MB) }
}
function Get-Size($path) {
    if (-not (Test-Path $path)) { return 0 }
    $s = (Get-ChildItem $path -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
    if ($s) { $s } else { 0 }
}
function Header($title) {
    Clear-Host
    Write-Host ''
    Write-Host '  ┌───────────────────────────────────────────┐' -ForegroundColor Blue
    Write-Host ('  │  {0,-41}│' -f $title) -ForegroundColor Blue
    Write-Host '  └───────────────────────────────────────────┘' -ForegroundColor Blue
    Write-Host ("  {0} • {1}" -f (Get-CimInstance Win32_OperatingSystem).Caption, $env:COMPUTERNAME) -ForegroundColor DarkGray
}

# Copia uma pasta com robocopy (rápido, tenta de novo 1 vez, ignora atalhos de sistema)
function Copy-Folder($src, $dst) {
    New-Item -ItemType Directory -Path $dst -Force | Out-Null
    $log = Join-Path $env:TEMP 'pedro-robocopy.log'
    $p = Start-Process robocopy.exe -ArgumentList "`"$src`" `"$dst`" /E /R:1 /W:1 /XJ /MT:16 /NP /NFL /NDL /XF desktop.ini thumbs.db /LOG:`"$log`"" -Wait -PassThru -WindowStyle Hidden
    if ($p.ExitCode -ge 8) { Warn "Alguns arquivos não foram copiados (em uso ou sem permissão). Detalhes: $log" }
    return $p.ExitCode
}

# Pastas do usuário: considera também as que o OneDrive redirecionou
function Get-UserFolderPaths($profilePath, $dir) {
    $paths = @()
    $local = Join-Path $profilePath $dir
    if (Test-Path $local) { $paths += $local }
    $ptNames = @{ Desktop = 'Área de Trabalho'; Documents = 'Documentos'; Pictures = 'Imagens' }
    Get-ChildItem $profilePath -Directory -Filter 'OneDrive*' -ErrorAction SilentlyContinue | ForEach-Object {
        foreach ($name in @($dir, $ptNames[$dir])) {
            if ($name) { $od = Join-Path $_.FullName $name; if (Test-Path $od) { $paths += $od } }
        }
    }
    $paths | Select-Object -Unique
}

# Escolhe um disco de destino/origem que não seja o do Windows
function Select-Drive([string]$purpose) {
    $sys = $env:SystemDrive.TrimEnd(':')
    $vols = @(Get-Volume -ErrorAction SilentlyContinue | Where-Object {
        $_.DriveLetter -and $_.DriveLetter -ne $sys -and $_.DriveType -in 'Removable', 'Fixed' -and $_.Size -gt 0
    } | Sort-Object DriveLetter)
    if ($vols.Count -eq 0) { Fail 'Nenhum pendrive ou HD externo encontrado. Conecte um e rode de novo.' }
    Write-Host ''
    Write-Host "  Onde $purpose`?" -ForegroundColor White
    for ($i = 0; $i -lt $vols.Count; $i++) {
        $v = $vols[$i]
        $tipo = if ($v.DriveType -eq 'Removable') { 'pendrive' } else { 'disco' }
        Write-Host ("   {0}  {1}:  {2,-20} {3,-9} livre: {4}" -f ($i + 1), $v.DriveLetter, $(if ($v.FileSystemLabel) { $v.FileSystemLabel } else { '(sem nome)' }), $tipo, (Format-Size $v.SizeRemaining))
    }
    $c = Read-Host '  Número'
    $n = 0
    if (-not [int]::TryParse($c, [ref]$n) -or $n -lt 1 -or $n -gt $vols.Count) { Fail 'Opção inválida.' }
    return $vols[$n - 1]
}

# ===================================================================
# BACKUP
# ===================================================================
function Start-Backup {
    Header 'pedro --backup  •  antes de formatar'

    # Usuários reais do PC
    Write-Host ''
    Write-Host '  Calculando o tamanho das pastas pessoais...' -ForegroundColor DarkGray
    $profiles = @(Get-CimInstance Win32_UserProfile -ErrorAction SilentlyContinue |
        Where-Object { -not $_.Special -and $_.LocalPath -like "$env:SystemDrive\Users\*" -and (Test-Path $_.LocalPath) })
    $users = foreach ($p in $profiles) {
        $name = Split-Path $p.LocalPath -Leaf
        $size = 0
        foreach ($f in $Folders) { foreach ($path in Get-UserFolderPaths $p.LocalPath $f.Dir) { $size += Get-Size $path } }
        [pscustomobject]@{ Name = $name; Path = $p.LocalPath; Size = $size }
    }

    Write-Host ''
    Write-Host '  Usuários encontrados (pastas pessoais):' -ForegroundColor White
    foreach ($u in $users) { Write-Host ("   • {0,-25} {1}" -f $u.Name, (Format-Size $u.Size)) }
    $total = ($users | Measure-Object Size -Sum).Sum

    $incDownloads = Ask 'Incluir a pasta Downloads?' $true
    if (-not $incDownloads) {
        $total = 0
        foreach ($u in $users) { foreach ($f in $Folders | Where-Object Dir -ne 'Downloads') { foreach ($path in Get-UserFolderPaths $u.Path $f.Dir) { $total += Get-Size $path } } }
    }
    $incDrivers = Ask 'Salvar os drivers do PC? (recomendado, uns 500 MB a 2 GB)' $true

    $drive = Select-Drive 'salvar o backup'
    $need = $total + $(if ($incDrivers) { 2GB } else { 200MB })
    if ($drive.SizeRemaining -lt $need) {
        Warn ("Espaço livre em {0}: {1} • backup estimado: {2}" -f $drive.DriveLetter, (Format-Size $drive.SizeRemaining), (Format-Size $need))
        if (-not (Ask 'Pode não caber. Continuar mesmo assim?' $false)) { exit }
    }
    if ($drive.FileSystem -eq 'FAT32') { Warn 'O pendrive está em FAT32: arquivos maiores que 4 GB não serão copiados. Se tiver vídeos grandes, formate em exFAT.' }

    $root = "$($drive.DriveLetter):\pedro-backup\{0}_{1}" -f $env:COMPUTERNAME, (Get-Date -Format 'yyyy-MM-dd_HHmm')
    New-Item -ItemType Directory -Path $root -Force | Out-Null
    $script:LogFile = Join-Path $root 'log.txt'
    $start = Get-Date
    $csInfo = Get-CimInstance Win32_ComputerSystem
    $manifest = [ordered]@{ Computador = $env:COMPUTERNAME; Fabricante = $csInfo.Manufacturer; Modelo = $csInfo.Model
                            Data = (Get-Date -Format 's'); Usuarios = @(); Downloads = $incDownloads }

    # 1. Pastas pessoais
    Step 'Copiando pastas pessoais'
    foreach ($u in $users) {
        Info "Usuário $($u.Name)"
        foreach ($f in $Folders) {
            if ($f.Dir -eq 'Downloads' -and -not $incDownloads) { continue }
            $i = 0
            foreach ($path in Get-UserFolderPaths $u.Path $f.Dir) {
                $suffix = if ($i -gt 0) { " (OneDrive $i)" } else { '' }
                $dst = Join-Path $root "usuarios\$($u.Name)\$($f.Dir)$suffix"
                Write-Host "        $($f.Name)$suffix..." -ForegroundColor DarkGray
                Copy-Folder $path $dst | Out-Null
                $i++
            }
        }
        $manifest.Usuarios += $u.Name
    }
    Ok 'Pastas copiadas'
    if ($users | Where-Object { Get-ChildItem $_.Path -Directory -Filter 'OneDrive*' -ErrorAction SilentlyContinue }) {
        Info 'Arquivos que estavam só na nuvem do OneDrive foram baixados para copiar — ou continuam seguros na conta Microsoft.'
    }

    # 2. Favoritos
    Step 'Salvando favoritos dos navegadores'
    $running = Get-Process chrome, msedge, firefox -ErrorAction SilentlyContinue
    if ($running) { Warn 'Feche Chrome, Edge e Firefox para garantir que os favoritos fiquem completos.'; Read-Host '  Enter quando fechar' | Out-Null }
    $nb = 0
    foreach ($u in $users) {
        $la = Join-Path $u.Path 'AppData\Local'
        $ra = Join-Path $u.Path 'AppData\Roaming'
        foreach ($b in @(@{ N = 'Chrome'; P = "$la\Google\Chrome\User Data" }, @{ N = 'Edge'; P = "$la\Microsoft\Edge\User Data" })) {
            Get-ChildItem $b.P -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'Bookmarks') } | ForEach-Object {
                $dst = Join-Path $root "navegadores\$($u.Name)\$($b.N)\$($_.Name)"
                New-Item -ItemType Directory -Path $dst -Force | Out-Null
                Copy-Item (Join-Path $_.FullName 'Bookmarks') $dst -Force -ErrorAction SilentlyContinue
                $nb++
            }
        }
        Get-ChildItem "$ra\Mozilla\Firefox\Profiles" -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            $dst = Join-Path $root "navegadores\$($u.Name)\Firefox\$($_.Name)"
            New-Item -ItemType Directory -Path $dst -Force | Out-Null
            Copy-Item (Join-Path $_.FullName 'places.sqlite'), (Join-Path $_.FullName 'favicons.sqlite') $dst -Force -ErrorAction SilentlyContinue
            Get-ChildItem (Join-Path $_.FullName 'bookmarkbackups') -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1 |
                Copy-Item -Destination $dst -Force -ErrorAction SilentlyContinue
            $nb++
        }
    }
    if ($nb) { Ok "$nb perfil(is) de navegador salvos" } else { Info 'Nenhum favorito encontrado' }
    Info 'Senhas salvas no navegador não são copiadas — peça ao cliente para entrar na conta Google/Microsoft do navegador.'

    # 3. Wi-Fi
    Step 'Salvando redes Wi-Fi'
    $wifiDir = Join-Path $root 'wifi'
    New-Item -ItemType Directory -Path $wifiDir -Force | Out-Null
    netsh wlan export profile key=clear folder="$wifiDir" 2>&1 | Out-Null
    $nw = @(Get-ChildItem $wifiDir -Filter *.xml -ErrorAction SilentlyContinue).Count
    if ($nw) { Ok "$nw rede(s) salvas"; Warn 'As senhas do Wi-Fi ficam legíveis nesses arquivos: apague o backup depois de restaurar.' }
    else { Info 'Nenhuma rede Wi-Fi salva (ou o PC não tem Wi-Fi)' }

    # 4. Programas
    Step 'Listando programas instalados'
    $apps = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
                            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
                            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and -not $_.SystemComponent -and $_.DisplayName -notmatch '^(Update for|Security Update|Microsoft Visual C\+\+|KB\d)' } |
        Sort-Object DisplayName -Unique
    $apps | Select-Object DisplayName, DisplayVersion, Publisher | Format-Table -AutoSize | Out-String -Width 200 |
        Set-Content (Join-Path $root 'programas-instalados.txt') -Encoding UTF8
    Ok "$(@($apps).Count) programas listados em programas-instalados.txt"
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        winget export -o (Join-Path $root 'winget-apps.json') --accept-source-agreements --disable-interactivity 2>&1 | Out-Null
        if (Test-Path (Join-Path $root 'winget-apps.json')) { Ok 'Arquivo para reinstalar pelo winget criado' }
    }

    # 5. Drivers
    if ($incDrivers) {
        Step 'Salvando drivers (pode levar alguns minutos)'
        try {
            $d = Export-WindowsDriver -Online -Destination (Join-Path $root 'drivers') -ErrorAction Stop
            Ok "$(@($d).Count) driver(s) salvos"
            Info 'Depois de formatar, eles são instalados sozinhos (antes da internet) se este pendrive/HD estiver conectado no 1º login.'
        } catch { Warn "Não foi possível exportar os drivers: $($_.Exception.Message)" }
    }

    # 6. Chaves
    Step 'Verificando BitLocker e chave do Windows'
    $info = @("Backup de $env:COMPUTERNAME em $(Get-Date -Format 'dd/MM/yyyy HH:mm')", '')
    $cs = Get-CimInstance Win32_ComputerSystem
    $bios = Get-CimInstance Win32_BIOS
    $info += "Fabricante: $($cs.Manufacturer)", "Modelo: $($cs.Model)", "Número de série: $($bios.SerialNumber)", ''
    $oem = (Get-CimInstance SoftwareLicensingService).OA3xOriginalProductKey
    if ($oem) { $info += "Chave do Windows gravada na BIOS: $oem"; Ok 'Chave do Windows da BIOS salva' } else { $info += 'Sem chave do Windows na BIOS (licença digital ou chave avulsa).' }
    $info += ''

    $bitlocker = $false
    foreach ($v in Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Fixed' }) {
        $status = manage-bde -status "$($v.DriveLetter):" 2>$null | Out-String
        if ($status -match '(Protection On|Proteção Ativada|Proteção ativada)' -or $status -match '(Fully Encrypted|Totalmente criptografado)') {
            $bitlocker = $true
            $prot = manage-bde -protectors -get "$($v.DriveLetter):" 2>$null | Out-String
            $info += "=== BitLocker na unidade $($v.DriveLetter): ===", $prot
            $pw = [regex]::Matches($prot, '\d{6}(-\d{6}){7}') | ForEach-Object Value
            foreach ($k in $pw) { Warn "BitLocker em $($v.DriveLetter): — chave de recuperação: $k" }
        }
    }
    if (-not $bitlocker) { $info += 'BitLocker: nenhuma unidade criptografada.'; Ok 'Nenhuma unidade com BitLocker' }
    else { Warn 'Disco criptografado! A chave foi salva em informacoes-do-pc.txt. Na formatação, exclua as partições antigas.' }
    $info | Set-Content (Join-Path $root 'informacoes-do-pc.txt') -Encoding UTF8

    # Manifesto e leia-me
    $manifest | ConvertTo-Json | Set-Content (Join-Path $root 'backup.json') -Encoding UTF8
    @(
        "Backup feito pelo pedro (devbossle) em $(Get-Date -Format 'dd/MM/yyyy HH:mm')",
        '',
        'Para restaurar no PC formatado: abra o PowerShell e rode  pedro --restaurar',
        '(ou instale o pedro com:  irm https://devbossle.com.br/pedro | iex  e escolha "Restaurar backup")',
        '',
        'usuarios\        pastas pessoais',
        'navegadores\     favoritos',
        'wifi\            redes Wi-Fi (com senha — apague depois de restaurar)',
        'drivers\         drivers do PC',
        'programas-instalados.txt   o que tinha instalado',
        'informacoes-do-pc.txt      modelo, série, chave do Windows e BitLocker'
    ) | Set-Content (Join-Path $root 'LEIA-ME.txt') -Encoding UTF8

    $size = Get-Size $root
    $mins = [math]::Round(((Get-Date) - $start).TotalMinutes, 1)
    Write-Host ''
    Write-Host '  ───────────────────────────────────────────' -ForegroundColor Blue
    Write-Host ("  Backup concluído: {0} em {1} min" -f (Format-Size $size), $mins) -ForegroundColor Green
    Write-Host "  Pasta: $root" -ForegroundColor DarkGray
    Write-Host '  Confira se os arquivos importantes estão lá antes de formatar!' -ForegroundColor Yellow
    if (Ask 'Abrir a pasta do backup agora?' $true) { Start-Process explorer.exe $root }
}

# ===================================================================
# RESTAURAR
# ===================================================================
function Get-KnownFolder($known) {
    if ($known -eq 'Downloads') {
        $p = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders' -ErrorAction SilentlyContinue).'{374DE290-123F-4565-9164-39C4925E467B}'
        if ($p) { return [Environment]::ExpandEnvironmentVariables($p) }
        return Join-Path $env:USERPROFILE 'Downloads'
    }
    return [Environment]::GetFolderPath($known)
}

function Start-Restore {
    Header 'pedro --restaurar  •  devolver o backup'

    $backups = @()
    foreach ($v in Get-Volume -ErrorAction SilentlyContinue | Where-Object DriveLetter) {
        $base = "$($v.DriveLetter):\pedro-backup"
        if (Test-Path $base) { $backups += Get-ChildItem $base -Directory | Where-Object { Test-Path (Join-Path $_.FullName 'backup.json') } }
    }
    $backups = @($backups | Sort-Object LastWriteTime -Descending)
    if ($backups.Count -eq 0) { Fail 'Nenhum backup do pedro encontrado. Conecte o pendrive/HD onde está a pasta pedro-backup.' }

    Write-Host ''
    Write-Host '  Backups encontrados:' -ForegroundColor White
    for ($i = 0; $i -lt $backups.Count; $i++) { Write-Host ("   {0}  {1}" -f ($i + 1), $backups[$i].FullName) }
    $c = Read-Host '  Qual restaurar? (número)'
    $n = 0
    if (-not [int]::TryParse($c, [ref]$n) -or $n -lt 1 -or $n -gt $backups.Count) { Fail 'Opção inválida.' }
    $root = $backups[$n - 1].FullName
    $manifest = Get-Content (Join-Path $root 'backup.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $script:LogFile = Join-Path $env:TEMP ("pedro-restaurar-{0}.txt" -f (Get-Date -Format 'yyyyMMdd_HHmm'))

    # Qual usuário do backup vai para a conta atual
    $users = @($manifest.Usuarios)
    $from = $users[0]
    if ($users.Count -gt 1) {
        Write-Host ''
        Write-Host "  Qual usuário do backup restaurar na conta atual ($env:USERNAME)?" -ForegroundColor White
        for ($i = 0; $i -lt $users.Count; $i++) { Write-Host ("   {0}  {1}" -f ($i + 1), $users[$i]) }
        $c = Read-Host '  Número'
        if ([int]::TryParse($c, [ref]$n) -and $n -ge 1 -and $n -le $users.Count) { $from = $users[$n - 1] } else { Fail 'Opção inválida.' }
    }
    Info "Restaurando os arquivos de '$from' na conta '$env:USERNAME'"
    $doFiles   = Ask 'Restaurar as pastas pessoais?' $true
    $doWifi    = (Test-Path (Join-Path $root 'wifi')) -and (Ask 'Restaurar as redes Wi-Fi?' $true)
    $doDrivers = (Test-Path (Join-Path $root 'drivers')) -and (Ask 'Instalar os drivers do backup?' $true)
    $doBook    = (Test-Path (Join-Path $root "navegadores\$from")) -and (Ask 'Restaurar os favoritos dos navegadores?' $true)
    $doApps    = (Test-Path (Join-Path $root 'winget-apps.json')) -and (Ask 'Reinstalar TODOS os programas que tinha antes (winget)? Pode demorar bastante' $false)

    if ($doFiles) {
        Step 'Restaurando pastas pessoais'
        $userRoot = Join-Path $root "usuarios\$from"
        foreach ($dir in Get-ChildItem $userRoot -Directory -ErrorAction SilentlyContinue) {
            $f = $Folders | Where-Object { $dir.Name -like "$($_.Dir)*" } | Select-Object -First 1
            if (-not $f) { continue }
            $dst = Get-KnownFolder $f.Known
            Write-Host "        $($f.Name) → $dst" -ForegroundColor DarkGray
            Copy-Folder $dir.FullName $dst | Out-Null
        }
        Ok 'Pastas restauradas (nada que já existia foi apagado)'
    }

    if ($doWifi) {
        Step 'Restaurando redes Wi-Fi'
        $nw = 0
        foreach ($x in Get-ChildItem (Join-Path $root 'wifi') -Filter *.xml) {
            netsh wlan add profile filename="$($x.FullName)" user=all 2>&1 | Out-Null
            if ($LASTEXITCODE -eq 0) { $nw++ }
        }
        Ok "$nw rede(s) Wi-Fi adicionadas"
    }

    if ($doDrivers) {
        Step 'Instalando drivers (pode levar alguns minutos)'
        $out = pnputil /add-driver "$(Join-Path $root 'drivers')\*.inf" /subdirs /install 2>&1 | Out-String
        Write-Log $out
        if ($out -match '(Added driver packages|Pacotes de driver adicionados):\s*(\d+)') { Ok "$($Matches[2]) pacote(s) de driver adicionados" } else { Ok 'Drivers processados (detalhes no log)' }
    }

    if ($doBook) {
        Step 'Restaurando favoritos'
        if (Get-Process chrome, msedge -ErrorAction SilentlyContinue) { Warn 'Feche o Chrome/Edge para restaurar os favoritos.'; Read-Host '  Enter quando fechar' | Out-Null }
        $map = @{ Chrome = "$env:LOCALAPPDATA\Google\Chrome\User Data"; Edge = "$env:LOCALAPPDATA\Microsoft\Edge\User Data" }
        foreach ($b in 'Chrome', 'Edge') {
            $src = Join-Path $root "navegadores\$from\$b"
            if (-not (Test-Path $src)) { continue }
            foreach ($prof in Get-ChildItem $src -Directory) {
                $dstDir = Join-Path $map[$b] $prof.Name
                New-Item -ItemType Directory -Path $dstDir -Force | Out-Null
                $dst = Join-Path $dstDir 'Bookmarks'
                if (Test-Path $dst) { Copy-Item $dst "$dst.antes-do-pedro" -Force }
                Copy-Item (Join-Path $prof.FullName 'Bookmarks') $dst -Force
                Info "$b ($($prof.Name)) restaurado"
            }
        }
        $ff = Join-Path $root "navegadores\$from\Firefox"
        if (Test-Path $ff) {
            $dstFf = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Favoritos do Firefox (backup)'
            Copy-Item $ff $dstFf -Recurse -Force
            Info 'Firefox: os favoritos foram para a Área de Trabalho. No Firefox: Favoritos → Gerenciar → Importar e backup → Restaurar → Escolher arquivo (.jsonlz4).'
        }
        Ok 'Favoritos restaurados'
    }

    if ($doApps) {
        Step 'Reinstalando programas (winget)'
        if (Get-Command winget -ErrorAction SilentlyContinue) {
            winget import -i (Join-Path $root 'winget-apps.json') --accept-package-agreements --accept-source-agreements --ignore-unavailable --disable-interactivity 2>&1 |
                ForEach-Object { "$_" } | Where-Object { $_ -match '\w' -and $_ -notmatch '█|▒' } |
                ForEach-Object { Write-Log $_; Write-Host "        $($_.Trim())" -ForegroundColor DarkGray }
            Ok 'Reinstalação concluída'
        } else { Warn 'winget não encontrado — rode o setup inicial primeiro' }
    }

    Write-Host ''
    Write-Host '  ───────────────────────────────────────────' -ForegroundColor Blue
    Write-Host '  Restauração concluída!' -ForegroundColor Green
    Write-Host "  Lista do que tinha instalado: $(Join-Path $root 'programas-instalados.txt')" -ForegroundColor DarkGray
    if (Test-Path (Join-Path $root 'wifi')) { Write-Host '  Lembrete: o backup tem senhas de Wi-Fi em texto — apague-o quando terminar.' -ForegroundColor Yellow }
}

if ($Modo -eq 'restaurar') { Start-Restore } else { Start-Backup }
Write-Host ''
Read-Host '  Enter para fechar' | Out-Null

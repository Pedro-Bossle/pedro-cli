<#
    Revisão de otimização — devbossle
    Uso: pedro --otimizar [opções]

      --completo      também verifica/repara arquivos do sistema (DISM + SFC) e limpa o WinSxS — demora
      --sem-atualizar não atualiza os apps pelo winget
      --silencioso    não pergunta nada nem espera no final (usado pelo agendamento)
      --agendar       agenda a revisão para rodar sozinha a cada 4 semanas (domingo 12h)
      --desagendar    remove o agendamento
#>

$Opt = @{
    Completo   = $args -contains '--completo'
    SemUpdate  = $args -contains '--sem-atualizar'
    Silencioso = $args -contains '--silencioso'
    Agendar    = $args -contains '--agendar'
    Desagendar = $args -contains '--desagendar'
}

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $argList = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" " + ($args -join ' ')
    Start-Process powershell.exe -Verb RunAs -ArgumentList $argList
    exit
}

$Host.UI.RawUI.WindowTitle = 'pedro --otimizar'
$IsWin11 = [Environment]::OSVersion.Version.Build -ge 22000
$LogDir  = Join-Path $env:LOCALAPPDATA 'pedro\logs'
New-Item -ItemType Directory -Path $LogDir -Force | Out-Null
$LogFile = Join-Path $LogDir ("otimizar-{0}.txt" -f (Get-Date -Format 'yyyy-MM-dd_HHmm'))
$TaskName = 'pedro - revisao de otimizacao'

# ---------- Saída ----------
$script:Step = 0
function Write-Log([string]$msg) { Add-Content -Path $LogFile -Value ("[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg) -Encoding UTF8 }
function Step([string]$title) {
    $script:Step++
    Write-Host ''
    Write-Host ("  [{0}] {1}" -f $script:Step, $title) -ForegroundColor Cyan
    Write-Log "== $title"
}
function Ok([string]$m)   { Write-Host "      ✓ $m" -ForegroundColor Green;  Write-Log "OK  $m" }
function Info([string]$m) { Write-Host "      • $m" -ForegroundColor Gray;   Write-Log "    $m" }
function Warn([string]$m) { Write-Host "      ! $m" -ForegroundColor Yellow; Write-Log "!!  $m" }

function Set-Reg($Path, $Name, $Value, $Type = 'DWord') {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}
function Get-FreeGB { [math]::Round((Get-PSDrive $env:SystemDrive.TrimEnd(':')).Free / 1GB, 2) }
function Get-FolderMB($paths) {
    $sum = 0
    foreach ($p in $paths) { $sum += (Get-ChildItem $p -Recurse -Force -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum }
    [math]::Round($sum / 1MB, 0)
}
# Remove um app da Store. Tenta para todos os usuários; se o Windows recusar
# (erro 0x80070002, comum no Win10), remove da conta atual. Confere no final.
function Remove-Bloat($pattern) {
    Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object DisplayName -like $pattern |
        ForEach-Object { try { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction Stop | Out-Null } catch {} }

    $pkgs = @(Get-AppxPackage -AllUsers -Name $pattern -ErrorAction SilentlyContinue)
    if ($pkgs.Count -eq 0) { return @{ Status = 'ausente'; Name = $pattern } }
    $name = $pkgs[0].Name
    foreach ($p in $pkgs) {
        try { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop }
        catch {
            Write-Log "Remoção para todos falhou ($name): $($_.Exception.Message.Split("`n")[0]) — tentando na conta atual"
            try { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop } catch { Write-Log "Falhou também na conta atual: $($_.Exception.Message.Split("`n")[0])" }
        }
    }
    if (Get-AppxPackage -Name $pattern -ErrorAction SilentlyContinue) { return @{ Status = 'falhou'; Name = $name } }
    return @{ Status = 'removido'; Name = $name }
}

function Clear-Paths($label, $paths) {
    $mb = Get-FolderMB $paths
    foreach ($p in $paths) { Remove-Item $p -Recurse -Force -ErrorAction SilentlyContinue }
    $left = Get-FolderMB $paths
    Info ("{0}: {1} MB liberados" -f $label, [math]::Max(0, $mb - $left))
}

# ---------- Agendamento ----------
if ($Opt.Desagendar) {
    Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false -ErrorAction SilentlyContinue
    Write-Host '  Agendamento removido.' -ForegroundColor Green
    if (-not $Opt.Silencioso) { Read-Host '  Enter para sair' | Out-Null }
    exit
}
if ($Opt.Agendar) {
    $pedro = Join-Path $env:LOCALAPPDATA 'pedro\pedro.cmd'
    if (-not (Test-Path $pedro)) { Write-Host '  Instale o comando pedro primeiro (install.ps1).' -ForegroundColor Red; Read-Host | Out-Null; exit 1 }
    $action    = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c `"$pedro`" --otimizar --silencioso"
    $trigger   = New-ScheduledTaskTrigger -Weekly -WeeksInterval 4 -DaysOfWeek Sunday -At 12:00
    $principalT = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 3)
    Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principalT -Settings $settings -Force | Out-Null
    Write-Host '  Agendado: a cada 4 semanas, domingo às 12h (se o PC estiver desligado, roda quando ligar).' -ForegroundColor Green
    Write-Host '  Para remover: pedro --otimizar --desagendar'
    if (-not $Opt.Silencioso) { Read-Host '  Enter para sair' | Out-Null }
    exit
}

# ================= REVISÃO =================
Clear-Host
Write-Host ''
Write-Host '  ┌───────────────────────────────────────────┐' -ForegroundColor Blue
Write-Host '  │   pedro --otimizar  •  revisão do Windows │' -ForegroundColor Blue
Write-Host '  └───────────────────────────────────────────┘' -ForegroundColor Blue
Write-Host ("  {0} • {1}" -f (Get-CimInstance Win32_OperatingSystem).Caption, $env:COMPUTERNAME) -ForegroundColor DarkGray
$freeBefore = Get-FreeGB
$startTime  = Get-Date
Write-Log "Início. Espaço livre: $freeBefore GB. Opções: $($args -join ' ')"

# 1. Limpeza
Step 'Limpando arquivos temporários e caches'
Clear-Paths 'Temporários do usuário' @("$env:TEMP\*")
Clear-Paths 'Temporários do Windows' @("$env:SystemRoot\Temp\*")
Clear-Paths 'Relatórios de erro'     @("$env:ProgramData\Microsoft\Windows\WER\ReportArchive\*", "$env:ProgramData\Microsoft\Windows\WER\ReportQueue\*")
Clear-Paths 'Cache dos navegadores'  @(
    "$env:LOCALAPPDATA\Google\Chrome\User Data\*\Cache\Cache_Data\*",
    "$env:LOCALAPPDATA\Google\Chrome\User Data\*\Code Cache\*",
    "$env:LOCALAPPDATA\Microsoft\Edge\User Data\*\Cache\Cache_Data\*",
    "$env:LOCALAPPDATA\Microsoft\Edge\User Data\*\Code Cache\*",
    "$env:LOCALAPPDATA\Mozilla\Firefox\Profiles\*\cache2\*")
Info 'Senhas, histórico e logins dos navegadores NÃO são apagados.'

Stop-Service wuauserv, bits -Force -ErrorAction SilentlyContinue
Clear-Paths 'Cache do Windows Update' @("$env:SystemRoot\SoftwareDistribution\Download\*")
Start-Service wuauserv, bits -ErrorAction SilentlyContinue

try { Delete-DeliveryOptimizationCache -Force -ErrorAction Stop; Info 'Cache de Otimização de Entrega limpo' } catch {}
Clear-RecycleBin -Force -ErrorAction SilentlyContinue; Info 'Lixeira esvaziada'
ipconfig /flushdns | Out-Null; Info 'Cache de DNS limpo'
Ok 'Limpeza concluída'

# 2. Bloatware que voltou
Step 'Procurando apps indesejados que voltaram'
$Bloat = @(
    'Clipchamp.Clipchamp','Microsoft.BingNews','Microsoft.BingWeather','Microsoft.BingSearch','Microsoft.GetHelp',
    'Microsoft.Getstarted','Microsoft.MicrosoftSolitaireCollection','Microsoft.People','Microsoft.PowerAutomateDesktop',
    'Microsoft.Todos','Microsoft.WindowsFeedbackHub','Microsoft.WindowsMaps','Microsoft.ZuneVideo','Microsoft.MicrosoftOfficeHub',
    'Microsoft.SkypeApp','Microsoft.MixedReality.Portal','Microsoft.Microsoft3DViewer','MicrosoftTeams','Microsoft.549981C3F5F10',
    'king.com.*','BytedancePte.Ltd.TikTok','Facebook.Instagram*','Facebook.Facebook','FACEBOOK.317180B0BB486',
    'SpotifyAB.SpotifyMusic','Disney.37853FC22B2CE','4DF9E0F8.Netflix','AmazonVideo.PrimeVideo','7EE7776C.LinkedInforWindows',
    'PricelinePartnerNetwork.Booking.com*','AdobeSystemsIncorporated.AdobeCreativeCloudExpress','5A894077.McAfeeSecurity'
)
$removed = 0; $failed = 0
foreach ($pkg in $Bloat) {
    $r = Remove-Bloat $pkg
    switch ($r.Status) {
        'removido' { Info "Removido: $($r.Name)"; $removed++ }
        'falhou'   { Warn "Não foi possível remover: $($r.Name)"; $failed++ }
    }
}
if ($removed -eq 0 -and $failed -eq 0) { Ok 'Nenhum app indesejado encontrado' }
else { Ok "$removed app(s) removido(s)$(if ($failed) { ", $failed falharam (veja o log)" })" }

# Antivírus de teste que podem ter voltado
$junk = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -like 'McAfee*' -or $_.DisplayName -like 'Norton*' -or $_.DisplayName -like 'WildTangent*' -or $_.DisplayName -like 'WebAdvisor*' }
foreach ($j in $junk) { Warn "Encontrado: $($j.DisplayName) — rode 'pedro --setup-inicial' (aba Fabricante / Antivírus) para remover" }

# 3. Reaplicar ajustes que atualizações costumam desfazer
Step 'Reaplicando ajustes de privacidade e desempenho'
Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 0
foreach ($svc in 'DiagTrack', 'dmwappushservice') {
    Stop-Service $svc -Force -ErrorAction SilentlyContinue
    Set-Service  $svc -StartupType Disabled -ErrorAction SilentlyContinue
}
$cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
foreach ($n in 'SilentInstalledAppsEnabled','SystemPaneSuggestionsEnabled','SoftLandingEnabled','SubscribedContent-338388Enabled',
               'SubscribedContent-338389Enabled','SubscribedContent-353694Enabled','SubscribedContent-353696Enabled',
               'SubscribedContent-310093Enabled','OemPreInstalledAppsEnabled','PreInstalledAppsEnabled') { Set-Reg $cdm $n 0 }
Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0
Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1
Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 1
Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 0
Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0
Set-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
if ($IsWin11) {
    Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
    Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
}
Ok 'Telemetria, anúncios, Bing, Widgets e Copilot continuam desativados'

# 4. Disco
Step 'Otimizando o disco'
try {
    $part = Get-Partition -DriveLetter $env:SystemDrive.TrimEnd(':') -ErrorAction Stop
    $disk = Get-PhysicalDisk | Where-Object DeviceId -eq $part.DiskNumber
    if ($disk.MediaType -eq 'SSD' -or $disk.MediaType -eq 'Unspecified') {
        Optimize-Volume -DriveLetter $env:SystemDrive.TrimEnd(':') -ReTrim -ErrorAction Stop | Out-Null
        Ok 'SSD: TRIM executado'
    } else {
        Optimize-Volume -DriveLetter $env:SystemDrive.TrimEnd(':') -Defrag -ErrorAction Stop | Out-Null
        Ok 'HD: desfragmentação executada'
    }
    $health = ($disk | Select-Object -First 1).HealthStatus
    if ($health -and $health -ne 'Healthy') { Warn "Saúde do disco: $health — faça backup e verifique o disco!" } else { Ok 'Saúde do disco: OK' }
} catch { Warn "Não foi possível otimizar o disco: $($_.Exception.Message)" }

# 5. Atualizar apps
if (-not $Opt.SemUpdate) {
    Step 'Atualizando aplicativos (winget)'
    if (Get-Command winget -ErrorAction SilentlyContinue) {
        Info 'Isso pode levar alguns minutos — o progresso aparece abaixo.'
        winget upgrade --all --silent --accept-package-agreements --accept-source-agreements --disable-interactivity 2>&1 |
            ForEach-Object { "$_" } |
            Where-Object { $_ -match '\w' -and $_ -notmatch '█|▒|^\s*[-\\|/]\s*$' } |
            ForEach-Object {
                Write-Log $_
                Write-Host "        $($_.Trim())" -ForegroundColor DarkGray
            }
        Ok 'Atualização concluída'
    } else { Warn 'winget não encontrado — pulando' }
}

# 6. Reparo completo (opcional)
if ($Opt.Completo) {
    Step 'Verificando e reparando arquivos do sistema (pode levar 10-30 min)'
    Info 'DISM /RestoreHealth...'
    DISM /Online /Cleanup-Image /RestoreHealth | Out-Null
    Info 'SFC /scannow...'
    $sfc = sfc /scannow | Out-String
    $sfc = $sfc -replace "`0", ''
    if ($sfc -match 'did not find|não encontrou') { Ok 'Nenhum arquivo corrompido' }
    elseif ($sfc -match 'successfully repaired|reparou') { Ok 'Arquivos corrompidos foram reparados' }
    else { Warn 'Verifique o resultado em C:\Windows\Logs\CBS\CBS.log' }
    Info 'Limpando componentes antigos do Windows (WinSxS)...'
    DISM /Online /Cleanup-Image /StartComponentCleanup | Out-Null
    Ok 'Reparo concluído'
}

# Dispositivos sem driver
Step 'Verificando drivers'
$badDevices = @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
    Where-Object { $_.ConfigManagerErrorCode -and $_.ConfigManagerErrorCode -notin 22, 45 } |
    ForEach-Object { if ($_.Name) { $_.Name } else { $_.DeviceID } } | Sort-Object -Unique)
if ($badDevices.Count) {
    foreach ($d in $badDevices) { Warn "Sem driver / com problema: $d" }
    Info "Rode 'pedro --setup-inicial' só com o item 'Drivers que faltam' (aba Drivers) para buscar automaticamente."
} else { Ok 'Todos os dispositivos estão com driver' }

$audioOut = @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.Status -eq 'OK' -and $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' })
if ($audioOut.Count -eq 0) {
    Restart-Service AudioEndpointBuilder -Force -ErrorAction SilentlyContinue
    Start-Service Audiosrv -ErrorAction SilentlyContinue
    Start-Sleep 5
    $audioOut = @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.Status -eq 'OK' -and $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' })
}
if ($audioOut.Count -eq 0) { Warn 'Nenhuma saída de som funcionando: instale o driver de áudio do fabricante (Intel Smart Sound Technology + Realtek/Cirrus, nessa ordem).' }
else { Ok 'Som funcionando' }

# 7. Relatório de inicialização
Step 'Programas que abrem junto com o Windows'
# Mesma fonte do Gerenciador de Tarefas: chaves Run + pastas Inicializar, filtrando os itens
# desabilitados (StartupApproved: 1º byte par = habilitado, ímpar = desabilitado).
function Test-StartupEnabled($approvedKey, $name) {
    $v = (Get-ItemProperty $approvedKey -Name $name -ErrorAction SilentlyContinue).$name
    if (-not $v) { return $true }
    return ($v[0] % 2) -eq 0
}
$sa = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
$sources = @(
    @{ Key = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run';             Approved = "HKCU:\$sa\Run" }
    @{ Key = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run';             Approved = "HKLM:\$sa\Run" }
    @{ Key = 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run'; Approved = "HKLM:\$sa\Run32" }
)
$startup = @()
foreach ($s in $sources) {
    $props = Get-ItemProperty $s.Key -ErrorAction SilentlyContinue
    if (-not $props) { continue }
    foreach ($p in $props.PSObject.Properties | Where-Object { $_.Name -notlike 'PS*' }) {
        if (Test-StartupEnabled $s.Approved $p.Name) { $startup += $p.Name }
    }
}
$folders = @(
    @{ Dir = [Environment]::GetFolderPath('Startup');       Approved = "HKCU:\$sa\StartupFolder" }
    @{ Dir = [Environment]::GetFolderPath('CommonStartup'); Approved = "HKLM:\$sa\StartupFolder" }
)
foreach ($f in $folders) {
    foreach ($file in Get-ChildItem $f.Dir -File -ErrorAction SilentlyContinue | Where-Object Name -ne 'desktop.ini') {
        if (Test-StartupEnabled $f.Approved $file.Name) { $startup += [IO.Path]::GetFileNameWithoutExtension($file.Name) }
    }
}
$startup = @($startup | Sort-Object -Unique)
if ($startup.Count) {
    foreach ($s in $startup) { Info $s }
    Info 'Para desativar algum: Gerenciador de Tarefas (Ctrl+Shift+Esc) > Inicializar'
} else { Ok 'Nenhum programa extra na inicialização' }

# ---------- Resumo ----------
$freeAfter = Get-FreeGB
$freed     = [math]::Round($freeAfter - $freeBefore, 2)
$mins      = [math]::Round(((Get-Date) - $startTime).TotalMinutes, 1)
Write-Host ''
Write-Host '  ───────────────────────────────────────────' -ForegroundColor Blue
Write-Host ("  Espaço liberado: {0} GB   •   Livre agora: {1} GB   •   {2} min" -f [math]::Max(0, $freed), $freeAfter, $mins) -ForegroundColor Green
Write-Host "  Log: $LogFile" -ForegroundColor DarkGray
Write-Log  "Fim. Liberado: $freed GB. Livre: $freeAfter GB."

if (-not (Get-ScheduledTask -TaskName $TaskName -ErrorAction SilentlyContinue) -and -not $Opt.Silencioso) {
    Write-Host ''
    Write-Host "  Dica: 'pedro --otimizar --agendar' faz essa revisão rodar sozinha a cada 4 semanas." -ForegroundColor Yellow
}
if (-not $Opt.Silencioso) { Write-Host ''; Read-Host '  Enter para fechar' | Out-Null }

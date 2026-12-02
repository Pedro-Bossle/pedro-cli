<#
    Setup rápido Windows 10 / 11 — interface gráfica
    devbossle  •  pedro --setup-inicial

    Escolha um perfil no topo (ou marque à mão em cada aba) e clique em "Executar selecionados".
    Log salvo na Área de Trabalho: setup-windows-log.txt
#>

# ---------- Sua marca ----------
$Brand = @{
    Nome     = 'devbossle'
    Site     = 'devbossle.com.br'
    WhatsApp = '(54) 99674-2031'
}
$RepoRaw = 'https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main'

# ---------- Elevação para administrador ----------
$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic
[System.Windows.Forms.Application]::EnableVisualStyles()
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Build    = [Environment]::OSVersion.Version.Build
$IsWin11  = $Build -ge 22000
$OsName   = (Get-CimInstance Win32_OperatingSystem).Caption
$Maker    = (Get-CimInstance Win32_ComputerSystem).Manufacturer
$LogFile  = Join-Path ([Environment]::GetFolderPath('Desktop')) 'setup-windows-log.txt'
$script:NeedExplorerRestart = $false

# App oficial de drivers de cada fabricante
$Vendor = switch -Regex ($Maker) {
    'ASUS'          { @{ Name = 'MyASUS (Microsoft Store)'; Store = 'MyASUS' } }
    'Dell'          { @{ Name = 'Dell Command | Update';     Id = 'Dell.CommandUpdate' } }
    'Lenovo'        { @{ Name = 'Lenovo System Update';      Id = 'Lenovo.SystemUpdate' } }
    'HP|Hewlett'    { @{ Name = 'HP Support Assistant';      Id = 'HP.SupportAssistant' } }
    'Acer'          { @{ Name = 'Acer (site de drivers)';    Url = 'https://www.acer.com/br-pt/support/drivers-and-manuals' } }
    'Samsung'       { @{ Name = 'Samsung Update (Store)';    Store = 'Samsung Update' } }
    'Positivo'      { @{ Name = 'Positivo (site de drivers)'; Url = 'https://www.meupositivo.com.br/suporte' } }
    default         { $null }
}

# Página de drivers do modelo exato (aberta se ainda faltar algum driver no fim)
$Model = (Get-CimInstance Win32_ComputerSystem).Model
$DriverPage = switch -Regex ($Maker) {
    'ASUS' {
        if ($Model -match '([A-Z]{1,2}\d{4}[A-Z]{1,3})') { "https://www.asus.com/supportonly/$($Matches[1].ToLower())/helpdesk_download/" }
        else { 'https://www.asus.com/br/support/' }
    }
    'Dell'       { 'https://www.dell.com/support/home/pt-br?app=drivers' }
    'Lenovo'     { 'https://pcsupport.lenovo.com/br/pt/' }
    'HP|Hewlett' { 'https://support.hp.com/br-pt/drivers' }
    'Acer'       { 'https://www.acer.com/br-pt/support/drivers-and-manuals' }
    'Samsung'    { 'https://www.samsung.com/br/support/' }
    'Positivo'   { 'https://www.meupositivo.com.br/suporte' }
    default      { $null }
}

# ---------- Helpers ----------
function Log([string]$msg, [string]$level = 'info') {
    $line = '[{0}] {1}' -f (Get-Date -Format 'HH:mm:ss'), $msg
    $color = switch ($level) { 'ok' { 'LightGreen' } 'erro' { 'Salmon' } 'aviso' { 'Khaki' } default { 'Gainsboro' } }
    $txtLog.SelectionStart  = $txtLog.TextLength
    $txtLog.SelectionLength = 0
    $txtLog.SelectionColor  = [System.Drawing.Color]::$color
    $txtLog.AppendText($line + "`r`n")
    $txtLog.ScrollToCaret()
    Add-Content -Path $LogFile -Value $line -Encoding UTF8
    [System.Windows.Forms.Application]::DoEvents()
}

function Set-Reg($Path, $Name, $Value, $Type = 'DWord') {
    if (-not (Test-Path $Path)) { New-Item -Path $Path -Force | Out-Null }
    New-ItemProperty -Path $Path -Name $Name -Value $Value -PropertyType $Type -Force | Out-Null
}

# Roda um processo sem travar a janela
function Invoke-Proc($File, $Arguments, [switch]$Visible) {
    $sp = @{ FilePath = $File; PassThru = $true; WindowStyle = $(if ($Visible) { 'Normal' } else { 'Hidden' }) }
    if (-not [string]::IsNullOrWhiteSpace($Arguments)) { $sp.ArgumentList = $Arguments }
    $p = Start-Process @sp
    while (-not $p.HasExited) {
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 150
    }
    return $p.ExitCode
}

# Roda um script PowerShell demorado em segundo plano e mostra o que ele escreve no log da janela.
# O script recebe como 1º argumento o arquivo onde deve escrever o progresso.
function Invoke-Background([string]$code) {
    $id  = [guid]::NewGuid().ToString('N').Substring(0, 8)
    $ps1 = Join-Path $env:TEMP "pedro-bg-$id.ps1"
    $out = Join-Path $env:TEMP "pedro-bg-$id.log"
    [IO.File]::WriteAllText($ps1, $code, (New-Object System.Text.UTF8Encoding($true)))
    New-Item -ItemType File -Path $out -Force | Out-Null
    $p = Start-Process powershell.exe -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$ps1`" `"$out`"" -WindowStyle Hidden -PassThru
    $read = 0
    while ($true) {
        $finished = $p.HasExited
        try {
            $lines = @(Get-Content $out -Encoding UTF8 -ErrorAction Stop)
            for ($i = $read; $i -lt $lines.Count; $i++) { Log "    $($lines[$i])" }
            $read = $lines.Count
        } catch {}
        if ($finished) { break }
        for ($k = 0; $k -lt 10; $k++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
    }
    Remove-Item $ps1 -Force -ErrorAction SilentlyContinue
    return $p.ExitCode
}

# Script dos drivers que faltam (roda em segundo plano)
# Lista dispositivos sem driver e busca no Windows Update — inclusive os drivers "opcionais",
# que o Windows não instala sozinho — instalando só os que servem para esses dispositivos.
# Faz 2 rodadas: alguns dispositivos (ex.: touchpad) só aparecem depois do driver de chipset.
$MissingDriversScript = @'
$out = $args[0]
function W($m) { Add-Content -Path $out -Value $m -Encoding UTF8 }
function Get-Missing {
    @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
        Where-Object { $_.ConfigManagerErrorCode -and $_.ConfigManagerErrorCode -notin 22, 45 })
}
function Name($d) { if ($d.Name) { $d.Name } else { $d.DeviceID } }
# Há alguma saída de som funcionando? (endpoints de reprodução: SWD\MMDEVAPI\{0.0.0....})
function Test-AudioOutput {
    @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.Status -eq 'OK' -and $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' }).Count -gt 0
}
try {
    # Garante que o Windows pode baixar drivers automaticamente
    $k = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\DriverSearching'
    if (-not (Test-Path $k)) { New-Item $k -Force | Out-Null }
    Set-ItemProperty $k -Name SearchOrderConfig -Value 1 -Type DWord
    $p = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
    if (Test-Path $p) { Remove-ItemProperty $p -Name ExcludeWUDriversInQualityUpdate -ErrorAction SilentlyContinue }

    $session = New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID = 'pedro'
    for ($pass = 1; $pass -le 2; $pass++) {
        $missing = Get-Missing
        if ($missing.Count -eq 0) { W 'Todos os dispositivos estão com driver.'; break }
        W "Dispositivos sem driver ($($missing.Count)):"
        foreach ($m in $missing) { W "  • $(Name $m)" }
        $ids = @($missing | ForEach-Object { $_.HardwareID } | Where-Object { $_ } | ForEach-Object { $_.ToUpper() })

        W 'Procurando drivers no Windows Update (inclusive opcionais)...'
        $searcher = $session.CreateUpdateSearcher()
        $searcher.ServerSelection = 2   # Windows Update
        $found = @()
        foreach ($crit in "IsInstalled=0 and Type='Driver' and IsHidden=0 and BrowseOnly=0", "IsInstalled=0 and Type='Driver' and IsHidden=0 and BrowseOnly=1") {
            try { foreach ($u in $searcher.Search($crit).Updates) { $found += $u } } catch {}
        }
        $list = New-Object -ComObject Microsoft.Update.UpdateColl
        $seen = @{}
        foreach ($u in $found) {
            $hw = "$($u.DriverHardwareID)".ToUpper()
            if (-not $hw -or $seen[$u.Identity.UpdateID]) { continue }
            if ($ids -contains $hw) {
                $seen[$u.Identity.UpdateID] = $true
                if (-not $u.EulaAccepted) { $u.AcceptEula() }
                [void]$list.Add($u)
                W "  ↓ $($u.Title)"
            }
        }
        if ($list.Count -eq 0) { W 'O Windows Update não tem driver para esses dispositivos.'; break }
        W "Baixando e instalando $($list.Count) driver(s)..."
        $dl = $session.CreateUpdateDownloader(); $dl.Updates = $list; [void]$dl.Download()
        $inst = $session.CreateUpdateInstaller(); $inst.Updates = $list
        $r = $inst.Install()
        W ("Resultado: {0}{1}" -f $(if ($r.ResultCode -in 2, 3) { 'drivers instalados' } else { "código $($r.ResultCode)" }), $(if ($r.RebootRequired) { ' (reinício necessário)' } else { '' }))
        pnputil /scan-devices 2>&1 | Out-Null
        Start-Sleep 8
    }
    $still = Get-Missing
    if ($still.Count) { W "AINDA SEM DRIVER: $(($still | ForEach-Object { Name $_ }) -join '; ')" }

    # Som: o driver pode estar "instalado" (genérico) e mesmo assim não haver saída de áudio
    $audioOk = Test-AudioOutput
    if (-not $audioOk) {
        W 'Nenhuma saída de som funcionando — reiniciando os serviços de áudio...'
        Restart-Service AudioEndpointBuilder -Force -ErrorAction SilentlyContinue
        Start-Service Audiosrv -ErrorAction SilentlyContinue
        Start-Sleep 5
        $audioOk = Test-AudioOutput
        if ($audioOk) { W 'Som voltou a funcionar.' }
        else { W 'SEM SAÍDA DE SOM: o áudio precisa do driver do fabricante (em notebooks Intel recentes: Intel Smart Sound Technology + Realtek/Cirrus, nessa ordem).' }
    } else { W 'Saída de som funcionando.' }

    if ($still.Count -eq 0 -and $audioOk) { exit 0 }
    exit 2
} catch {
    W "ERRO: $($_.Exception.Message)"
    exit 1
}
'@

# Script do Windows Update (roda em segundo plano)
$WindowsUpdateScript = @'
$out = $args[0]
function W($m) { Add-Content -Path $out -Value $m -Encoding UTF8 }
try {
    $session = New-Object -ComObject Microsoft.Update.Session
    $session.ClientApplicationID = 'pedro'
    W 'Procurando atualizações e drivers (pode levar alguns minutos)...'
    $result = $session.CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0")
    $list = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($u in $result.Updates) {
        if ($u.InstallationBehavior.CanRequestUserInput) { continue }
        if ($u.Title -match 'Feature update|Atualização de recursos|Upgrade to Windows') { W "Pulando (atualização de versão): $($u.Title)"; continue }
        if (-not $u.EulaAccepted) { $u.AcceptEula() }
        [void]$list.Add($u)
        W "• $($u.Title)"
    }
    if ($list.Count -eq 0) { W 'Nenhuma atualização pendente.'; exit 0 }
    W "Baixando $($list.Count) atualização(ões)..."
    $dl = $session.CreateUpdateDownloader(); $dl.Updates = $list; [void]$dl.Download()
    W 'Instalando...'
    $inst = $session.CreateUpdateInstaller(); $inst.Updates = $list
    $r = $inst.Install()
    $txt = switch ($r.ResultCode) { 2 { 'tudo instalado' } 3 { 'instalado, com alguns erros' } 4 { 'falhou' } 5 { 'cancelado' } default { "código $($r.ResultCode)" } }
    W "Resultado: $txt."
    if ($r.RebootRequired) { W 'É preciso reiniciar o PC para concluir.' }
    if ($r.ResultCode -in 2, 3) { exit 0 } else { exit 1 }
} catch {
    $m = $_.Exception.Message
    $hint = switch -Regex ($m) {
        '80240438|8024402C|8024401C|80072EFD|80072EE2|80072EE7' { 'Sem conexão com os servidores do Windows Update. Confira a internet; se for o celular, desligue "Conexão limitada".' }
        '80244022|8024401F|80244018'                            { 'Servidor do Windows Update ocupado/recusou. Tente de novo em alguns minutos.' }
        '80070422'                                              { 'O serviço Windows Update está desativado.' }
        '8024000E|80240016'                                     { 'Outra atualização já está em andamento. Aguarde ou reinicie o PC e tente de novo.' }
        default                                                 { $null }
    }
    W "ERRO: $m"
    if ($hint) { W $hint }
    exit 1
}
'@

# ---------- Catálogo: Otimizações ----------
$Tweaks = @(
    @{ Name = 'Criar ponto de restauração (recomendado)'; On = $true; Action = {
        Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
        Set-Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' 'SystemRestorePointCreationFrequency' 0
        Checkpoint-Computer -Description 'Antes do Setup devbossle' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
    } }
    @{ Name = 'Plano de energia: Alto desempenho'; On = $true; Action = {
        $out = powercfg -duplicatescheme 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c 2>$null
        if ($out -match '([0-9a-f\-]{36})') { powercfg -setactive $Matches[1] } else { throw 'Plano não disponível neste PC' }
    } }
    @{ Name = 'Desativar telemetria e coleta de dados'; On = $true; Action = {
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry' 0
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'DoNotShowFeedbackNotifications' 1
        foreach ($svc in 'DiagTrack', 'dmwappushservice') {
            Stop-Service $svc -Force -ErrorAction SilentlyContinue
            Set-Service  $svc -StartupType Disabled -ErrorAction SilentlyContinue
        }
    } }
    @{ Name = 'Desativar anúncios, dicas e apps sugeridos'; On = $true; Action = {
        $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
        foreach ($n in 'SilentInstalledAppsEnabled','SystemPaneSuggestionsEnabled','SoftLandingEnabled',
                       'SubscribedContent-338388Enabled','SubscribedContent-338389Enabled',
                       'SubscribedContent-353694Enabled','SubscribedContent-353696Enabled',
                       'SubscribedContent-310093Enabled','OemPreInstalledAppsEnabled','PreInstalledAppsEnabled') {
            Set-Reg $cdm $n 0
        }
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' 'Enabled' 0
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' 'DisableWindowsConsumerFeatures' 1
    } }
    @{ Name = 'Remover Bing/web da pesquisa do Iniciar'; On = $true; Action = {
        Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' 'DisableSearchBoxSuggestions' 1
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' 'BingSearchEnabled' 0
        $script:NeedExplorerRestart = $true
    } }
    @{ Name = 'Desativar Copilot e Recall'; On = $true; Win11 = $true; Action = {
        Set-Reg 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' 'TurnOffWindowsCopilot' 1
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis' 1
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'ShowCopilotButton' 0
        Remove-Bloat '*Copilot*' | Out-Null
        $script:NeedExplorerRestart = $true
    } }
    @{ Name = 'Desativar Widgets / Notícias'; On = $true; Action = {
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' 'AllowNewsAndInterests' 0
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds' 'EnableFeeds' 0
        $script:NeedExplorerRestart = $true
    } }
    @{ Name = 'Menu de contexto clássico (botão direito completo)'; On = $true; Win11 = $true; Action = {
        Set-Reg 'HKCU:\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32' '(default)' '' 'String'
        $script:NeedExplorerRestart = $true
    } }
    @{ Name = 'Barra de tarefas alinhada à esquerda'; On = $false; Win11 = $true; Action = {
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'TaskbarAl' 0
        $script:NeedExplorerRestart = $true
    } }
    @{ Name = 'Mostrar extensões de arquivos'; On = $true; Action = {
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'HideFileExt' 0
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'LaunchTo' 1
        $script:NeedExplorerRestart = $true
    } }
    @{ Name = 'Desativar Game DVR (gravação em segundo plano)'; On = $true; Action = {
        Set-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled' 0
        Set-Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\GameDVR' 'AllowGameDVR' 0
    } }
    @{ Name = 'Abrir apps de inicialização sem atraso'; On = $true; Action = {
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Serialize' 'StartupDelayInMSec' 0
    } }
    @{ Name = 'Efeitos visuais: priorizar desempenho'; On = $false; Action = {
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting' 2
        Set-Reg 'HKCU:\Control Panel\Desktop\WindowMetrics' 'MinAnimate' '0' 'String'
        Set-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency' 0
        $script:NeedExplorerRestart = $true
    } }
    @{ Name = 'Desativar hibernação (libera espaço no disco)'; On = $false; Action = {
        powercfg -h off
    } }
    @{ Name = 'Idioma/região pt-BR e fuso horário de Brasília'; On = $true; Action = {
        Set-Culture pt-BR
        Set-WinHomeLocation -GeoId 32
        Set-TimeZone -Id 'E. South America Standard Time'
        Start-Service w32time -ErrorAction SilentlyContinue
        w32tm /resync /force 2>&1 | Out-Null
    } }
    @{ Name = 'Teclado ABNT2 (desmarque se o teclado for americano)'; On = $true; Action = {
        $list = Get-WinUserLanguageList
        $pt = $list | Where-Object LanguageTag -eq 'pt-BR' | Select-Object -First 1
        if (-not $pt) { $list.Insert(0, (New-WinUserLanguageList 'pt-BR')[0]); $pt = $list[0] }
        $pt.InputMethodTips.Clear()
        $pt.InputMethodTips.Add('0416:00010416')
        Set-WinUserLanguageList $list -Force
    } }
    @{ Name = 'Desativar inicialização rápida (evita bugs ao desligar)'; On = $true; Action = {
        Set-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled' 0
    } }
    @{ Name = 'Energia: tela apaga em 15 min e não suspende na tomada'; On = $true; Action = {
        powercfg /change monitor-timeout-ac 15
        powercfg /change standby-timeout-ac 0
        powercfg /change monitor-timeout-dc 5
        powercfg /change standby-timeout-dc 15
    } }
    @{ Name = 'Limpar arquivos temporários'; On = $true; Action = {
        foreach ($p in "$env:TEMP\*", "$env:SystemRoot\Temp\*", "$env:SystemRoot\SoftwareDistribution\Download\*") {
            Remove-Item $p -Recurse -Force -ErrorAction SilentlyContinue
        }
        Clear-RecycleBin -Force -ErrorAction SilentlyContinue
    } }
)

# ---------- Catálogo: Bloatware ----------
$Bloat = @(
    @{ Name = 'Clipchamp';                    Pkg = 'Clipchamp.Clipchamp';                    On = $true }
    @{ Name = 'Notícias (Bing News)';         Pkg = 'Microsoft.BingNews';                     On = $true }
    @{ Name = 'Clima (Bing Weather)';         Pkg = 'Microsoft.BingWeather';                  On = $true }
    @{ Name = 'Bing Search';                  Pkg = 'Microsoft.BingSearch';                   On = $true }
    @{ Name = 'Obter Ajuda';                  Pkg = 'Microsoft.GetHelp';                      On = $true }
    @{ Name = 'Dicas (Get Started)';          Pkg = 'Microsoft.Getstarted';                   On = $true }
    @{ Name = 'Solitaire Collection';         Pkg = 'Microsoft.MicrosoftSolitaireCollection'; On = $true }
    @{ Name = 'Pessoas';                      Pkg = 'Microsoft.People';                       On = $true }
    @{ Name = 'Power Automate';               Pkg = 'Microsoft.PowerAutomateDesktop';         On = $true }
    @{ Name = 'Microsoft To Do';              Pkg = 'Microsoft.Todos';                        On = $true }
    @{ Name = 'Hub de Comentários';           Pkg = 'Microsoft.WindowsFeedbackHub';           On = $true }
    @{ Name = 'Mapas';                        Pkg = 'Microsoft.WindowsMaps';                  On = $true }
    @{ Name = 'Groove / Media Player antigo'; Pkg = 'Microsoft.ZuneMusic';                    On = $false }
    @{ Name = 'Filmes e TV';                  Pkg = 'Microsoft.ZuneVideo';                    On = $true }
    @{ Name = 'Office Hub (propaganda M365)'; Pkg = 'Microsoft.MicrosoftOfficeHub';           On = $true }
    @{ Name = 'Skype';                        Pkg = 'Microsoft.SkypeApp';                     On = $true }
    @{ Name = 'Mixed Reality Portal';         Pkg = 'Microsoft.MixedReality.Portal';          On = $true }
    @{ Name = '3D Viewer';                    Pkg = 'Microsoft.Microsoft3DViewer';            On = $true }
    @{ Name = 'Teams (pessoal)';              Pkg = 'MicrosoftTeams';                         On = $true }
    @{ Name = 'Outlook (novo)';               Pkg = 'Microsoft.OutlookForWindows';            On = $false }
    @{ Name = 'Vincular ao Celular';          Pkg = 'Microsoft.YourPhone';                    On = $false }
    @{ Name = 'Apps Xbox (cuidado se joga)';  Pkg = 'Microsoft.Xbox*';                        On = $false }
    @{ Name = 'Gravador de Voz';              Pkg = 'Microsoft.WindowsSoundRecorder';         On = $false }
    @{ Name = 'Cortana';                      Pkg = 'Microsoft.549981C3F5F10';                On = $true }
    # --- Terceiros que vêm junto com o Windows ---
    @{ Name = 'Candy Crush e jogos King';     Pkg = 'king.com.*';                             On = $true }
    @{ Name = 'TikTok';                       Pkg = 'BytedancePte.Ltd.TikTok';                On = $true }
    @{ Name = 'Instagram';                    Pkg = 'Facebook.Instagram*';                    On = $true }
    @{ Name = 'Facebook';                     Pkg = 'Facebook.Facebook';                      On = $true }
    @{ Name = 'Messenger';                    Pkg = 'FACEBOOK.317180B0BB486';                 On = $true }
    @{ Name = 'Spotify (versão da Store)';    Pkg = 'SpotifyAB.SpotifyMusic';                 On = $true }
    @{ Name = 'Disney+';                      Pkg = 'Disney.37853FC22B2CE';                   On = $true }
    @{ Name = 'Netflix';                      Pkg = '4DF9E0F8.Netflix';                       On = $true }
    @{ Name = 'Prime Video';                  Pkg = 'AmazonVideo.PrimeVideo';                 On = $true }
    @{ Name = 'LinkedIn';                     Pkg = '7EE7776C.LinkedInforWindows';            On = $true }
    @{ Name = 'Booking.com';                  Pkg = 'PricelinePartnerNetwork.Booking.com*';   On = $true }
    @{ Name = 'Adobe Express';                Pkg = 'AdobeSystemsIncorporated.AdobeCreativeCloudExpress'; On = $true }
    @{ Name = 'McAfee (versão da Store)';     Pkg = '5A894077.McAfeeSecurity';                On = $true }
    @{ Name = 'WhatsApp';                     Pkg = '5319275A.WhatsAppDesktop';               On = $false }
)

# ---------- Catálogo: Programas de fabricante / antivírus (Win32) ----------
# Match = nomes como aparecem em "Aplicativos instalados" (aceita *). Appx = pacotes da Store do fabricante.
$Oem = @(
    @{ Name = 'McAfee (todos os produtos)';     On = $true;  Match = @('McAfee*', 'WebAdvisor*');  Appx = @('5A894077.McAfeeSecurity')
       Tip = 'Se sobrar algo do McAfee, use a ferramenta oficial MCPR (McAfee Consumer Product Removal).' }
    @{ Name = 'Norton (todos os produtos)';     On = $true;  Match = @('Norton*');                 Appx = @()
       Tip = 'Se sobrar algo do Norton, use a ferramenta oficial "Norton Remove and Reinstall" (opção Remover).' }
    @{ Name = 'WildTangent Games';              On = $true;  Match = @('WildTangent*', '*Games by WildTangent*'); Appx = @() }
    @{ Name = 'ExpressVPN pré-instalado';       On = $true;  Match = @('ExpressVPN*');             Appx = @() }
    @{ Name = 'Dropbox (oferta / promoção)';    On = $false; Match = @('Dropbox*');                Appx = @('C27EB4BA.DropboxOEM*') }
    @{ Name = 'HP: Wolf Security / Sure Click'; On = $false; Match = @('HP Wolf Security*', 'HP Security Update Service', 'HP Sure Click*', 'HP Sure Sense*'); Appx = @() }
    @{ Name = 'HP: utilitários e propaganda';   On = $false; Match = @('HP Documentation', 'HP Connection Optimizer', 'HP Notifications', 'HP System Default Settings', 'HP Welcome'); Appx = @('AD2F1837.HPPrivacySettings', 'AD2F1837.HPWelcome*', 'AD2F1837.myHP') }
    @{ Name = 'Dell: SupportAssist / Delivery'; On = $false; Match = @('Dell SupportAssist*', 'Dell Digital Delivery*', 'Dell Optimizer*', 'Dell Update*'); Appx = @('DellInc.DellSupportAssistforPCs', 'DellInc.DellDigitalDelivery', 'DellInc.PartnerPromo') }
    @{ Name = 'Lenovo: Vantage / Now / Welcome'; On = $false; Match = @('Lenovo Now*', 'Lenovo Welcome*', 'Lenovo Vantage Service'); Appx = @('E046963F.LenovoCompanion', 'E046963F.LenovoSettingsforEnterprise', 'E0469640.LenovoUtility') }
    @{ Name = 'Acer: Jumpstart / Care Center';  On = $false; Match = @('Acer Jumpstart*', 'Acer Care Center*', 'Acer Collection*', 'Acer Product Registration*', 'Acer Portal*', 'AcerCloud*'); Appx = @('AcerIncorporated.*') }
    @{ Name = 'ASUS: MyASUS / GiftBox';         On = $false; Match = @('ASUS GiftBox*', 'MyASUS*'); Appx = @('B9ECED6F.ASUSPCAssistant', 'B9ECED6F.ASUSGIFTBOX*') }
)

# ---------- Catálogo: Aplicativos (winget) ----------
$Apps = @(
    @{ Name = 'Google Chrome';               Id = 'Google.Chrome';                       On = $true }
    @{ Name = '7-Zip';                       Id = '7zip.7zip';                           On = $true }
    @{ Name = 'VLC Media Player';            Id = 'VideoLAN.VLC';                        On = $true }
    @{ Name = 'Adobe Acrobat Reader';        Id = 'Adobe.Acrobat.Reader.64-bit';         On = $true }
    @{ Name = 'Notepad++';                   Id = 'Notepad++.Notepad++';                 On = $true }
    @{ Name = 'Visual C++ Redist (2015+)';   Id = 'Microsoft.VCRedist.2015+.x64';        On = $true }
    @{ Name = '.NET Desktop Runtime 8';      Id = 'Microsoft.DotNet.DesktopRuntime.8';   On = $true }
    @{ Name = 'Mozilla Firefox';             Id = 'Mozilla.Firefox.pt-BR';               On = $false }
    @{ Name = 'Microsoft 365 (Office)';      Id = 'Microsoft.Office';                    On = $false }
    @{ Name = 'LibreOffice (grátis)';        Id = 'TheDocumentFoundation.LibreOffice';   On = $false }
    @{ Name = 'AnyDesk';                     Id = 'AnyDesk.AnyDesk';                     On = $false }
    @{ Name = 'RustDesk';                    Id = 'RustDesk.RustDesk';                   On = $false }
    @{ Name = 'Discord';                     Id = 'Discord.Discord';                     On = $false }
    @{ Name = 'Zoom';                        Id = 'Zoom.Zoom';                           On = $false }
    @{ Name = 'Steam';                       Id = 'Valve.Steam';                         On = $false }
    @{ Name = 'Java (JRE)';                  Id = 'Oracle.JavaRuntimeEnvironment';       On = $false }
    @{ Name = 'qBittorrent';                 Id = 'qBittorrent.qBittorrent';             On = $false }
    @{ Name = 'Visual Studio Code';          Id = 'Microsoft.VisualStudioCode';          On = $false }
    @{ Name = 'Git';                         Id = 'Git.Git';                             On = $false }
    @{ Name = 'PowerToys';                   Id = 'Microsoft.PowerToys';                 On = $false }
)

# ---------- Catálogo: Drivers e atualizações ----------
# Phase 'early' roda antes de instalar apps (ex.: driver de rede do pendrive); 'late' roda depois.
$DriverItems = @(
    @{ Name = 'Drivers offline: pasta pedro\drivers e backup deste modelo (se houver)'; On = $true; Phase = 'early'; Action = { Install-UsbDrivers } }
)
if ($Vendor) {
    $DriverItems += , @{ Name = "App de drivers do fabricante: $($Vendor.Name)"; On = $true; Phase = 'late'; Action = { Install-VendorTool } }
}
$DriverItems += @(
    @{ Name = 'Windows Update: instalar atualizações e drivers (demora)'; On = $true;  Phase = 'late'; Action = { Invoke-WindowsUpdate } }
    @{ Name = 'Drivers que faltam (Wi-Fi, touchpad, Bluetooth, áudio…) — inclui opcionais'; On = $true; Phase = 'late'; Action = { Install-MissingDrivers } }
    @{ Name = 'Atualizar programas já instalados (winget upgrade)';     On = $false; Phase = 'late'; Action = { Update-AllApps } }
)

# ---------- Catálogo: Finalizar ----------
$FinalItems = @(
    @{ Name = "Marca $($Brand.Nome) em Configurações → Sobre (contato de suporte)"; On = $true; Action = { Set-Branding } }
    @{ Name = "Atalho ""Suporte $($Brand.Nome)"" (RustDesk) na Área de Trabalho";   On = $true; Action = { Add-SupportShortcut } }
    @{ Name = 'Instalar o comando pedro e agendar otimização a cada 4 semanas';      On = $true; Action = { Install-PedroAndSchedule } }
    @{ Name = 'Gerar laudo do PC na Área de Trabalho (abre no fim)';                 On = $true; Action = { $script:WantLaudo = $true } }
)

# ---------- Perfis ----------
# Apps = lista exata de apps marcados. On/Off = itens de outras abas para marcar/desmarcar além do padrão.
$BasicApps = @('Google Chrome', '7-Zip', 'VLC Media Player', 'Adobe Acrobat Reader', 'Visual C++ Redist (2015+)', '.NET Desktop Runtime 8')
$Presets = [ordered]@{
    'Padrão'         = @{}
    'Cliente básico' = @{ Apps = $BasicApps }
    'Escritório'     = @{ Apps = $BasicApps + @('Microsoft 365 (Office)', 'Zoom', 'Notepad++') }
    'Gamer'          = @{ Apps = $BasicApps + @('Steam', 'Discord')
                          On   = @('Efeitos visuais: priorizar desempenho') }
    'Dev'            = @{ Apps = $BasicApps + @('Notepad++', 'Visual Studio Code', 'Git', 'PowerToys', 'Mozilla Firefox')
                          On   = @('Barra de tarefas alinhada à esquerda', 'Atualizar programas já instalados (winget upgrade)')
                          Off  = @("Marca $($Brand.Nome) em Configurações → Sobre (contato de suporte)", "Atalho ""Suporte $($Brand.Nome)"" (RustDesk) na Área de Trabalho", 'Gerar laudo do PC na Área de Trabalho (abre no fim)') }
}

# ---------- Ações ----------
# Remove um app da Store. Tenta para todos os usuários; se o Windows recusar
# (erro 0x80070002, comum no Win10), remove da conta atual. Confere no final.
function Remove-Bloat($pattern) {
    Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object DisplayName -like $pattern |
        ForEach-Object { try { Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction Stop | Out-Null } catch {} }

    $pkgs = @(Get-AppxPackage -AllUsers -Name $pattern -ErrorAction SilentlyContinue)
    if ($pkgs.Count -eq 0) { return 'ausente' }
    foreach ($p in $pkgs) {
        try { Remove-AppxPackage -Package $p.PackageFullName -AllUsers -ErrorAction Stop }
        catch { try { Remove-AppxPackage -Package $p.PackageFullName -ErrorAction Stop } catch {} }
    }
    if (Get-AppxPackage -Name $pattern -ErrorAction SilentlyContinue) { return 'falhou' }
    return 'removido'
}

function Invoke-RemoveBloat($b) {
    Log "Removendo: $($b.Name)..."
    $status = Remove-Bloat $b.Pkg
    switch ($status) {
        'removido' { Log '  Removido' 'ok' }
        'ausente'  { Log '  Não estava instalado' 'aviso' }
        'falhou'   { Log '  Não foi possível remover (o Windows recusou)' 'erro' }
    }
    return $status
}

function Get-InstalledPrograms {
    $keys = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
            'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*'
    Get-ItemProperty $keys -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -and ($_.UninstallString -or $_.QuietUninstallString) -and -not $_.SystemComponent }
}

function Invoke-UninstallOem($o) {
    Log "Procurando: $($o.Name)..."
    $found = 0

    # Apps da Store do fabricante
    foreach ($pkg in $o.Appx) {
        switch (Remove-Bloat $pkg) {
            'removido' { $found++; Log "  Removido (Store): $pkg" 'ok' }
            'falhou'   { $found++; Log "  Não foi possível remover (Store): $pkg" 'erro' }
        }
    }

    # Programas tradicionais (Win32)
    $progs = @(Get-InstalledPrograms | Where-Object {
        $n = $_.DisplayName
        @($o.Match | Where-Object { $n -like $_ }).Count -gt 0
    } | Sort-Object DisplayName -Unique)

    foreach ($p in $progs) {
        $found++
        Log "  Desinstalando: $($p.DisplayName)"
        $cmd = if ($p.QuietUninstallString) { $p.QuietUninstallString } else { $p.UninstallString }
        try {
            if ($cmd -match 'msiexec' -and $cmd -match '(\{[0-9A-Fa-f\-]{36}\})') {
                $code = Invoke-Proc 'msiexec.exe' "/x $($Matches[1]) /qn /norestart"
            } else {
                if ($cmd -match '^\s*"([^"]+)"\s*(.*)$') { $exe = $Matches[1]; $arg = $Matches[2] }
                elseif ($cmd -match '^\s*(.+?\.exe)\s*(.*)$') { $exe = $Matches[1]; $arg = $Matches[2] }
                else { $exe = $cmd; $arg = '' }
                if (-not $p.QuietUninstallString) { Log '    Pode abrir uma janela do desinstalador — conclua por ela.' 'aviso' }
                $code = Invoke-Proc $exe $arg -Visible:(-not $p.QuietUninstallString)
            }
            if ($code -in 0, 1605, 1614, 3010) { Log "    OK" 'ok' } else { Log "    Terminou com código $code" 'aviso' }
        } catch { Log "    Falhou: $($_.Exception.Message)" 'erro' }
    }

    if ($found -eq 0) { Log '  Não encontrado neste PC' 'aviso' }
    elseif ($o.Tip)   { Log "  Dica: $($o.Tip)" 'aviso' }
    return ($found -gt 0)
}

function Test-Winget {
    if (Get-Command winget -ErrorAction SilentlyContinue) { return $true }
    if (-not $script:WingetWarned) {
        $script:WingetWarned = $true
        Log 'winget não encontrado. Abrindo a Microsoft Store no "Instalador de Aplicativo"...' 'erro'
        Log 'Instale/atualize o Instalador de Aplicativo e rode o setup de novo para instalar os apps.' 'aviso'
        Start-Process 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1'
    }
    return $false
}

function Install-App($a) {
    if (-not $script:WingetSourcesReady) { Update-WingetSources }
    Log "Instalando: $($a.Name)..."
    $code = Invoke-Proc 'winget' "install --id $($a.Id) -e --silent --source winget --accept-package-agreements --accept-source-agreements"
    switch ($code) {
        0           { Log '  Instalado' 'ok';                       return $true }
        -1978335189 { Log '  Já estava instalado/atualizado' 'aviso'; return $true }
        -1978335135 { Log '  Já estava instalado' 'aviso';          return $true }
        default     { Log "  Falhou: $(Get-WingetError $code)" 'erro'; return $false }
    }
}

# Atualiza o catálogo do winget (num Windows recém-instalado ele costuma estar vazio ou quebrado)
function Update-WingetSources {
    Log 'Atualizando o catálogo do winget...'
    $code = Invoke-Proc 'winget' 'source update --disable-interactivity'
    if ($code -ne 0) {
        Log '  Catálogo com problema — reiniciando...' 'aviso'
        [void](Invoke-Proc 'winget' 'source reset --force --disable-interactivity')
        $code = Invoke-Proc 'winget' 'source update --disable-interactivity'
    }
    if ($code -eq 0) { Log '  Catálogo atualizado' 'ok' } else { Log "  Não consegui atualizar o catálogo: $(Get-WingetError $code)" 'erro' }
    $script:WingetSourcesReady = $true
}

# Traduz os códigos de erro mais comuns do winget
function Get-WingetError([int]$code) {
    $hex = '0x{0:X8}' -f $code
    $msg = switch ($hex) {
        '0x80072EE2' { 'tempo esgotado ao baixar — internet lenta ou caiu' }
        '0x80072EFD' { 'sem conexão com o servidor — verifique a internet' }
        '0x80072EE7' { 'não achou o servidor (DNS) — verifique a internet' }
        '0x80072F8F' { 'erro de certificado — confira se a data e a hora do PC estão certas' }
        '0x8A15000F' { 'fontes do winget com problema — rode: winget source reset --force' }
        '0x8A150011' { 'fontes do winget com problema — rode: winget source reset --force' }
        '0x8A150014' { 'app não encontrado — quase sempre o catálogo do winget não carregou (internet). Rode: winget source update' }
        '0x8A150019' { 'o instalador precisa ser executado sem modo administrador' }
        '0x8A15010B' { 'outro instalador já está rodando — tente de novo em alguns minutos' }
        default      { 'erro do instalador' }
    }
    return "$msg (código $hex)"
}

# Testa se dá para alcançar os servidores do winget antes de tentar instalar
function Test-WingetOnline {
    foreach ($h in 'cdn.winget.microsoft.com', 'github.com') {
        try {
            $tcp = New-Object Net.Sockets.TcpClient
            $task = $tcp.ConnectAsync($h, 443)
            for ($i = 0; $i -lt 50 -and -not $task.IsCompleted; $i++) { [System.Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 100 }
            $ok = $task.IsCompleted -and -not $task.IsFaulted -and $tcp.Connected
            $tcp.Close()
            if ($ok) { return $true }
        } catch {}
    }
    return $false
}

# ---------- Ativação (somente meios oficiais) ----------
$WinAppId = '55c92734-d682-4d71-983e-d6ec3f16059f'
function Get-WinActivation {
    $p = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='$WinAppId' AND PartialProductKey IS NOT NULL" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $p) { return 'Sem chave instalada' }
    $s = switch ($p.LicenseStatus) { 0 {'Não licenciado'} 1 {'ATIVADO'} 2 {'Período de carência'} 3 {'Carência adicional'} 4 {'Não genuíno'} 5 {'Notificação'} default {'Desconhecido'} }
    return "$s  (chave final ...$($p.PartialProductKey))"
}
function Update-ActStatus {
    $lblActStatus.Text = 'Verificando...'
    [System.Windows.Forms.Application]::DoEvents()
    $lblActStatus.Text = "Windows: $(Get-WinActivation)"
}
function Invoke-Slmgr($args_) {
    $out = & cscript.exe //nologo "$env:SystemRoot\System32\slmgr.vbs" $args_ 2>&1 | Out-String
    Log ($out.Trim())
}
function Set-ProductKey($key) {
    if ($key -notmatch '^[A-Z0-9]{5}(-[A-Z0-9]{5}){4}$') { Log 'Chave em formato inválido (XXXXX-XXXXX-XXXXX-XXXXX-XXXXX).' 'erro'; return }
    Log 'Instalando chave...'
    Invoke-Slmgr '/ipk', $key
    Log 'Ativando online...'
    Invoke-Slmgr '/ato'
    Update-ActStatus
}

# ---------- Drivers e atualizações ----------
function Install-UsbDrivers {
    $model = (Get-CimInstance Win32_ComputerSystem).Model
    $dirs = @()
    foreach ($v in Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -and "$($_.DriveLetter):" -ne $env:SystemDrive }) {
        $generic = "$($v.DriveLetter):\pedro\drivers"
        if (Test-Path $generic) { $dirs += $generic }
        # Drivers de um backup do pedro feito neste mesmo modelo de PC
        foreach ($b in Get-ChildItem "$($v.DriveLetter):\pedro-backup" -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending) {
            $mf = Join-Path $b.FullName 'backup.json'
            if ((Test-Path $mf) -and (Test-Path (Join-Path $b.FullName 'drivers'))) {
                $m = Get-Content $mf -Raw -Encoding UTF8 | ConvertFrom-Json
                if ($m.Modelo -and $m.Modelo -eq $model) { $dirs += (Join-Path $b.FullName 'drivers'); Log "  Backup deste modelo encontrado: $($b.Name)"; break }
            }
        }
    }
    if ($dirs.Count -eq 0) { Log '  Nenhuma pasta pedro\drivers nem backup deste modelo encontrados — pulando' 'aviso'; return }
    foreach ($d in $dirs) {
        Log "  Instalando drivers de $d ..."
        $code = Invoke-Proc 'pnputil.exe' "/add-driver `"$d\*.inf`" /subdirs /install"
        if ($code -in 0, 3010) { Log "  Drivers instalados$(if ($code -eq 3010) { ' (reinício necessário)' })" 'ok' }
        else { Log "  pnputil terminou com código $code (alguns drivers podem não ser deste PC)" 'aviso' }
    }
}

function Install-MissingDrivers {
    $code = Invoke-Background $MissingDriversScript
    if ($code -eq 2) {
        Log '  Alguns dispositivos continuam sem driver.' 'aviso'
        if ($DriverPage) {
            Start-Process $DriverPage
            Log "  Abri a página de drivers deste modelo ($Model) no navegador: baixe os itens dos dispositivos listados acima." 'aviso'
        }
        if ($Maker -match 'ASUS') { Log '  No ASUS, o MyASUS → Suporte ao cliente → Atualização ao vivo também instala o que faltar.' 'aviso' }
        Log '  Sem som? Na página do modelo, seção Audio: instale Intel Smart Sound Technology e depois o driver Realtek/Cirrus, e reinicie.' 'aviso'
        Start-Process devmgmt.msc
        throw 'ainda há dispositivos sem driver ou sem som (veja acima)'
    }
    if ($code -ne 0) { throw 'não foi possível verificar os drivers (veja acima)' }
}

function Install-VendorTool {
    if (-not $Vendor) { return }
    if ($Vendor.Id) {
        if (Test-Winget) { [void](Install-App @{ Name = $Vendor.Name; Id = $Vendor.Id }) }
    } elseif ($Vendor.Store) {
        Start-Process "ms-windows-store://search/?query=$([uri]::EscapeDataString($Vendor.Store))"
        Log "  Abri a Microsoft Store em '$($Vendor.Store)' — clique em Obter/Instalar." 'aviso'
    } elseif ($Vendor.Url) {
        Start-Process $Vendor.Url
        Log "  Abri o site de drivers do fabricante no navegador." 'aviso'
    }
}

function Invoke-WindowsUpdate {
    Log '  Isso pode levar de 5 a 40 minutos. A janela continua respondendo.'
    $code = Invoke-Background $WindowsUpdateScript
    if ($code -ne 0) { throw 'Windows Update não concluiu (veja as linhas acima)' }
}

function Update-AllApps {
    if (-not (Test-Winget)) { return }
    $code = Invoke-Proc 'winget' 'upgrade --all --silent --accept-package-agreements --accept-source-agreements --disable-interactivity'
    if ($code -ne 0) { Log "  winget terminou com código $code (algum app pode não ter atualizado)" 'aviso' }
}

# ---------- Finalizar ----------
function Set-Branding {
    $k = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation'
    Set-Reg $k 'Manufacturer' $Brand.Nome 'String'
    Set-Reg $k 'SupportPhone' "WhatsApp $($Brand.WhatsApp)" 'String'
    Set-Reg $k 'SupportURL'   "https://$($Brand.Site)" 'String'
    Set-Reg $k 'SupportHours' 'Suporte técnico e manutenção' 'String'
}

function Add-SupportShortcut {
    $exe = Join-Path $env:ProgramFiles 'RustDesk\rustdesk.exe'
    if (-not (Test-Path $exe) -and (Test-Winget)) { [void](Install-App @{ Name = 'RustDesk'; Id = 'RustDesk.RustDesk' }) }
    if (-not (Test-Path $exe)) { throw 'RustDesk não foi encontrado/instalado' }
    $lnk = Join-Path ([Environment]::GetFolderPath('CommonDesktopDirectory')) "Suporte $($Brand.Nome).lnk"
    $sc = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
    $sc.TargetPath = $exe
    $sc.Description = "Suporte remoto $($Brand.Nome) — WhatsApp $($Brand.WhatsApp)"
    $sc.Save()
}

function Install-PedroAndSchedule {
    $dir = Join-Path $env:LOCALAPPDATA 'pedro'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    foreach ($f in 'pedro.cmd', 'pedro.ps1') { Invoke-WebRequest -UseBasicParsing -Uri "$RepoRaw/$f" -OutFile (Join-Path $dir $f) -ErrorAction Stop }
    $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
    if (($userPath -split ';') -notcontains $dir) {
        [Environment]::SetEnvironmentVariable('Path', (($userPath.TrimEnd(';') + ';' + $dir).TrimStart(';')), 'User')
    }
    $action    = New-ScheduledTaskAction -Execute 'cmd.exe' -Argument "/c `"$(Join-Path $dir 'pedro.cmd')`" --otimizar --silencioso"
    $trigger   = New-ScheduledTaskTrigger -Weekly -WeeksInterval 4 -DaysOfWeek Sunday -At 12:00
    $principalT = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
    $settings  = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 3)
    Register-ScheduledTask -TaskName 'pedro - revisao de otimizacao' -Action $action -Trigger $trigger -Principal $principalT -Settings $settings -Force | Out-Null
}

function Rename-PC([string]$name) {
    if ($name -notmatch '^[A-Za-z0-9-]{1,15}$' -or $name -match '^\d+$') { throw 'Nome inválido: use até 15 letras, números ou hífen (não só números)' }
    if ($name -eq $env:COMPUTERNAME) { Log '  O PC já tem esse nome' 'aviso'; return }
    Rename-Computer -NewName $name -Force -ErrorAction Stop -WarningAction SilentlyContinue
}

function New-Laudo($servicesLines) {
    $svc = Join-Path $env:TEMP 'pedro-servicos.txt'
    $servicesLines | Set-Content $svc -Encoding UTF8
    # Rodando da pasta do projeto (Iniciar-Setup.bat) usa o arquivo ao lado; senão baixa o mais novo
    $laudo = Join-Path $PSScriptRoot 'Laudo-Windows.ps1'
    if (-not (Test-Path $laudo) -or ((Resolve-Path $PSScriptRoot).Path.TrimEnd('\') -eq (Resolve-Path $env:TEMP).Path.TrimEnd('\'))) {
        $laudo = Join-Path $env:TEMP 'Laudo-Windows.ps1'
        Invoke-WebRequest -UseBasicParsing -Uri "$RepoRaw/Laudo-Windows.ps1" -OutFile $laudo -ErrorAction Stop
    }
    $code = Invoke-Proc 'powershell.exe' "-NoProfile -ExecutionPolicy Bypass -File `"$laudo`" `"$svc`""
    if ($code -ne 0) { throw "Laudo terminou com código $code" }
}

# ================= INTERFACE =================
$font      = New-Object System.Drawing.Font('Segoe UI', 9.5)
$fontTitle = New-Object System.Drawing.Font('Segoe UI Semibold', 15)
$accent    = [System.Drawing.Color]::FromArgb(0, 122, 85)     # verde devbossle
$dark      = [System.Drawing.Color]::FromArgb(12, 18, 16)
$mint      = [System.Drawing.Color]::FromArgb(0, 212, 146)

$form = New-Object System.Windows.Forms.Form
$form.Text = "Setup rápido do Windows — $($Brand.Nome)"
$form.Size = New-Object System.Drawing.Size(840, 730)
$form.StartPosition = 'CenterScreen'
$form.Font = $font
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = [System.Drawing.Color]::White

$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'; $header.Height = 74; $header.BackColor = $dark
$form.Controls.Add($header)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = "Setup rápido do Windows"
$lblTitle.Font = $fontTitle; $lblTitle.ForeColor = 'White'
$lblTitle.Location = '18,8'; $lblTitle.AutoSize = $true
$header.Controls.Add($lblTitle)

$lblOs = New-Object System.Windows.Forms.Label
$lblOs.Text = "$OsName  •  build $Build  •  $Maker  •  $env:COMPUTERNAME"
$lblOs.ForeColor = $mint
$lblOs.Location = '20,44'; $lblOs.AutoSize = $true
$header.Controls.Add($lblOs)

$lblPreset = New-Object System.Windows.Forms.Label
$lblPreset.Text = 'Perfil:'; $lblPreset.ForeColor = 'White'
$lblPreset.Location = '590,14'; $lblPreset.AutoSize = $true
$header.Controls.Add($lblPreset)

$cmbPreset = New-Object System.Windows.Forms.ComboBox
$cmbPreset.DropDownStyle = 'DropDownList'
$cmbPreset.Location = '640,10'; $cmbPreset.Size = '170,26'
foreach ($k in $Presets.Keys) { [void]$cmbPreset.Items.Add($k) }
$header.Controls.Add($cmbPreset)

$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = '12,86'; $tabs.Size = '800,330'
$form.Controls.Add($tabs)

# Cria uma aba com lista de caixas de seleção ($offset = espaço extra no topo)
function New-CheckTab($title, $hint, $items, [int]$offset = 0) {
    $page = New-Object System.Windows.Forms.TabPage
    $page.Text = " $title "; $page.BackColor = 'White'

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $hint; $lbl.ForeColor = 'DimGray'
    $lbl.Location = '10,8'; $lbl.Size = '770,20'
    $page.Controls.Add($lbl)

    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.Location = "10,$(32 + $offset)"; $list.Size = "772,$(225 - $offset)"
    $list.CheckOnClick = $true; $list.BorderStyle = 'FixedSingle'
    $list.MultiColumn = $true; $list.ColumnWidth = 380
    $visible = @()
    foreach ($i in $items) {
        if ($i.Win11 -and -not $IsWin11) { continue }
        [void]$list.Items.Add($i.Name, [bool]$i.On)
        $visible += $i
    }
    $list.Tag = $visible
    $page.Controls.Add($list)

    $bAll = New-Object System.Windows.Forms.Button
    $bAll.Text = 'Marcar todos'; $bAll.Location = '10,264'; $bAll.Size = '120,28'
    $bAll.Add_Click({ for ($k = 0; $k -lt $list.Items.Count; $k++) { $list.SetItemChecked($k, $true) } }.GetNewClosure())
    $page.Controls.Add($bAll)

    $bNone = New-Object System.Windows.Forms.Button
    $bNone.Text = 'Desmarcar todos'; $bNone.Location = '138,264'; $bNone.Size = '130,28'
    $bNone.Add_Click({ for ($k = 0; $k -lt $list.Items.Count; $k++) { $list.SetItemChecked($k, $false) } }.GetNewClosure())
    $page.Controls.Add($bNone)

    $tabs.TabPages.Add($page)
    return $list
}

$listTweaks  = New-CheckTab 'Otimizar'   'Desempenho, privacidade e ajustes básicos. Itens só do Windows 11 aparecem apenas no 11.' $Tweaks
$listBloat   = New-CheckTab 'Remover apps' 'Apps pré-instalados que podem ser removidos com segurança.' $Bloat
$listOem     = New-CheckTab 'Fabricante' 'Antivírus de teste e programas de marca. Os da HP/Dell/Lenovo/Acer/ASUS vêm desmarcados: confira antes.' $Oem
$listApps    = New-CheckTab 'Instalar'   'Instalados em modo silencioso pelo winget (precisa de internet).' $Apps
$listDrivers = New-CheckTab 'Drivers'    "Fabricante detectado: $Maker. Drivers do pendrive são instalados antes de tudo (útil se o Wi-Fi não funcionar)." $DriverItems
$listFinal   = New-CheckTab 'Finalizar'  'Toques finais. O laudo é gerado por último, com tudo o que foi feito.' $FinalItems 40

$lblName = New-Object System.Windows.Forms.Label
$lblName.Text = 'Nome do PC (deixe vazio para manter):'
$lblName.Location = '10,40'; $lblName.AutoSize = $true
$listFinal.Parent.Controls.Add($lblName)

$txtPcName = New-Object System.Windows.Forms.TextBox
$txtPcName.Location = '260,37'; $txtPcName.Size = '200,24'; $txtPcName.MaxLength = 15
$listFinal.Parent.Controls.Add($txtPcName)

$lblNameHint = New-Object System.Windows.Forms.Label
$lblNameHint.Text = "atual: $env:COMPUTERNAME  •  ex.: NOTE-MARIA, ESCRITORIO-01"
$lblNameHint.ForeColor = 'DimGray'; $lblNameHint.Location = '470,40'; $lblNameHint.AutoSize = $true
$listFinal.Parent.Controls.Add($lblNameHint)

# --- Aba Ativação ---
$pageAct = New-Object System.Windows.Forms.TabPage
$pageAct.Text = ' Ativação '; $pageAct.BackColor = 'White'
$tabs.TabPages.Add($pageAct)

$lblActInfo = New-Object System.Windows.Forms.Label
$lblActInfo.Location = '14,12'; $lblActInfo.Size = '770,60'; $lblActInfo.ForeColor = 'DimGray'
$lblActInfo.Text = "Ativação oficial: muitos notebooks/PCs de marca trazem a chave gravada na BIOS. " +
                   "Se o PC já teve Windows ativado, a licença digital volta sozinha ao conectar na internet. " +
                   "Também é possível digitar uma chave comprada."
$pageAct.Controls.Add($lblActInfo)

$lblActStatus = New-Object System.Windows.Forms.Label
$lblActStatus.Location = '14,80'; $lblActStatus.Size = '770,24'
$lblActStatus.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10.5)
$lblActStatus.Text = 'Windows: clique em "Verificar status"'
$pageAct.Controls.Add($lblActStatus)

function New-ActButton($text, $x, $y, $w, $onClick) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text; $b.Location = "$x,$y"; $b.Size = "$w,34"
    $b.Add_Click($onClick)
    $pageAct.Controls.Add($b)
}

New-ActButton 'Verificar status' 14 116 170 { Update-ActStatus }
New-ActButton 'Ativar com chave da BIOS' 192 116 200 {
    $oem = (Get-CimInstance SoftwareLicensingService).OA3xOriginalProductKey
    if ([string]::IsNullOrWhiteSpace($oem)) { Log 'Nenhuma chave gravada na BIOS deste PC.' 'aviso' }
    else { Log 'Chave OEM encontrada na BIOS.' 'ok'; Set-ProductKey $oem }
}
New-ActButton 'Digitar chave...' 400 116 160 {
    $k = [Microsoft.VisualBasic.Interaction]::InputBox('Digite a chave do Windows (XXXXX-XXXXX-XXXXX-XXXXX-XXXXX):', 'Chave do Windows', '')
    if ($k) { Set-ProductKey $k.Trim().ToUpper() }
}
New-ActButton 'Tentar ativar (licença digital)' 568 116 210 { Log 'Tentando ativar...'; Invoke-Slmgr '/ato'; Update-ActStatus }
New-ActButton 'Abrir Configurações de Ativação' 14 160 250 { Start-Process 'ms-settings:activation' }

$lblOffice = New-Object System.Windows.Forms.Label
$lblOffice.Location = '14,214'; $lblOffice.Size = '770,60'; $lblOffice.ForeColor = 'DimGray'
$lblOffice.Text = "Office: instale o Microsoft 365 pela aba 'Instalar' e entre com a conta Microsoft que tem a assinatura. " +
                  "Sem licença? O LibreOffice é gratuito e abre arquivos do Word/Excel."
$pageAct.Controls.Add($lblOffice)

# --- Perfis ---
$AllLists = @($listTweaks, $listBloat, $listOem, $listApps, $listDrivers, $listFinal)
function Apply-Preset($name) {
    $p = $Presets[$name]
    foreach ($list in $AllLists) {
        for ($k = 0; $k -lt $list.Items.Count; $k++) {
            $item = $list.Tag[$k]
            $on = [bool]$item.On
            if ($list -eq $listApps -and $p.Apps) { $on = $p.Apps -contains $item.Name }
            if ($p.On  -and ($p.On  -contains $item.Name)) { $on = $true }
            if ($p.Off -and ($p.Off -contains $item.Name)) { $on = $false }
            $list.SetItemChecked($k, $on)
        }
    }
}
$cmbPreset.Add_SelectedIndexChanged({ Apply-Preset $cmbPreset.SelectedItem; Log "Perfil aplicado: $($cmbPreset.SelectedItem)" })

# --- Rodapé: progresso, log, botões ---
$progress = New-Object System.Windows.Forms.ProgressBar
$progress.Location = '12,426'; $progress.Size = '800,16'
$form.Controls.Add($progress)

$txtLog = New-Object System.Windows.Forms.RichTextBox
$txtLog.Location = '12,450'; $txtLog.Size = '800,172'
$txtLog.ReadOnly = $true; $txtLog.BackColor = [System.Drawing.Color]::FromArgb(20, 26, 24)
$txtLog.ForeColor = 'Gainsboro'; $txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtLog.BorderStyle = 'None'
$form.Controls.Add($txtLog)

$btnRun = New-Object System.Windows.Forms.Button
$btnRun.Text = 'Executar selecionados'
$btnRun.Location = '612,632'; $btnRun.Size = '200,40'
$btnRun.BackColor = $accent; $btnRun.ForeColor = 'White'; $btnRun.FlatStyle = 'Flat'
$btnRun.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$form.Controls.Add($btnRun)

$btnLog = New-Object System.Windows.Forms.Button
$btnLog.Text = 'Abrir log'; $btnLog.Location = '12,632'; $btnLog.Size = '110,40'
$btnLog.Add_Click({ if (Test-Path $LogFile) { Start-Process notepad.exe $LogFile } })
$form.Controls.Add($btnLog)

function Get-Checked($list) {
    $sel = @()
    foreach ($idx in $list.CheckedIndices) { $sel += $list.Tag[$idx] }
    return ,$sel
}

# Executa um item com Action e devolve se deu certo
function Invoke-Step($prefix, $item) {
    Log "${prefix}: $($item.Name)..."
    try { $null = & $item.Action; Log '  OK' 'ok'; return $true }
    catch { Log "  Falhou: $($_.Exception.Message)" 'erro'; return $false }
}

$btnRun.Add_Click({
    $t  = Get-Checked $listTweaks
    $b  = Get-Checked $listBloat
    $o  = Get-Checked $listOem
    $a  = Get-Checked $listApps
    $d  = Get-Checked $listDrivers
    $f  = Get-Checked $listFinal
    $newName = $txtPcName.Text.Trim()
    $total = $t.Count + $b.Count + $o.Count + $a.Count + $d.Count + $f.Count + [int][bool]$newName
    if ($total -eq 0) { [System.Windows.Forms.MessageBox]::Show('Nada selecionado.', 'Setup') | Out-Null; return }

    $msg = "Serão executadas $total ações:`n`n• $($t.Count) otimizações`n• $($b.Count) remoções de apps`n• $($o.Count) remoções de fabricante/antivírus`n• $($a.Count) instalações`n• $($d.Count) itens de drivers/atualizações`n• $($f.Count + [int][bool]$newName) itens de finalização"
    if ($d | Where-Object { $_.Name -like 'Windows Update*' }) { $msg += "`n`nO Windows Update pode levar bastante tempo." }
    if ([System.Windows.Forms.MessageBox]::Show("$msg`n`nContinuar?", 'Confirmar', 'YesNo', 'Question') -ne 'Yes') { return }

    $btnRun.Enabled = $false; $tabs.Enabled = $false; $cmbPreset.Enabled = $false
    $progress.Maximum = $total; $progress.Value = 0
    $script:WantLaudo = $false
    $done = [ordered]@{ Otim = @(); Bloat = @(); Oem = @(); Apps = @(); Drivers = @(); Final = @() }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    Log "===== Início: $OsName (build $Build) • $Maker ====="

    foreach ($x in $t) { if (Invoke-Step 'Otimização' $x) { $done.Otim += $x.Name }; $progress.Value++ }
    foreach ($x in @($d | Where-Object { $_.Phase -eq 'early' })) { if (Invoke-Step 'Drivers' $x) { $done.Drivers += $x.Name }; $progress.Value++ }
    foreach ($x in $b) { if ((Invoke-RemoveBloat $x) -eq 'removido') { $done.Bloat += $x.Name }; $progress.Value++ }
    foreach ($x in $o) { if (Invoke-UninstallOem $x) { $done.Oem += $x.Name }; $progress.Value++ }
    if ($a.Count -gt 0) {
        if (-not (Test-WingetOnline)) {
            Log 'Sem conexão com os servidores de download — pulando a instalação de apps.' 'erro'
            Log '  Confira a internet (Wi-Fi/cabo/celular) e rode o setup de novo só com a aba Instalar.' 'aviso'
            $progress.Value += $a.Count
        }
        elseif (Test-Winget) {
            Update-WingetSources
            foreach ($x in $a) { if (Install-App $x) { $done.Apps += $x.Name }; $progress.Value++ }
        }
        else { $progress.Value += $a.Count }
    }
    foreach ($x in @($d | Where-Object { $_.Phase -eq 'late' })) { if (Invoke-Step 'Drivers/atualizações' $x) { $done.Drivers += $x.Name }; $progress.Value++ }

    if ($newName) {
        Log "Renomeando o PC para $newName..."
        try { Rename-PC $newName; Log '  OK (vale depois de reiniciar)' 'ok'; $done.Final += "Computador renomeado para $newName" }
        catch { Log "  Falhou: $($_.Exception.Message)" 'erro' }
        $progress.Value++
    }
    foreach ($x in $f) { if (Invoke-Step 'Finalizar' $x) { if ($x.Name -notlike 'Gerar laudo*') { $done.Final += $x.Name } }; $progress.Value++ }

    if ($script:NeedExplorerRestart) {
        Log 'Reiniciando o Explorer para aplicar ajustes visuais...'
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
        $script:NeedExplorerRestart = $false
    }

    if ($script:WantLaudo) {
        Log 'Gerando o laudo do PC...'
        $lines = @()
        if ($done.Otim.Count)    { $lines += "Windows otimizado: $($done.Otim -join '; ')" }
        if ($done.Bloat.Count)   { $lines += "Apps desnecessários removidos: $($done.Bloat -join ', ')" }
        if ($done.Oem.Count)     { $lines += "Programas de fabricante/antivírus de teste removidos: $($done.Oem -join ', ')" }
        if ($done.Apps.Count)    { $lines += "Programas instalados: $($done.Apps -join ', ')" }
        if ($done.Drivers.Count) { $lines += "Drivers e atualizações: $($done.Drivers -join '; ')" }
        foreach ($x in $done.Final) { $lines += $x }
        try { New-Laudo $lines; Log '  Laudo salvo na Área de Trabalho' 'ok' } catch { Log "  Falhou: $($_.Exception.Message)" 'erro' }
    }

    $mins = [math]::Round($sw.Elapsed.TotalMinutes)
    Log "===== Concluído em $mins min =====" 'ok'
    $btnRun.Enabled = $true; $tabs.Enabled = $true; $cmbPreset.Enabled = $true

    $r = [System.Windows.Forms.MessageBox]::Show('Pronto! Recomendo reiniciar o PC para aplicar tudo. Reiniciar agora?', 'Concluído', 'YesNo', 'Information')
    if ($r -eq 'Yes') { Restart-Computer -Force }
})

$form.Add_Shown({
    $cmbPreset.SelectedIndex = 0
    Log "Pronto. Windows $(if ($IsWin11) {'11'} else {'10'}) detectado. Escolha um perfil no topo ou marque à mão, e clique em Executar."
})
[void]$form.ShowDialog()

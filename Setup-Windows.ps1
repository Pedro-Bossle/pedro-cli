<#
    Setup rápido Windows 10 / 11 — interface gráfica
    devbossle

    Como usar: dê dois cliques em "Iniciar-Setup.bat" (pede permissão de administrador).
    Marque o que quiser em cada aba e clique em "Executar selecionados".
    Log salvo na Área de Trabalho: setup-windows-log.txt
#>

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

$Build    = [Environment]::OSVersion.Version.Build
$IsWin11  = $Build -ge 22000
$OsName   = (Get-CimInstance Win32_OperatingSystem).Caption
$LogFile  = Join-Path ([Environment]::GetFolderPath('Desktop')) 'setup-windows-log.txt'
$script:NeedExplorerRestart = $false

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

# ---------- Ações ----------
function Invoke-Tweak($t) {
    Log "Otimização: $($t.Name)..."
    try { & $t.Action; Log "  OK" 'ok' } catch { Log "  Falhou: $($_.Exception.Message)" 'erro' }
}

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
    switch (Remove-Bloat $b.Pkg) {
        'removido' { Log '  Removido' 'ok' }
        'ausente'  { Log '  Não estava instalado' 'aviso' }
        'falhou'   { Log '  Não foi possível remover (o Windows recusou)' 'erro' }
    }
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
}

function Test-Winget {
    if (Get-Command winget -ErrorAction SilentlyContinue) { return $true }
    Log 'winget não encontrado. Abrindo a Microsoft Store no "Instalador de Aplicativo"...' 'erro'
    Log 'Instale/atualize o Instalador de Aplicativo e rode o setup de novo.' 'aviso'
    Start-Process 'ms-windows-store://pdp/?ProductId=9NBLGGH4NNS1'
    return $false
}

function Install-App($a) {
    Log "Instalando: $($a.Name)..."
    $code = Invoke-Proc 'winget' "install --id $($a.Id) -e --silent --source winget --accept-package-agreements --accept-source-agreements"
    switch ($code) {
        0           { Log '  Instalado' 'ok' }
        -1978335189 { Log '  Já estava instalado/atualizado' 'aviso' }
        -1978335135 { Log '  Já estava instalado' 'aviso' }
        default     { Log "  Falhou (código $code)" 'erro' }
    }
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

# ================= INTERFACE =================
$font      = New-Object System.Drawing.Font('Segoe UI', 9.5)
$fontTitle = New-Object System.Drawing.Font('Segoe UI Semibold', 15)
$accent    = [System.Drawing.Color]::FromArgb(0, 120, 212)

$form = New-Object System.Windows.Forms.Form
$form.Text = 'Setup rápido do Windows — devbossle'
$form.Size = New-Object System.Drawing.Size(820, 720)
$form.StartPosition = 'CenterScreen'
$form.Font = $font
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.BackColor = [System.Drawing.Color]::White

$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Top'; $header.Height = 70; $header.BackColor = $accent
$form.Controls.Add($header)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = 'Setup rápido do Windows'
$lblTitle.Font = $fontTitle; $lblTitle.ForeColor = 'White'
$lblTitle.Location = '18,8'; $lblTitle.AutoSize = $true
$header.Controls.Add($lblTitle)

$lblOs = New-Object System.Windows.Forms.Label
$lblOs.Text = "$OsName  •  build $Build  •  $env:COMPUTERNAME"
$lblOs.ForeColor = [System.Drawing.Color]::FromArgb(220, 235, 255)
$lblOs.Location = '20,42'; $lblOs.AutoSize = $true
$header.Controls.Add($lblOs)

$tabs = New-Object System.Windows.Forms.TabControl
$tabs.Location = '12,82'; $tabs.Size = '780,330'
$form.Controls.Add($tabs)

# Cria uma aba com lista de caixas de seleção
function New-CheckTab($title, $hint, $items) {
    $page = New-Object System.Windows.Forms.TabPage
    $page.Text = "  $title  "; $page.BackColor = 'White'; $page.Padding = '8,8,8,8'

    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Text = $hint; $lbl.ForeColor = 'DimGray'
    $lbl.Location = '10,8'; $lbl.Size = '750,20'
    $page.Controls.Add($lbl)

    $list = New-Object System.Windows.Forms.CheckedListBox
    $list.Location = '10,32'; $list.Size = '752,225'
    $list.CheckOnClick = $true; $list.BorderStyle = 'FixedSingle'
    $list.MultiColumn = $true; $list.ColumnWidth = 370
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

$listTweaks = New-CheckTab 'Otimizar'      'Ajustes de desempenho e privacidade. Itens só do Windows 11 aparecem apenas no 11.' $Tweaks
$listBloat  = New-CheckTab 'Remover'       'Apps pré-instalados que podem ser removidos com segurança.' $Bloat
$listOem    = New-CheckTab 'Fabricante / Antivírus' 'Antivírus de teste e programas de marca. Os da HP/Dell/Lenovo/Acer/ASUS vêm desmarcados: confira antes.' $Oem
$listApps   = New-CheckTab 'Instalar apps' 'Instalados em modo silencioso pelo winget (precisa de internet).' $Apps

# --- Aba Ativação ---
$pageAct = New-Object System.Windows.Forms.TabPage
$pageAct.Text = '  Ativação  '; $pageAct.BackColor = 'White'
$tabs.TabPages.Add($pageAct)

$lblActInfo = New-Object System.Windows.Forms.Label
$lblActInfo.Location = '14,12'; $lblActInfo.Size = '750,60'; $lblActInfo.ForeColor = 'DimGray'
$lblActInfo.Text = "Ativação oficial: muitos notebooks/PCs de marca trazem a chave gravada na BIOS. " +
                   "Se o PC já teve Windows ativado, a licença digital volta sozinha ao conectar na internet. " +
                   "Também é possível digitar uma chave comprada."
$pageAct.Controls.Add($lblActInfo)

$lblActStatus = New-Object System.Windows.Forms.Label
$lblActStatus.Location = '14,80'; $lblActStatus.Size = '750,24'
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
New-ActButton 'Tentar ativar (licença digital)' 568 116 200 { Log 'Tentando ativar...'; Invoke-Slmgr '/ato'; Update-ActStatus }
New-ActButton 'Abrir Configurações de Ativação' 14 160 250 { Start-Process 'ms-settings:activation' }

$lblOffice = New-Object System.Windows.Forms.Label
$lblOffice.Location = '14,214'; $lblOffice.Size = '750,60'; $lblOffice.ForeColor = 'DimGray'
$lblOffice.Text = "Office: instale o Microsoft 365 pela aba 'Instalar apps' e entre com a conta Microsoft que tem a assinatura. " +
                  "Sem licença? O LibreOffice é gratuito e abre arquivos do Word/Excel."
$pageAct.Controls.Add($lblOffice)

# --- Rodapé: progresso, log, botões ---
$progress = New-Object System.Windows.Forms.ProgressBar
$progress.Location = '12,422'; $progress.Size = '780,16'
$form.Controls.Add($progress)

$txtLog = New-Object System.Windows.Forms.RichTextBox
$txtLog.Location = '12,446'; $txtLog.Size = '780,172'
$txtLog.ReadOnly = $true; $txtLog.BackColor = [System.Drawing.Color]::FromArgb(30, 30, 30)
$txtLog.ForeColor = 'Gainsboro'; $txtLog.Font = New-Object System.Drawing.Font('Consolas', 9)
$txtLog.BorderStyle = 'None'
$form.Controls.Add($txtLog)

$btnRun = New-Object System.Windows.Forms.Button
$btnRun.Text = 'Executar selecionados'
$btnRun.Location = '592,628'; $btnRun.Size = '200,40'
$btnRun.BackColor = $accent; $btnRun.ForeColor = 'White'; $btnRun.FlatStyle = 'Flat'
$btnRun.Font = New-Object System.Drawing.Font('Segoe UI Semibold', 10)
$form.Controls.Add($btnRun)

$btnLog = New-Object System.Windows.Forms.Button
$btnLog.Text = 'Abrir log'; $btnLog.Location = '12,628'; $btnLog.Size = '110,40'
$btnLog.Add_Click({ if (Test-Path $LogFile) { Start-Process notepad.exe $LogFile } })
$form.Controls.Add($btnLog)

function Get-Checked($list) {
    $sel = @()
    foreach ($idx in $list.CheckedIndices) { $sel += $list.Tag[$idx] }
    return ,$sel
}

$btnRun.Add_Click({
    $t = Get-Checked $listTweaks
    $b = Get-Checked $listBloat
    $o = Get-Checked $listOem
    $a = Get-Checked $listApps
    $total = $t.Count + $b.Count + $o.Count + $a.Count
    if ($total -eq 0) { [System.Windows.Forms.MessageBox]::Show('Nada selecionado.', 'Setup') | Out-Null; return }

    $ok = [System.Windows.Forms.MessageBox]::Show(
        "Serão executadas $total ações:`n`n• $($t.Count) otimizações`n• $($b.Count) remoções de apps`n• $($o.Count) remoções de fabricante/antivírus`n• $($a.Count) instalações`n`nContinuar?",
        'Confirmar', 'YesNo', 'Question')
    if ($ok -ne 'Yes') { return }

    $btnRun.Enabled = $false; $tabs.Enabled = $false
    $progress.Maximum = $total; $progress.Value = 0
    Log "===== Início: $OsName (build $Build) ====="

    foreach ($x in $t) { Invoke-Tweak $x;       $progress.Value++ }
    foreach ($x in $b) { Invoke-RemoveBloat $x; $progress.Value++ }
    foreach ($x in $o) { Invoke-UninstallOem $x; $progress.Value++ }
    if ($a.Count -gt 0) {
        if (Test-Winget) { foreach ($x in $a) { Install-App $x; $progress.Value++ } }
        else { $progress.Value += $a.Count }
    }

    if ($script:NeedExplorerRestart) {
        Log 'Reiniciando o Explorer para aplicar ajustes visuais...'
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
        $script:NeedExplorerRestart = $false
    }
    Log '===== Concluído =====' 'ok'
    $btnRun.Enabled = $true; $tabs.Enabled = $true

    $r = [System.Windows.Forms.MessageBox]::Show('Pronto! Recomendo reiniciar o PC para aplicar tudo. Reiniciar agora?', 'Concluído', 'YesNo', 'Information')
    if ($r -eq 'Yes') { Restart-Computer -Force }
})

$form.Add_Shown({ Log "Pronto. Windows $(if ($IsWin11) {'11'} else {'10'}) detectado. Revise as abas e clique em Executar." })
[void]$form.ShowDialog()

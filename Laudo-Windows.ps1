<#
    Laudo técnico do PC — devbossle
    pedro --laudo              gera o laudo e abre no navegador (para imprimir ou salvar em PDF)
    Usado também no fim do setup inicial, com a lista do que foi feito.

    Argumentos: [arquivo-com-servicos.txt] [--nao-abrir]
#>

# ---------- Sua marca ----------
$Brand = @{
    Nome     = 'devbossle'
    Site     = 'devbossle.com.br'
    WhatsApp = '(54) 99674-2031'
    Email    = 'pedro.bossle.s@gmail.com'
    Atalho   = 'Pedro Bossle - Suporte Devbossle'   # nome do web app na Área de Trabalho/menu Iniciar
}

$ServicesFile = $args | Where-Object { $_ -notlike '--*' } | Select-Object -First 1
$NoOpen       = $args -contains '--nao-abrir'

$principal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Start-Process powershell.exe -Verb RunAs -ArgumentList ("-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" " + (($args | ForEach-Object { "`"$_`"" }) -join ' '))
    exit
}

function Enc($s) { [System.Net.WebUtility]::HtmlEncode([string]$s) }
function GB($b) { if ($b) { '{0:N0} GB' -f ($b / 1GB) } else { '—' } }
function Row($k, $v) { "<tr><th>$(Enc $k)</th><td>$(Enc $v)</td></tr>" }
$Alerts = New-Object System.Collections.Generic.List[string]
$Goods  = New-Object System.Collections.Generic.List[string]

# ---------- Coleta ----------
$cs   = Get-CimInstance Win32_ComputerSystem
$bios = Get-CimInstance Win32_BIOS
$os   = Get-CimInstance Win32_OperatingSystem
$cpu  = Get-CimInstance Win32_Processor | Select-Object -First 1
$gpus = Get-CimInstance Win32_VideoController | Where-Object { $_.Name -notmatch 'Basic|Remote|Mirage|Virtual' }
$mem  = @(Get-CimInstance Win32_PhysicalMemory)
$cv   = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$isWin11 = [int]$cv.CurrentBuildNumber -ge 22000

$ramTotal = ($mem | Measure-Object Capacity -Sum).Sum
$ramGB    = [math]::Round($ramTotal / 1GB)
$ramDesc  = "$ramGB GB"
if ($mem.Count) {
    $speed = ($mem | Where-Object ConfiguredClockSpeed | Select-Object -First 1).ConfiguredClockSpeed
    $ramDesc += " ($($mem.Count) pente(s)$(if ($speed) { ", $speed MHz" }))"
}
if ($ramGB -lt 8) { $Alerts.Add("Memória RAM de $ramGB GB: para uso atual do Windows o ideal são 8 GB ou mais — um upgrade de memória deixaria o PC bem mais rápido.") }

$osName = $os.Caption -replace 'Microsoft ', ''
if ($isWin11 -and $osName -match 'Windows 10') { $osName = $osName -replace 'Windows 10', 'Windows 11' }
$osVer  = "$($cv.DisplayVersion) (build $($cv.CurrentBuildNumber).$($cv.UBR))"

$lic = Get-CimInstance SoftwareLicensingProduct -Filter "ApplicationID='55c92734-d682-4d71-983e-d6ec3f16059f' AND PartialProductKey IS NOT NULL" -ErrorAction SilentlyContinue | Select-Object -First 1
$activated = $lic -and $lic.LicenseStatus -eq 1
if ($activated) { $Goods.Add('Windows ativado.') } else { $Alerts.Add('Windows não está ativado.') }

# Discos
$diskRows = @()
foreach ($d in Get-PhysicalDisk -ErrorAction SilentlyContinue | Sort-Object DeviceId) {
    $type = switch ("$($d.MediaType)") { 'SSD' { 'SSD' } 'HDD' { 'HD (mecânico)' } default { if ($d.BusType -eq 'NVMe') { 'SSD NVMe' } else { 'Não identificado' } } }
    if ($d.BusType -eq 'NVMe' -and $type -eq 'SSD') { $type = 'SSD NVMe' }
    $rel = $null; try { $rel = $d | Get-StorageReliabilityCounter -ErrorAction Stop } catch {}
    $extra = @()
    if ($rel.Wear -ne $null -and $rel.Wear -gt 0) { $extra += "desgaste $($rel.Wear)%" }
    if ($rel.Temperature) { $extra += "$($rel.Temperature) °C" }
    if ($rel.PowerOnHours) { $extra += "{0:N0} h ligado" -f $rel.PowerOnHours }
    $health = switch ("$($d.HealthStatus)") { 'Healthy' { 'Saudável' } 'Warning' { 'Atenção' } 'Unhealthy' { 'Com defeito' } default { "$($d.HealthStatus)" } }
    $diskRows += "<tr><td>$(Enc $d.FriendlyName)</td><td>$(Enc $type)</td><td>$(GB $d.Size)</td><td class='$(if ($health -eq 'Saudável') { 'ok' } else { 'bad' })'>$(Enc $health)</td><td>$(Enc ($extra -join ' • '))</td></tr>"
    if ($health -ne 'Saudável') { $Alerts.Add("Disco $($d.FriendlyName): estado '$health'. Faça backup e considere trocar o disco.") }
    if ($type -like 'HD*') { $Alerts.Add("Disco mecânico (HD) encontrado: $($d.FriendlyName). Se o Windows estiver nele, trocar por um SSD deixa o computador várias vezes mais rápido.") }
    if ($null -ne $rel -and $rel.Wear -ge 70) { $Alerts.Add("O SSD $($d.FriendlyName) está com $($rel.Wear)% de desgaste — planeje a troca.") }
}
$sysVol = Get-Volume -DriveLetter $env:SystemDrive.TrimEnd(':')
$freePct = [math]::Round($sysVol.SizeRemaining / $sysVol.Size * 100)
if ($freePct -lt 15) { $Alerts.Add("Pouco espaço livre no disco do sistema ($freePct%). Abaixo de 15% o Windows fica lento e atualizações podem falhar.") }

# Bateria
$batRows = ''
$bat = Get-CimInstance Win32_Battery -ErrorAction SilentlyContinue | Select-Object -First 1
if ($bat) {
    $design = (Get-CimInstance -Namespace root\wmi -ClassName BatteryStaticData -ErrorAction SilentlyContinue | Select-Object -First 1).DesignedCapacity
    $full   = (Get-CimInstance -Namespace root\wmi -ClassName BatteryFullChargedCapacity -ErrorAction SilentlyContinue | Select-Object -First 1).FullChargedCapacity
    $healthPct = if ($design -and $full) { [math]::Min(100, [math]::Round($full / $design * 100)) } else { $null }
    $batRows += Row 'Carga atual' "$($bat.EstimatedChargeRemaining)%"
    if ($healthPct) {
        $batRows += Row 'Saúde da bateria' ("{0}% da capacidade original ({1:N0} de {2:N0} mWh)" -f $healthPct, $full, $design)
        if ($healthPct -lt 60) { $Alerts.Add("Bateria com $healthPct% da capacidade original: autonomia bem reduzida, recomenda-se a troca.") }
        elseif ($healthPct -ge 80) { $Goods.Add("Bateria em bom estado ($healthPct%).") }
    }
}

# Segurança
$secRows = ''
try {
    $mp = Get-MpComputerStatus -ErrorAction Stop
    $av = if ($mp.AntivirusEnabled -and $mp.RealTimeProtectionEnabled) { 'Ativo, proteção em tempo real ligada' } else { 'Desligado ou parcial' }
    $secRows += Row 'Microsoft Defender' $av
    $secRows += Row 'Definições de vírus' ("{0:dd/MM/yyyy}" -f $mp.AntivirusSignatureLastUpdated)
    if ($mp.AntivirusEnabled -and $mp.RealTimeProtectionEnabled) { $Goods.Add('Antivírus (Microsoft Defender) ativo.') }
} catch {
    $other = Get-CimInstance -Namespace root\SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue | Select-Object -ExpandProperty displayName
    $secRows += Row 'Antivírus' $(if ($other) { $other -join ', ' } else { 'Não identificado' })
}
$fw = Get-NetFirewallProfile -ErrorAction SilentlyContinue
if ($fw) {
    $fwOn = @($fw | Where-Object Enabled).Count -eq @($fw).Count
    $secRows += Row 'Firewall' $(if ($fwOn) { 'Ativo' } else { 'Desligado em algum perfil' })
    if (-not $fwOn) { $Alerts.Add('Firewall do Windows desligado em algum perfil de rede.') }
}
$bl = manage-bde -status $env:SystemDrive 2>$null | Out-String
$secRows += Row 'Criptografia (BitLocker)' $(if ($bl -match '(Protection On|Proteção Ativada|Proteção ativada)') { 'Ativa — guarde a chave de recuperação' } else { 'Desativada' })

# Dispositivos sem driver / com problema (22 = desativado pelo usuário, 45 = desconectado)
$badDevices = @(Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
    Where-Object { $_.ConfigManagerErrorCode -and $_.ConfigManagerErrorCode -notin 22, 45 } |
    ForEach-Object { if ($_.Name) { $_.Name } else { $_.DeviceID } } | Sort-Object -Unique)
if ($badDevices.Count) { $Alerts.Add("Dispositivos sem driver ou com problema: $($badDevices -join '; '). Instale os drivers pelo site do fabricante.") }
else { $Goods.Add('Todos os dispositivos estão com driver.') }

# Som: há alguma saída de áudio funcionando?
$audioOut = @(Get-PnpDevice -Class AudioEndpoint -PresentOnly -ErrorAction SilentlyContinue |
    Where-Object { $_.Status -eq 'OK' -and $_.InstanceId -like 'SWD\MMDEVAPI\{0.0.0.*' })
if ($audioOut.Count -eq 0) { $Alerts.Add('Nenhuma saída de som funcionando: falta o driver de áudio do fabricante (em notebooks Intel recentes: Intel Smart Sound Technology + Realtek/Cirrus).') }

# Serviços realizados
$services = @()
if ($ServicesFile -and (Test-Path $ServicesFile)) { $services = Get-Content $ServicesFile -Encoding UTF8 | Where-Object { $_ -match '\S' } }

# Programas instalados (resumo)
$apps = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName -and -not $_.SystemComponent -and $_.DisplayName -notmatch '^(Update for|Security Update|Microsoft Visual C\+\+|Microsoft \.NET|Microsoft Edge Update|Microsoft Update Health|KB\d)' } |
    Sort-Object DisplayName -Unique | Select-Object -ExpandProperty DisplayName

# ---------- HTML ----------
$date   = Get-Date
$gpuTxt = ($gpus | ForEach-Object { $_.Name }) -join ' + '
$model  = "$($cs.Manufacturer) $($cs.Model)".Trim()

$alertsHtml = if ($Alerts.Count) { ($Alerts | ForEach-Object { "<li>$(Enc $_)</li>" }) -join '' } else { '<li class="ok">Nenhum problema encontrado.</li>' }
$goodsHtml  = ($Goods | ForEach-Object { "<li>$(Enc $_)</li>" }) -join ''
$servHtml   = if ($services.Count) { "<section><h2>Serviços realizados</h2><ul class='check'>$(($services | ForEach-Object { "<li>$(Enc $_)</li>" }) -join '')</ul></section>" } else { '' }
$batHtml    = if ($batRows) { "<section><h2>Bateria</h2><table>$batRows</table></section>" } else { '' }
$appsHtml   = ($apps | ForEach-Object { "<span>$(Enc $_)</span>" }) -join ''

$html = @"
<!DOCTYPE html>
<html lang="pt-BR"><head><meta charset="utf-8">
<title>Laudo $(Enc $env:COMPUTERNAME) - $($date.ToString('dd-MM-yyyy'))</title>
<link href="https://fonts.googleapis.com/css2?family=Montserrat:wght@400;600;800&display=swap" rel="stylesheet">
<style>
  :root { --g:#007a55; --g2:#00d492; --dk:#0c1210; --mut:#5b6763; --line:#e3e9e6; }
  * { box-sizing:border-box; }
  body { margin:0; background:#f2f5f4; font-family:Montserrat,'Segoe UI',Arial,sans-serif; color:var(--dk); font-size:13px; }
  .page { max-width:860px; margin:24px auto; background:#fff; padding:40px 48px; box-shadow:0 2px 20px rgba(0,0,0,.06); }
  header { display:flex; justify-content:space-between; align-items:flex-start; border-bottom:3px solid var(--g); padding-bottom:18px; }
  .logo { font-weight:800; font-size:26px; letter-spacing:-.5px; }
  .logo b { color:var(--g); }
  h1 { font-size:20px; margin:18px 0 4px; }
  .sub { color:var(--mut); }
  .meta { text-align:right; color:var(--mut); line-height:1.6; }
  section { margin-top:26px; }
  h2 { font-size:12px; text-transform:uppercase; letter-spacing:1.5px; color:var(--g); margin:0 0 10px; }
  table { width:100%; border-collapse:collapse; }
  th, td { text-align:left; padding:7px 10px; border-bottom:1px solid var(--line); vertical-align:top; }
  th { width:34%; color:var(--mut); font-weight:600; }
  table.disks th { width:auto; background:#f6f9f8; }
  .ok { color:var(--g); font-weight:600; } .bad { color:#c0392b; font-weight:600; }
  .grid { display:grid; grid-template-columns:1fr 1fr; gap:24px; }
  ul { margin:0; padding-left:18px; line-height:1.7; }
  ul.check { list-style:none; padding:0; } ul.check li::before { content:'✓  '; color:var(--g); font-weight:800; }
  .alert { background:#fff7e6; border-left:4px solid #e0a800; padding:12px 16px; }
  .good { background:#eefaf5; border-left:4px solid var(--g); padding:12px 16px; }
  .apps { display:flex; flex-wrap:wrap; gap:6px; } .apps span { background:#f2f5f4; padding:3px 8px; border-radius:4px; font-size:11px; }
  footer { margin-top:34px; padding-top:16px; border-top:1px solid var(--line); display:flex; justify-content:space-between; color:var(--mut); font-size:12px; }
  .sign { margin-top:40px; width:260px; border-top:1px solid var(--dk); padding-top:6px; text-align:center; color:var(--mut); font-size:12px; }
  .print { position:fixed; right:24px; bottom:24px; background:var(--g); color:#fff; border:0; padding:12px 20px; border-radius:6px; font:600 14px Montserrat,sans-serif; cursor:pointer; }
  @media print { body { background:#fff; } .page { box-shadow:none; margin:0; padding:24px; max-width:none; } .print { display:none; } section { break-inside:avoid; } }
</style></head>
<body><div class="page">
<header>
  <div><div class="logo">&gt;<b>$(Enc $Brand.Nome)</b>_</div>
       <h1>Laudo técnico do computador</h1>
       <div class="sub">$(Enc $model) • $(Enc $env:COMPUTERNAME)</div></div>
  <div class="meta">$($date.ToString('dd/MM/yyyy HH:mm'))<br>$(Enc $Brand.Site)<br>WhatsApp $(Enc $Brand.WhatsApp)</div>
</header>

<section><h2>Resumo</h2>
  <div class="grid">
    <div class="alert"><strong>Pontos de atenção</strong><ul>$alertsHtml</ul></div>
    <div class="good"><strong>Tudo certo</strong><ul>$(if ($goodsHtml) { $goodsHtml } else { '<li>—</li>' })</ul></div>
  </div>
</section>

$servHtml

<section><h2>Equipamento</h2><table>
  $(Row 'Fabricante / modelo' $model)
  $(Row 'Número de série' $bios.SerialNumber)
  $(Row 'Processador' ("$($cpu.Name.Trim()) — $($cpu.NumberOfCores) núcleos / $($cpu.NumberOfLogicalProcessors) threads"))
  $(Row 'Memória RAM' $ramDesc)
  $(Row 'Placa de vídeo' $gpuTxt)
  $(Row 'BIOS' ("$($bios.SMBIOSBIOSVersion) ($('{0:dd/MM/yyyy}' -f $bios.ReleaseDate))"))
</table></section>

<section><h2>Armazenamento</h2>
  <table class="disks"><tr><th>Disco</th><th>Tipo</th><th>Tamanho</th><th>Estado</th><th>Detalhes</th></tr>$($diskRows -join '')</table>
  <p class="sub">Unidade do sistema ($env:SystemDrive): $(GB $sysVol.SizeRemaining) livres de $(GB $sysVol.Size) ($freePct% livre)</p>
</section>

<section><h2>Sistema</h2><table>
  $(Row 'Windows' $osName)
  $(Row 'Versão' $osVer)
  $(Row 'Ativação' $(if ($activated) { 'Ativado' } else { 'Não ativado' }))
  $(Row 'Instalado em' ('{0:dd/MM/yyyy}' -f $os.InstallDate))
</table></section>

$batHtml

<section><h2>Segurança</h2><table>$secRows</table></section>

<section><h2>Programas instalados ($(@($apps).Count))</h2><div class="apps">$appsHtml</div></section>

<div class="sign">$(Enc $Brand.Nome) — responsável técnico</div>
<footer><span>&gt;$(Enc $Brand.Nome)_ • $(Enc $Brand.Site)</span><span>WhatsApp $(Enc $Brand.WhatsApp) • $(Enc $Brand.Email)</span></footer>
</div>
<button class="print" onclick="window.print()">Imprimir / salvar PDF</button>
</body></html>
"@

$name = "Laudo - $env:COMPUTERNAME - $($date.ToString('yyyy-MM-dd HHmm')).html"
$archive = Join-Path $env:LOCALAPPDATA 'pedro\laudos'
New-Item -ItemType Directory -Path $archive -Force | Out-Null
$desktop = [Environment]::GetFolderPath('Desktop')
$file = Join-Path $desktop $name
[IO.File]::WriteAllText($file, $html, (New-Object System.Text.UTF8Encoding($true)))
Copy-Item $file (Join-Path $archive $name) -Force

# Web app do site (janela própria do Edge, com a logo) na Área de Trabalho e no menu Iniciar de todos os usuários
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $url    = "https://$($Brand.Site)"
    $dataDir = Join-Path $env:ProgramData $Brand.Nome
    New-Item -ItemType Directory -Path $dataDir -Force | Out-Null
    $ico = Join-Path $dataDir 'icone.ico'
    try { Invoke-WebRequest -UseBasicParsing -Uri "$url/favicon.ico" -OutFile $ico -ErrorAction Stop } catch {}

    $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    $publicDesktop = [Environment]::GetFolderPath('CommonDesktopDirectory')
    $startMenu     = [Environment]::GetFolderPath('CommonPrograms')
    # versões antigas do atalho
    foreach ($old in "$($Brand.Nome) - suporte.url", "$($Brand.Nome).lnk") {
        Remove-Item (Join-Path $publicDesktop $old), (Join-Path $startMenu $old) -Force -ErrorAction SilentlyContinue
    }

    $shell = New-Object -ComObject WScript.Shell
    foreach ($dir in $publicDesktop, $startMenu) {
        $sc = $shell.CreateShortcut((Join-Path $dir "$($Brand.Atalho).lnk"))
        if ($edge) { $sc.TargetPath = $edge; $sc.Arguments = "--app=$url" }
        else       { $sc.TargetPath = $url }
        if (Test-Path $ico) { $sc.IconLocation = "$ico,0" }
        $sc.Description = "$($Brand.Nome) — suporte técnico e sites • WhatsApp $($Brand.WhatsApp)"
        $sc.Save()
    }
} catch {}

if (-not $NoOpen) { Start-Process $file }
Write-Output $file

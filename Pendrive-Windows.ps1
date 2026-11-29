<#
    Pendrive de instalação automática — devbossle
    pedro --pendrive

    Coloca um arquivo de respostas (autounattend.xml) num pendrive de instalação do Windows 10/11
    que você já criou (Media Creation Tool, Rufus etc.). Com ele, a instalação:
      - pula as perguntas da configuração inicial (privacidade, Cortana, etc.)
      - cria uma conta LOCAL, sem exigir conta Microsoft nem internet
      - deixa idioma, teclado ABNT2 e fuso de Brasília prontos
      - no primeiro login, espera a internet e abre o menu do pedro
    A escolha de PARTIÇÃO continua manual — o pendrive nunca apaga um disco sozinho.
#>

$Host.UI.RawUI.WindowTitle = 'pedro --pendrive'

function Ask([string]$q, [bool]$default = $true) {
    $hint = if ($default) { 'S/n' } else { 's/N' }
    $r = Read-Host "  $q ($hint)"
    if ([string]::IsNullOrWhiteSpace($r)) { return $default }
    return $r -match '^[sSyY]'
}
function Fail([string]$m) { Write-Host ''; Write-Host "  ✗ $m" -ForegroundColor Red; Write-Host ''; Read-Host '  Enter para sair' | Out-Null; exit 1 }
function X([string]$s) { [System.Security.SecurityElement]::Escape($s) }

Clear-Host
Write-Host ''
Write-Host '  ┌───────────────────────────────────────────┐' -ForegroundColor Blue
Write-Host '  │  pedro --pendrive  •  instalação automática│' -ForegroundColor Blue
Write-Host '  └───────────────────────────────────────────┘' -ForegroundColor Blue
Write-Host ''
Write-Host '  Antes: crie o pendrive do Windows normalmente (Media Creation Tool ou Rufus).' -ForegroundColor DarkGray
Write-Host '  Este passo só adiciona as respostas automáticas nele.' -ForegroundColor DarkGray

# 1. Encontrar pendrives de instalação do Windows
$media = @(Get-Volume -ErrorAction SilentlyContinue | Where-Object {
    $_.DriveLetter -and (Test-Path "$($_.DriveLetter):\sources") -and
    ((Test-Path "$($_.DriveLetter):\sources\install.wim") -or (Test-Path "$($_.DriveLetter):\sources\install.esd") -or (Test-Path "$($_.DriveLetter):\sources\install.swm"))
})
if ($media.Count -eq 0) { Fail 'Nenhum pendrive de instalação do Windows encontrado. Crie o pendrive primeiro e conecte-o.' }

Write-Host ''
Write-Host '  Pendrives de instalação encontrados:' -ForegroundColor White
for ($i = 0; $i -lt $media.Count; $i++) {
    $v = $media[$i]
    Write-Host ("   {0}  {1}:  {2}" -f ($i + 1), $v.DriveLetter, $(if ($v.FileSystemLabel) { $v.FileSystemLabel } else { '(sem nome)' }))
}
$n = 1
if ($media.Count -gt 1) {
    $c = Read-Host '  Qual usar? (número)'
    if (-not [int]::TryParse($c, [ref]$n) -or $n -lt 1 -or $n -gt $media.Count) { Fail 'Opção inválida.' }
}
$drive = "$($media[$n - 1].DriveLetter):"

# Idioma da mídia (para não pedir pt-BR numa ISO em inglês, o que trava a instalação)
$hasPtBr = $false
$langIni = "$drive\sources\lang.ini"
if (Test-Path $langIni) { $hasPtBr = (Get-Content $langIni -ErrorAction SilentlyContinue) -match '^\s*pt-BR\s*=' }
if (-not $hasPtBr) { Write-Host '  A mídia não é em português: vou configurar só teclado e fuso (o idioma fica o da mídia).' -ForegroundColor Yellow }

# 2. Conta local
Write-Host ''
$user = Read-Host '  Nome da conta do usuário (Enter = Usuario)'
if ([string]::IsNullOrWhiteSpace($user)) { $user = 'Usuario' }
$user = $user.Trim()
if ($user -match '[\\/\[\]:;|=,+*?<>"@]' -or $user.Length -gt 20) { Fail 'Nome de conta inválido (até 20 caracteres, sem símbolos como \ / : * ? " < > |).' }
$pass = Read-Host '  Senha da conta (Enter = sem senha; o cliente pode criar depois)'
$runPedro = Ask 'Abrir o menu do pedro automaticamente no primeiro login?' $true

if (Test-Path "$drive\autounattend.xml") {
    if (-not (Ask "Já existe um autounattend.xml em $drive. Substituir?" $true)) { exit }
    Copy-Item "$drive\autounattend.xml" "$drive\autounattend.antigo.xml" -Force
}

# 3. Montar o XML
$arch = 'processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS"'
$intlPE = if ($hasPtBr) { @"
    <component name="Microsoft-Windows-International-Core-WinPE" $arch>
      <SetupUILanguage><UILanguage>pt-BR</UILanguage></SetupUILanguage>
      <InputLocale>0416:00010416</InputLocale>
      <SystemLocale>pt-BR</SystemLocale>
      <UILanguage>pt-BR</UILanguage>
      <UserLocale>pt-BR</UserLocale>
    </component>
"@ } else { '' }
$intlOobe = if ($hasPtBr) { @"
    <component name="Microsoft-Windows-International-Core" $arch>
      <InputLocale>0416:00010416</InputLocale>
      <SystemLocale>pt-BR</SystemLocale>
      <UILanguage>pt-BR</UILanguage>
      <UserLocale>pt-BR</UserLocale>
    </component>
"@ } else { @"
    <component name="Microsoft-Windows-International-Core" $arch>
      <InputLocale>0416:00010416</InputLocale>
    </component>
"@ }

$firstLogon = ''
if ($runPedro) {
    # Procura o Primeiro-Login.ps1 em qualquer unidade (o pendrive pode mudar de letra).
    # Se o pendrive já tiver sido removido, só espera a internet e abre o pedro online.
    $ps = "`$f = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path `$_.Root 'pedro\Primeiro-Login.ps1' } | Where-Object { Test-Path `$_ } | Select-Object -First 1; " +
          "if (`$f) { & `$f } else { " +
          "while (-not (Test-Connection 1.1.1.1 -Count 1 -Quiet)) { Write-Host 'Aguardando internet... conecte no Wi-Fi ou no cabo.' -ForegroundColor Yellow; Start-Sleep 5 }; " +
          "[Net.ServicePointManager]::SecurityProtocol = 'Tls12'; irm https://devbossle.com.br/pedro | iex }"
    $firstLogon = @"
      <FirstLogonCommands>
        <SynchronousCommand wcm:action="add">
          <Order>1</Order>
          <CommandLine>cmd /c start "pedro" powershell.exe -NoExit -NoProfile -ExecutionPolicy Bypass -Command "$(X $ps)"</CommandLine>
          <Description>Abrir o pedro</Description>
        </SynchronousCommand>
      </FirstLogonCommands>
"@
}

$xml = @"
<?xml version="1.0" encoding="utf-8"?>
<!-- Gerado pelo comando pedro (opção pendrive), devbossle. Partição continua manual. -->
<unattend xmlns="urn:schemas-microsoft-com:unattend" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
  <settings pass="windowsPE">
$intlPE
    <component name="Microsoft-Windows-Setup" $arch>
      <UserData>
        <AcceptEula>true</AcceptEula>
      </UserData>
    </component>
  </settings>
  <settings pass="specialize">
    <component name="Microsoft-Windows-Deployment" $arch>
      <RunSynchronous>
        <RunSynchronousCommand wcm:action="add">
          <Order>1</Order>
          <Path>reg.exe add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\OOBE" /v BypassNRO /t REG_DWORD /d 1 /f</Path>
        </RunSynchronousCommand>
      </RunSynchronous>
    </component>
  </settings>
  <settings pass="oobeSystem">
$intlOobe
    <component name="Microsoft-Windows-Shell-Setup" $arch>
      <AutoLogon>
        <Enabled>true</Enabled>
        <LogonCount>1</LogonCount>
        <Username>$(X $user)</Username>
        <Password><Value>$(X $pass)</Value><PlainText>true</PlainText></Password>
      </AutoLogon>
$firstLogon
      <OOBE>
        <HideEULAPage>true</HideEULAPage>
        <HideOEMRegistrationScreen>true</HideOEMRegistrationScreen>
        <HideOnlineAccountScreens>true</HideOnlineAccountScreens>
        <HideWirelessSetupInOOBE>false</HideWirelessSetupInOOBE>
        <ProtectYourPC>3</ProtectYourPC>
      </OOBE>
      <TimeZone>E. South America Standard Time</TimeZone>
      <UserAccounts>
        <LocalAccounts>
          <LocalAccount wcm:action="add">
            <Name>$(X $user)</Name>
            <DisplayName>$(X $user)</DisplayName>
            <Group>Administrators</Group>
            <Password><Value>$(X $pass)</Value><PlainText>true</PlainText></Password>
          </LocalAccount>
        </LocalAccounts>
      </UserAccounts>
    </component>
  </settings>
</unattend>
"@

# Valida o XML antes de gravar
try { [xml]$xml | Out-Null } catch { Fail "Erro ao montar o XML: $($_.Exception.Message)" }

[IO.File]::WriteAllText("$drive\autounattend.xml", $xml, (New-Object System.Text.UTF8Encoding($false)))

# Pasta para drivers (rede/Wi-Fi) que o setup instala antes de tudo
$drv = "$drive\pedro\drivers"
New-Item -ItemType Directory -Path $drv -Force | Out-Null
@(
    'Coloque aqui drivers (.inf) que o PC precisa ANTES de ter internet — principalmente Wi-Fi e rede.',
    'O "pedro --setup-inicial" instala tudo desta pasta antes do resto (aba Drivers).',
    '',
    'Dica: para notebooks com Intel 11ª geração ou mais nova que não mostram o disco na instalação,',
    'coloque também o driver Intel RST/VMD aqui e use "Carregar driver" na tela de partições.'
) | Set-Content "$drv\LEIA-ME.txt" -Encoding UTF8

# Script do primeiro login (instala drivers offline antes de precisar de internet)
$plDest = "$drive\pedro\Primeiro-Login.ps1"
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    Invoke-WebRequest -UseBasicParsing -Uri 'https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main/Primeiro-Login.ps1' -OutFile $plDest -ErrorAction Stop
} catch {
    $local = Join-Path $PSScriptRoot 'Primeiro-Login.ps1'
    if (Test-Path $local) { Copy-Item $local $plDest -Force }
    else { Write-Host '  ! Não consegui baixar o Primeiro-Login.ps1 — no 1º login ele vai direto para a internet.' -ForegroundColor Yellow }
}

# Drivers de rede DESTE PC (útil quando você vai formatar este mesmo computador)
if (Ask 'Copiar para o pendrive os drivers de rede/Wi-Fi deste PC? (use se for formatar ESTE PC)' $false) {
    $model = ((Get-CimInstance Win32_ComputerSystem).Model -replace '[\\/:*?"<>|]', '').Trim()
    $tmp = Join-Path $env:TEMP 'pedro-drivers-rede'
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    $netInfs = Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue |
        Where-Object { $_.DeviceClass -eq 'NET' -and $_.InfName -like 'oem*.inf' } | Select-Object -ExpandProperty InfName -Unique
    $n = 0
    foreach ($inf in $netInfs) {
        $out = Join-Path $tmp ($inf -replace '\.inf$', '')
        New-Item -ItemType Directory -Path $out -Force | Out-Null
        pnputil /export-driver $inf "$out" 2>&1 | Out-Null
        if (Get-ChildItem $out -Filter *.inf -ErrorAction SilentlyContinue) { $n++ } else { Remove-Item $out -Recurse -Force }
    }
    if ($n -gt 0) {
        if (-not $model) { $model = 'este-pc' }
        New-Item -ItemType Directory -Path "$drv\$model" -Force | Out-Null
        Copy-Item "$tmp\*" "$drv\$model" -Recurse -Force
        Write-Host "  ✓ $n driver(s) de rede copiados para $drv\$model" -ForegroundColor Green
    } else {
        Write-Host '  ! Nenhum driver de rede de terceiros encontrado (o Windows já deve ter o driver nativo).' -ForegroundColor Yellow
    }
}

Write-Host ''
Write-Host '  ───────────────────────────────────────────' -ForegroundColor Blue
Write-Host "  ✓ Pendrive $drive pronto!" -ForegroundColor Green
Write-Host "    Conta local: $user$(if ($pass) { ' (com senha)' } else { ' (sem senha)' })" -ForegroundColor Gray
Write-Host '    Na instalação você ainda escolhe a edição/chave e a PARTIÇÃO.' -ForegroundColor Gray
Write-Host "    Pasta para drivers de rede: $drv" -ForegroundColor Gray
Write-Host ''
Write-Host '  Atenção: qualquer PC que der boot por este pendrive vai usar essas respostas.' -ForegroundColor Yellow
Write-Host '  Para voltar ao normal, apague o autounattend.xml do pendrive.' -ForegroundColor Yellow
Write-Host ''
Read-Host '  Enter para fechar' | Out-Null

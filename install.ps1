# Instalador do comando "pedro"
# Uso (PowerShell):  irm https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main/install.ps1 | iex

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = 'https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main'
$Dir  = Join-Path $env:LOCALAPPDATA 'pedro'

Write-Host ''
Write-Host '  Instalando o comando "pedro"...' -ForegroundColor Cyan
New-Item -ItemType Directory -Path $Dir -Force | Out-Null

foreach ($f in 'pedro.cmd', 'pedro.ps1') {
    Invoke-WebRequest -UseBasicParsing -Uri "$Repo/$f" -OutFile (Join-Path $Dir $f)
}

# Coloca a pasta no PATH do usuário
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (($userPath -split ';') -notcontains $Dir) {
    [Environment]::SetEnvironmentVariable('Path', (($userPath.TrimEnd(';') + ';' + $Dir).TrimStart(';')), 'User')
}
$env:Path += ";$Dir"

Write-Host '  Pronto! Comandos disponíveis (abra um terminal novo):' -ForegroundColor Green
Write-Host '    pedro --setup-inicial   abre o setup do Windows'
Write-Host '    pedro --atualizar       baixa a versão mais nova do comando'
Write-Host '    pedro --ajuda           mostra a ajuda'
Write-Host ''

$r = Read-Host '  Abrir o setup inicial agora? (S/n)'
if ($r -eq '' -or $r -match '^[sSyY]') { & (Join-Path $Dir 'pedro.ps1') --setup-inicial }

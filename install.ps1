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

Write-Host '  Pronto! A partir de agora é só digitar  pedro  em qualquer terminal.' -ForegroundColor Green
Write-Host ''
Start-Sleep 1
& (Join-Path $Dir 'pedro.ps1')

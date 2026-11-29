# Comando "pedro" — ferramentas da devbossle
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = 'https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main'
$Dir  = Split-Path -Parent $PSCommandPath

function Show-Help {
    Write-Host ''
    Write-Host '  pedro — ferramentas da devbossle' -ForegroundColor Cyan
    Write-Host ''
    Write-Host '    pedro --setup-inicial   otimiza, remove bloatware e instala apps (interface gráfica)'
    Write-Host '    pedro --atualizar       baixa a versão mais nova do comando'
    Write-Host '    pedro --ajuda           mostra esta ajuda'
    Write-Host ''
}

switch ($args[0]) {
    { $_ -in '--setup-inicial', 'setup', '-s' } {
        # Sempre baixa a versão mais recente do setup
        $file = Join-Path $env:TEMP 'Setup-Windows.ps1'
        Write-Host '  Baixando o setup mais recente...' -ForegroundColor Cyan
        Invoke-WebRequest -UseBasicParsing -Uri "$Repo/Setup-Windows.ps1" -OutFile $file
        Write-Host '  Abrindo (aceite a permissão de administrador)...' -ForegroundColor Cyan
        Start-Process powershell.exe -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$file`""
    }
    { $_ -in '--atualizar', 'update', '-u' } {
        foreach ($f in 'pedro.cmd', 'pedro.ps1') {
            Invoke-WebRequest -UseBasicParsing -Uri "$Repo/$f" -OutFile (Join-Path $Dir $f)
        }
        Write-Host '  Comando "pedro" atualizado.' -ForegroundColor Green
    }
    default { Show-Help }
}

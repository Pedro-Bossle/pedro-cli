# Comando "pedro" — ferramentas da devbossle
# Digite só "pedro" para abrir o menu.
$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$Repo = 'https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main'
$Dir  = Split-Path -Parent $PSCommandPath

# Baixa a versão mais nova de um script do repositório e roda como administrador
function Start-Remote($name, $extra = '', [switch]$Hidden) {
    $file = Join-Path $env:TEMP $name
    Write-Host "  Baixando a versão mais recente..." -ForegroundColor DarkGray
    Invoke-WebRequest -UseBasicParsing -Uri "$Repo/$name" -OutFile $file
    $style = if ($Hidden) { '-WindowStyle Hidden ' } else { '' }
    $argList = "-NoProfile -ExecutionPolicy Bypass $style-File `"$file`" $extra"
    $isAdmin = (New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    if ($isAdmin) { Start-Process powershell.exe -ArgumentList $argList -Wait }
    else          { Start-Process powershell.exe -ArgumentList $argList -Verb RunAs }
}

function Update-Self {
    foreach ($f in 'pedro.cmd', 'pedro.ps1') {
        Invoke-WebRequest -UseBasicParsing -Uri "$Repo/$f" -OutFile (Join-Path $Dir $f)
    }
    Write-Host '  Comando "pedro" atualizado.' -ForegroundColor Green
}

function Show-Menu {
    while ($true) {
        Clear-Host
        Write-Host ''
        Write-Host '   >devbossle_  ferramentas' -ForegroundColor Green
        Write-Host '  ─────────────────────────────────────────' -ForegroundColor DarkGray
        Write-Host '   1  Setup inicial      (PC novo / formatado)'
        Write-Host '   2  Otimizar           (revisão e limpeza)'
        Write-Host '   3  Otimizar completo  (+ reparo do sistema, demora)'
        Write-Host '   4  Agendar otimização automática (a cada 4 semanas)'
        Write-Host '   5  Remover agendamento'
        Write-Host '   6  Atualizar o comando pedro'
        Write-Host '   0  Sair'
        Write-Host '  ─────────────────────────────────────────' -ForegroundColor DarkGray
        $c = Read-Host '   Escolha'
        switch ($c) {
            '1' { Start-Remote 'Setup-Windows.ps1' -Hidden; return }
            '2' { Start-Remote 'Otimizar-Windows.ps1'; return }
            '3' { Start-Remote 'Otimizar-Windows.ps1' '--completo'; return }
            '4' { Start-Remote 'Otimizar-Windows.ps1' '--agendar'; return }
            '5' { Start-Remote 'Otimizar-Windows.ps1' '--desagendar'; return }
            '6' { Update-Self; Start-Sleep 2 }
            '0' { return }
        }
    }
}

$cmd  = $args[0]
$rest = ($args | Select-Object -Skip 1) -join ' '

switch ($cmd) {
    { $_ -in '--setup-inicial', 'setup', '-s' } { Start-Remote 'Setup-Windows.ps1' -Hidden }
    { $_ -in '--otimizar', 'otimizar', '-o' }    { Start-Remote 'Otimizar-Windows.ps1' $rest }
    { $_ -in '--atualizar', 'atualizar', '-u' }  { Update-Self }
    { $_ -in '--ajuda', '-h', '--help' } {
        Write-Host ''
        Write-Host '  pedro                      abre o menu' -ForegroundColor Cyan
        Write-Host '  pedro --setup-inicial      setup de PC novo (interface gráfica)'
        Write-Host '  pedro --otimizar           revisão/limpeza  [--completo] [--sem-atualizar] [--agendar] [--desagendar]'
        Write-Host '  pedro --atualizar          atualiza o comando'
        Write-Host ''
    }
    default { Show-Menu }
}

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
    try { Invoke-WebRequest -UseBasicParsing -Uri "$Repo/$name" -OutFile $file }
    catch { Write-Host "  Sem internet ou GitHub fora do ar: $($_.Exception.Message)" -ForegroundColor Red; Start-Sleep 4; return }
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
        Write-Host '  ─────────────────────────────────────────────' -ForegroundColor DarkGray
        Write-Host '   FORMATAÇÃO' -ForegroundColor DarkGray
        Write-Host '   1  Backup antes de formatar'
        Write-Host '   2  Preparar pendrive de instalação automática'
        Write-Host '   3  Setup inicial        (PC novo / formatado)'
        Write-Host '   4  Restaurar backup'
        Write-Host '   MANUTENÇÃO' -ForegroundColor DarkGray
        Write-Host '   5  Otimizar             (revisão e limpeza)'
        Write-Host '   6  Otimizar completo    (+ reparo do sistema, demora)'
        Write-Host '   7  Gerar laudo do PC'
        Write-Host '   8  Agendar otimização automática (a cada 4 semanas)'
        Write-Host '   9  Remover agendamento'
        Write-Host '  ─────────────────────────────────────────────' -ForegroundColor DarkGray
        Write-Host '   u  Atualizar o comando pedro     0  Sair' -ForegroundColor DarkGray
        $c = Read-Host '   Escolha'
        switch ($c) {
            '1' { Start-Remote 'Backup-Windows.ps1'; return }
            '2' { Start-Remote 'Pendrive-Windows.ps1'; return }
            '3' { Start-Remote 'Setup-Windows.ps1' -Hidden; return }
            '4' { Start-Remote 'Backup-Windows.ps1' '--restaurar'; return }
            '5' { Start-Remote 'Otimizar-Windows.ps1'; return }
            '6' { Start-Remote 'Otimizar-Windows.ps1' '--completo'; return }
            '7' { Start-Remote 'Laudo-Windows.ps1' -Hidden; return }
            '8' { Start-Remote 'Otimizar-Windows.ps1' '--agendar'; return }
            '9' { Start-Remote 'Otimizar-Windows.ps1' '--desagendar'; return }
            'u' { Update-Self; Start-Sleep 2 }
            '0' { return }
        }
    }
}

$cmd  = $args[0]
$rest = ($args | Select-Object -Skip 1) -join ' '

switch ($cmd) {
    { $_ -in '--setup-inicial', 'setup', '-s' } { Start-Remote 'Setup-Windows.ps1' -Hidden }
    { $_ -in '--otimizar', 'otimizar', '-o' }    { Start-Remote 'Otimizar-Windows.ps1' $rest }
    { $_ -in '--backup', 'backup', '-b' }        { Start-Remote 'Backup-Windows.ps1' }
    { $_ -in '--restaurar', 'restaurar', '-r' }  { Start-Remote 'Backup-Windows.ps1' '--restaurar' }
    { $_ -in '--laudo', 'laudo', '-l' }          { Start-Remote 'Laudo-Windows.ps1' -Hidden }
    { $_ -in '--pendrive', 'pendrive', '-p' }    { Start-Remote 'Pendrive-Windows.ps1' }
    { $_ -in '--atualizar', 'atualizar', '-u' }  { Update-Self }
    { $_ -in '--ajuda', '-h', '--help' } {
        Write-Host ''
        Write-Host '  pedro                  abre o menu' -ForegroundColor Cyan
        Write-Host '  pedro --backup         backup antes de formatar (pendrive/HD externo)'
        Write-Host '  pedro --pendrive       prepara o pendrive do Windows para instalar sozinho'
        Write-Host '  pedro --setup-inicial  setup de PC novo (interface gráfica)'
        Write-Host '  pedro --restaurar      devolve o backup no PC formatado'
        Write-Host '  pedro --otimizar       revisão/limpeza  [--completo] [--sem-atualizar] [--agendar] [--desagendar]'
        Write-Host '  pedro --laudo          gera o laudo do PC (HTML para imprimir/PDF)'
        Write-Host '  pedro --atualizar      atualiza o comando'
        Write-Host ''
    }
    default { Show-Menu }
}

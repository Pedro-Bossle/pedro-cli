# pedro-cli

Ferramentas da **devbossle** para formatar, configurar e manter PCs com Windows 10 e 11.

## Instalar

Abra o **PowerShell** e cole:

```powershell
irm https://devbossle.com.br/pedro | iex
```

Depois é só digitar **`pedro`** em qualquer terminal para abrir o menu.

## Fluxo de uma formatação

1. **`pedro --backup`** no PC antigo → salva tudo num pendrive/HD externo
2. **`pedro --pendrive`** (uma vez) → seu pendrive do Windows passa a instalar sozinho
3. Formata: no boot só escolhe a partição; conta local, idioma e teclado já vêm prontos
4. No primeiro login (com o pendrive ainda conectado) os **drivers de Wi-Fi/rede são instalados sem internet** — da pasta `pedro\drivers` e do backup desse mesmo modelo — e o **pedro abre sozinho** → **Setup inicial** com um perfil
5. **`pedro --restaurar`** → arquivos, Wi-Fi, favoritos e drivers de volta
6. O setup gera o **laudo** na Área de Trabalho para entregar ao cliente

## Menu

```
 FORMATAÇÃO
 1  Backup antes de formatar
 2  Preparar pendrive de instalação automática
 3  Setup inicial        (PC novo / formatado)
 4  Restaurar backup
 MANUTENÇÃO
 5  Otimizar             (revisão e limpeza)
 6  Otimizar completo    (+ reparo do sistema, demora)
 7  Gerar laudo do PC
 8  Agendar otimização automática (a cada 4 semanas)
 9  Remover agendamento
```

## O que cada parte faz

**Backup / Restaurar** — pastas pessoais de todos os usuários (inclusive as que estão no OneDrive), favoritos do Chrome/Edge/Firefox, redes Wi-Fi com senha, lista de programas (+ reinstalação pelo winget), drivers, chave do Windows da BIOS e **chave de recuperação do BitLocker**.

**Pendrive** — grava `autounattend.xml` num pendrive de instalação já criado (Media Creation Tool/Rufus): pula as perguntas da configuração inicial, cria conta local sem exigir conta Microsoft, pt-BR + ABNT2 + fuso de Brasília e abre o pedro no primeiro login. **A partição continua manual.** Cria também `pedro\drivers` no pendrive para drivers de rede.

**Setup inicial** (interface gráfica) — perfis de um clique (*Padrão, Cliente básico, Escritório, Gamer, Dev*) e as abas:
- *Otimizar*: desempenho, privacidade, idioma/fuso, teclado ABNT2, inicialização rápida, energia
- *Remover apps*: bloatware da Microsoft e de terceiros (Candy Crush, TikTok…)
- *Fabricante*: McAfee, Norton, WildTangent e utilitários de HP/Dell/Lenovo/Acer/ASUS
- *Instalar*: apps pelo winget
- *Drivers*: drivers do pendrive, app oficial do fabricante, Windows Update completo e **drivers que faltam** (detecta dispositivos sem driver — Wi-Fi, touchpad, Bluetooth… — e busca no Windows Update inclusive os opcionais; se ainda faltar, abre a página de drivers do modelo exato)
- *Finalizar*: nome do PC, marca devbossle em Configurações → Sobre, atalho de suporte remoto (RustDesk), comando pedro + otimização agendada, laudo
- *Ativação*: somente meios oficiais (chave da BIOS, licença digital, chave digitada)

**Otimizar** — limpa temporários/caches, remove bloatware que voltou, reaplica ajustes, TRIM/desfragmenta, atualiza apps, lista a inicialização. `--completo` inclui DISM/SFC.

**Laudo** — HTML com a marca devbossle: equipamento, discos (tipo, saúde, desgaste), bateria, segurança, serviços realizados e pontos de atenção (ex.: "trocar HD por SSD"). Botão para imprimir/salvar PDF.

## Personalizar

- Marca e contato: bloco `$Brand` no topo de `Setup-Windows.ps1` e `Laudo-Windows.ps1`
- Listas de apps, bloatware e perfis: catálogos no começo de `Setup-Windows.ps1`

Os scripts são sempre baixados na versão mais recente deste repositório: editou aqui, todos os PCs passam a usar a versão nova.

## Arquivos

| Arquivo | Comando |
|---|---|
| `install.ps1` | instalador (`irm … \| iex`) |
| `pedro.ps1` / `pedro.cmd` | o comando `pedro` e o menu |
| `Setup-Windows.ps1` | `pedro --setup-inicial` |
| `Otimizar-Windows.ps1` | `pedro --otimizar` |
| `Backup-Windows.ps1` | `pedro --backup` / `--restaurar` |
| `Laudo-Windows.ps1` | `pedro --laudo` |
| `Pendrive-Windows.ps1` | `pedro --pendrive` |
| `Primeiro-Login.ps1` | vai para o pendrive; no 1º login instala drivers offline e abre o pedro |
| `Iniciar-Setup.bat` | setup sem instalar nada (dois cliques) |

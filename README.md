# pedro-cli

Ferramentas da **devbossle** para preparar e manter PCs com Windows 10 e 11.

## Instalar

Abra o **PowerShell** e cole:

```powershell
irm https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main/install.ps1 | iex
```

Depois disso, é só digitar **`pedro`** em qualquer terminal para abrir o menu.

## Menu

```
 1  Setup inicial      (PC novo / formatado)
 2  Otimizar           (revisão e limpeza)
 3  Otimizar completo  (+ reparo do sistema, demora)
 4  Agendar otimização automática (a cada 4 semanas)
 5  Remover agendamento
 6  Atualizar o comando pedro
```

## Atalhos (opcional)

| Comando | O que faz |
|---|---|
| `pedro --setup-inicial` | Interface gráfica: otimização, remoção de bloatware, apps de fabricante/antivírus, instalação de apps (winget) e ativação oficial |
| `pedro --otimizar` | Limpa temporários/caches, remove bloatware que voltou, reaplica ajustes, TRIM/desfragmenta, atualiza apps e lista a inicialização |
| `pedro --otimizar --completo` | O mesmo + DISM/SFC e limpeza do WinSxS |
| `pedro --otimizar --agendar` | Roda a revisão sozinha a cada 4 semanas (domingo 12h) |
| `pedro --atualizar` | Atualiza o comando |

Os scripts são sempre baixados na versão mais recente deste repositório: editou aqui, todos os PCs passam a usar a versão nova.

## Observações

- O setup cria um ponto de restauração antes de mexer em algo (marcado por padrão).
- A limpeza não apaga senhas, histórico nem logins dos navegadores.
- Ajustes de usuário valem para a conta que executa.
- Ativação somente por meios oficiais (chave da BIOS, licença digital ou chave digitada).
- Logs: `setup-windows-log.txt` na Área de Trabalho e `%LOCALAPPDATA%\pedro\logs`.

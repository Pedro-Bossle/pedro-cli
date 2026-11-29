# pedro-cli

Ferramentas da **devbossle** para preparar PCs com Windows 10 e 11.

## Instalar o comando `pedro`

Abra o **PowerShell** e cole:

```powershell
irm https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main/install.ps1 | iex
```

## Comandos

| Comando | O que faz |
|---|---|
| `pedro --setup-inicial` | Abre o setup com interface gráfica: otimização, remoção de bloatware, apps de fabricante/antivírus, instalação de apps (winget) e ativação oficial |
| `pedro --atualizar` | Baixa a versão mais nova do comando |
| `pedro --ajuda` | Mostra a ajuda |

O setup é sempre baixado na versão mais recente do repositório, então basta editar o `Setup-Windows.ps1` aqui para mudar o que ele faz.

## Sem instalar nada

Para rodar só o setup, uma única vez:

```powershell
irm https://raw.githubusercontent.com/Pedro-Bossle/pedro-cli/main/install.ps1 | iex
```

e responda **S** quando ele perguntar se quer abrir o setup. Ou baixe a pasta e dê dois cliques em `Iniciar-Setup.bat`.

## Observações

- Cria um ponto de restauração antes de mexer em algo (opção marcada por padrão).
- Os ajustes de usuário valem para a conta que executa o setup.
- A ativação usa só meios oficiais: chave da BIOS, licença digital ou chave digitada.
- Log salvo na Área de Trabalho: `setup-windows-log.txt`.

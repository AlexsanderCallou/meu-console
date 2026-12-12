# meu-console

Transforme um **desktop limpo** numa mistura de **console de games + central
multimídia** de sala — "o seu PS5/Xbox" — operável **100% pelo controle**
(estilo Xbox moderno), ligado na TV.

Você liga a máquina, pega o controle e: joga (Steam + jogos emulados de consoles
que **você possui**), assiste streaming, vê suas câmeras e, no futuro, controla a
casa inteligente. Tudo navegável sem teclado/mouse.

Parte da família de scripts `meu-*`
([`meu-terminal`](https://github.com/AlexsanderCallou/Meu-Terminal),
`meu-fedora`): **open source**, feito pra galera usar e **forkar**.

## Como funciona (o conceito)

1. **Wizard de configuração** — faz as perguntas na frente de quem instala
   (Enter = default, poucas opções) e **gera uma "receita"** (arquivo
   declarativo). Não configura nada; só captura as decisões.
2. **Execução determinística** — o script faz o setup-base reproduzível.
3. **IA como escotilha de escape** — o que não dá pra script, uma IA agêntica lê
   a receita e executa, sempre com confirmação em ações sensíveis.

A ideia é concentrar as decisões no começo e reconstruir a caixa do zero a
partir da receita.

## Princípios

- **Sem pirataria.** Só jogos da Steam e ROMs de jogos que você possui.
- **Controle em primeiro lugar.** Teclado/mouse só como exceção.
- **Reprodutível.** A receita reconstrói tudo.
- **Alvo:** [Bazzite](https://bazzite.gg) (Linux, experiência de console pronta).

## Estado

🚧 **Em construção — fase 1 (fundação) pronta, ainda não testada numa Bazzite real.**

O `meu-console.sh` já faz a fundação:

- **Base CLI** — programas de linha de comando (git, jq, fd, ripgrep, bat,
  tmux, neovim, node) via **brew** (padrão) ou **distrobox**, sem camada visual.
- **Rede** — prefere o cabo e deixa o Wi-Fi de reserva (failover pelo
  NetworkManager).
- **SSH só na rede local** — firewall liberado apenas para a sub-rede da LAN;
  acesso por `<nome-da-máquina>.local` (mDNS). Nada exposto à internet.
- **Agente de IA** — [Command Code](https://commandcode.ai) com guarda-corpo
  (propõe → você confirma; nunca `sudo` silencioso; tudo registrado).
- **Receita** — suas respostas ficam em `~/.config/meu-console/receita.conf`
  (sem segredos; a chave de API vai num `secrets.env` com `chmod 600`).

Próximas fases: console (Game Mode + controle), emulação, media center,
streaming, loja de apps e o executor de IA.

## Como usar

Pré-requisito (manual): instalar a [Bazzite](https://bazzite.gg) — para placa
Nvidia, a imagem `bazzite-nvidia`.

```bash
git clone https://github.com/AlexsanderCallou/meu-console.git
cd meu-console
./meu-console.sh          # pergunta na hora; Enter = padrão
```

Pode rodar quantas vezes quiser: o que já está feito é pulado. Ele nunca
reinicia a máquina sozinho. Fora da Bazzite, ele recusa sem mexer em nada.

## Desenvolvimento

```bash
bash -n meu-console.sh && shellcheck meu-console.sh tests/bin/* && bats tests/
```

Os testes rodam em qualquer Linux: os comandos do sistema (`nmcli`,
`firewall-cmd`, `brew`...) são simulados por stubs em `tests/bin/`.

## Licença

A definir (pretendido: open source).

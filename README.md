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

🚧 **Em planejamento.** O design e os planos de implementação estão sendo
escritos; o script ainda não está disponível. Acompanhe por aqui.

## Licença

A definir (pretendido: open source).

# Pesquisa de melhorias — o que outros jogos ensinam ao Strings (22/10/2026)

Rodada de análise pedida pelo dono: olhar o jogo como ele está hoje (código, dados, métricas de
21/10 e a revisão pré-lançamento de hoje) e pesquisar na rede o que fez outros MMOs crescerem e
segurarem jogadores. Nada foi mudado no jogo nesta rodada.

Para não repetir: os 5 bloqueadores e as 10 sugestões de
[`2026-10-22_launch_review.md`](2026-10-22_launch_review.md) continuam valendo (canal de Ajuda e
"procurando grupo", calendário de eventos, placas de nível, buraco de missões 12–20 etc.). Esta
lista traz o que **ainda não existe** no jogo e tem apoio em fonte externa.

## Como conferi o que já existe

Busca no código (`server/`, `client/`, `shared/`, `resources/data/`):

| Sistema | Situação no Strings |
|---|---|
| Tarefas de caça, ranks de caçador | existe (D-058, `hunting.json`), tarefa fixa por NPC |
| Baú diário, passe, conquistas, bestiário, charms, bosstiário | existe |
| Mercado, guildas, amigos, grupo | existe |
| XP descansado | existe (stamina, `rested_xp_multiplier`) |
| Tamanho do texto | existe (`ui.text_size`) |
| Eventos de mundo / invasões | **não existe** (nenhum `world_event`/`invasion`/`raid`) |
| Registro de coleção de itens | **não existe** |
| Pesca, coleta ou ofício | **não existe** |
| Modo para quem faz live | **não existe** |
| Modo daltônico | **não existe** |
| Bônus de volta / amigo traz amigo | **não existe** |
| Modo leve (bateria, PC fraco) | **não existe** |

## O que a pesquisa mostrou

1. **No Brasil, o que segura jogador é ser leve, simples e social.** A Tibia cresceu aqui por rodar
   em PC fraco e internet ruim, e muita gente que parou ainda entra só para conversar com amigos
   ([Tecnoblog](https://tecnoblog.net/especiais/tibia-25-anos-o-aniversario-do-mmorpg-que-marcou-os-brasileiros/),
   [CNN Brasil](https://www.cnnbrasil.com.br/tecnologia/como-tibia-um-jogo-alemao-de-25-anos-move-paixoes-brasileiras/)).
2. **As lives em português movem a Tibia.** Num mês recente, 6 dos 10 maiores streamers eram da
   comunidade lusófona, com 63% das horas assistidas
   ([Stream Hatchet](https://www.streamhatchet.com/blog/tibias-resurgence-how-streamers-revitalized-a-classic-mmorpg/)).
3. **Os MMOs 2D em pixel art que deram certo em 2025–2026 têm três coisas em comum:** loja que não
   vende poder, nostalgia com conforto moderno e um dev que responde rápido
   ([Soul's Remnant, Massively OP](https://massivelyop.com/2026/08/14/side-scrolling-mmorpg-souls-remnant-lands-on-steam-early-access-to-glowing-reviews/),
   [Nin Online](https://www.indiedb.com/games/nin-online),
   [Kaetram](https://mein-mmo.de/en/kaetram-2d-pixel-mmorpg-steam-release,1128705)).
   O MapleStory, mesmo grande, tem avaliações negativas por pay-to-win.
4. **A Tibia trocou as tarefas fixas por "escolha 1 de 3".** No Winter Update 2025, o jogador
   escolhe 1 entre 3 criaturas, escolhe a dificuldade, pode trocar com fichas de reroll e tem um
   quadro semanal. O objetivo declarado é levar o jogador a áreas novas
   ([TibiaRoute](https://tibiaroute.com/news/Winter-Update-2025-8570-nxyc),
   [Gamers Unchained](https://www.gamersunchained.com/news/classic-mmorpg-tibia-announces-overhaul-of-hunting-system)).
5. **Os raids da Tibia são invasões com horário e aviso** (orcs, vespas, praga de ratos). Rendem
   itens raros e entram no bestiário. Os jogadores acompanham até por aplicativo, com alerta
   ([Raid, TibiaWiki](https://tibia.fandom.com/wiki/Raid)). Uma crítica de fã: quando é só
   "monstro aparece", fica chato; batedores que chamam reforço se não forem mortos a tempo
   tornam o evento mais interessante ([OTLand](https://otland.net/threads/raids.261653/)).
6. **O registro de coleção é dos sistemas mais queridos do Old School RuneScape.** Numa votação
   com ~45 mil votos, 95% pediram o total de itens únicos no topo e 97% pediram que a seção mude
   de cor quando completa
   ([OSRS Wiki, Poll 74](https://oldschool.runescape.wiki/w/Poll:Old_School_Content_Poll_74:_Collection_Log_%26_Game_Improvements)).
7. **Uma atividade calma faz falta.** Pesca e coleta são o "conforto" de muitos jogadores entre
   caçadas ([Massively OP](https://massivelyop.com/?p=292645),
   [NME sobre FFXIV](https://www.nme.com/features/gathering-and-crafting-why-taking-a-break-in-final-fantasy-14-is-a-delight-3240043)).
   Não achei dado de retenção, só relatos.
8. **Acessibilidade básica tem 4 pontos que mais geram reclamação:** remapear teclas, tamanho do
   texto, daltonismo e legendas. Nada essencial deve depender só de cor
   ([Game Accessibility Guidelines](https://gameaccessibilityguidelines.com/basic/)).
9. **A primeira sessão precisa de mistério e informação, além de diversão.** É um estudo da
   Microsoft Research ([CHI PLAY 2014](https://www.microsoft.com/en-us/research/?p=167075)).
   Também não se deve empurrar a loja cedo nem largar o jogador sem direção depois do tutorial
   ([Massively OP](https://massivelyop.com/2022/05/25/perfect-ten-10-great-ways-to-lose-new-players-from-your-mmo/)).
   O Strings já cuida dos dois primeiros (loja só depois do tutorial; cena de chegada).
10. **Bônus para quem chega atrasado ou volta ajudam o jogador casual,** mas, em excesso, viram
    remendo de progressão ruim
    ([Massively OP](https://massivelyop.com/2023/09/28/massively-overthinking-the-impact-of-jump-start-servers-in-mmos/)).

## Sugestões, em ordem

Esforço: P (até 1 rodada), M (2–3 rodadas), G (mais). Impacto no quanto o jogo segura e atrai jogadores.

| # | Sugestão | Por quê (fonte) | Como no Strings | Esforço | Impacto |
|---|---|---|---|---|---|
| 1 | **Invasões de mundo com aviso** | Raids da Tibia (5): motivo para olhar o mundo, momentos em grupo, itens raros | Serviço `world_events` no servidor: horário em `events.json`, aviso 10 min antes no jogo e no Discord (o webhook já existe). Primeiras três: praga de ratos no Greenwood (nível 1–10), matilha faminta, thornlings que brotam da fenda. Batedores que, se não forem mortos em 2 min, chamam a onda maior. Bestiário e bosstiário contam. Comando GM `/event start` (também atende a sugestão 9 da revisão) | M | Alto |
| 2 | **Tarefas "escolha 1 de 3"** | Winter Update 2025 da Tibia (4) | No Hunters' Lodge: 3 criaturas sorteadas na faixa de nível, 3 dificuldades (quantidade × recompensa), 1 troca grátis por dia. Peso maior para áreas pouco usadas, medido nas métricas (hoje 8 de 30 novatos vão às Bramble Hills sem querer) | M | Alto |
| 3 | **Modo streamer e código de criador** | Lives em português (2) | Opção que esconde login, host, e-mail, mensagens privadas e o nome da conta; aviso "ao vivo" opcional sobre o personagem. Na loja, "apoie um criador": o jogador digita o código ao comprar Carretéis e o criador ganha recompensas no jogo (cosmético, título); repartir receita em dinheiro fica para decisão do dono | P–M | Alto (aquisição) |
| 4 | **Registro de coleção** | OSRS (6): total no topo, seção muda de cor | Janela "Coleção" com abas Monstros, Chefes, Baús e Missões; cada item único que o jogador já teve; contagem "73/202"; seção dourada quando completa; conquistas a cada 25/50/100. Os dados já passam pelo loot e pelo baú | M | Médio-alto |
| 5 | **Modo leve** | No Brasil, leve vence (1) | Opção "Leve": 30 FPS, sem partículas ambientes nem luz suave, cosméticos dos outros desligados (já existe `fx/cosmetics`). Ligada de fábrica em aparelhos fracos. Medir FPS e bateria num Android barato (sugestão 10 da revisão) | P | Médio-alto |
| 6 | **Amigo traz amigo e bônus de volta** | Social (1), catch-up (10) | Código de convite na Ficha. Quando o convidado chega ao nível 20, os dois ganham um cosmético e 2 h de XP +50% caçando juntos. Para quem ficou 14+ dias fora: carta de boas-vindas, resumo do que mudou (whats_new) e 1 h de XP +50%. Sem venda de níveis | M | Médio-alto |
| 7 | **Pesca nos lagos** | Atividade calma (7) | Um ofício só: vara no NPC, clicar na água. Peixes comuns viram comida (cura e regeneração), peixes raros entram na Coleção (#4). Os lagos novos do Greenwood servem de primeiro ponto; depois o pântano e o gelo. Sem automação: o servidor sorteia, o cliente só pede | M–G | Médio |
| 8 | **Acessibilidade básica** | Os 4 pontos (8) | Paleta daltônica para raridade, ameaça e barras, com ícone além da cor; número nas barras de vida e mana sempre visível (opção); remapeamento completo na janela Teclas; contraste mínimo verificado pelo `test_art_contrast` também na UI | P–M | Médio |
| 9 | **"Vocês pediram, fizemos"** | Dev que responde rápido (3) | Em cada nota de atualização (whats_new e site), uma seção com os tickets atendidos, com o nome do personagem que sugeriu, se ele aceitar. Um roadmap público curto no site (agora / próximo / depois) | P | Médio |
| 10 | **Promessa pública da loja** | Loja sem poder (3) | Página "o que a loja nunca vai vender" (nível, XP, itens de combate, vantagem no PvP). Revisar o que o Premium dá hoje (espaço no depósito, arma de treino) para que nada pareça pay-to-win | P | Médio (confiança) |

### Ordem que eu seguiria

1. Os itens P de maior retorno, em uma rodada funcional: **#5 modo leve**, **#3 modo streamer**
   (sem o código de criador) e **#9**.
2. **#1 invasões**, porque também resolvem o "não há ferramenta de evento" da revisão e dão
   conteúdo para o Discord.
3. **#2 tarefas 1 de 3**, junto com as métricas de quais áreas estão vazias.
4. **#4 coleção**, depois **#6 amigo traz amigo**, antes do lançamento.
5. **#7 pesca** e **#8 acessibilidade** completa, depois do lançamento.

## Limites desta pesquisa

- Fontes de MMO indie são raras. Muitos achados vêm de notícia e fórum, não de dados de retenção.
  Onde a fonte é fraca, isso está dito no texto acima.
- Não abri o cliente oficial da Tibia nem fiz engenharia reversa de nada: só notícias e wikis.
- Não testei nada no jogo nesta rodada. Cada item, quando implementado, segue a regra de
  sempre: teste de unidade, cenário no cliente real e captura de tela.

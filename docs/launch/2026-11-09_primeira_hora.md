# Strings: a primeira hora do jogador novo (09/11/2026)

O que revisei: a criação do personagem, o tutorial (8 passos), a cidade, as primeiras missões e a caça
do nível 1 ao 10. Usei os dados (`resources/data`, `resources/maps`) e o código, e rodei o cliente de
verdade duas vezes com uma conta nova (servidor de teste, pasta `e2e_newcomer`, nada real foi tocado).
As capturas estão em `docs/launch/img/1109_*.png`.

**O que já está bom:** a chegada pelo Portal, o cartão do tutorial em português com setas no lugar
certo, o rastreador que mostra "Pergunte ao Arauto: ..." passo a passo, o boné de recruta que sempre
cai do boneco de palha (`tutorial_service.gd:99-114`), o crédito de abate dividido entre todos que
bateram no monstro (`combat_service.gd:363`), a tela de morte com a dica "carregue poções", a perda de
experiência leve (5%), o menu do novato que só mostra os botões úteis, e as missões que dão bastante
XP no começo (nível 2 vem só com as duas primeiras conversas).

**O que não consegui verificar:** a primeira morte e a caverna Mossy no cliente (uma conta nova não pode
usar comandos de GM, e o teste só chegou aos ratos de Greenwood: 3 ratos em ~75 s, 25% do nível 1).
O funil de níveis é de 21/10 (`build/metrics/2026-10-21_0029/report.md`), anterior à curva de XP do Tibia e a várias mudanças no tutorial: **coletar as métricas de novo** antes
de decidir com base nele. Lá, 30% dos novos não passaram do nível 2, e quem desistiu parou quase sempre
**na cidade, no nível 1** (5 de 13) — exatamente o trecho do tutorial.

## Lista ordenada (ganhos rápidos primeiro)

### 1. Ao lado da chegada há cinco bonecos que o novato não pode usar — P
- **O que acontece:** o personagem aparece em (16,24) e logo abaixo, em (13..21, 27), há cinco bonecos
  de treino offline (`resources/maps/town.json`, objetos `training_dummy`). O tutorial pede "Derrote um
  boneco de palha", mas esses ficam no pátio do portão leste (59,32), a uns 45 passos. Quem clica no
  boneco da praça recebe "Você precisa de um item de treino. Master Oren (treinador) os vende."
  Capturas: `img/1109_01_chegada_bonecos.png`, `img/1109_02_boneco_da_praca.png`. E o pátio fica do
  outro lado do muro da cidade: no teste, de dentro da cidade (55,24), clicar num boneco de palha a 7
  casas não levou o personagem até ele em 45 s (log: `could not kill straw_dummy`;
  `img/1109_08_bonecos_atras_do_muro.png`). Pode ser limite do caminho
  no clique; vale testar à mão no celular, onde se joga tocando, porque ali isso travaria o passo 4.
- **Por que dói:** é a primeira coisa clicável que o novato vê, e a resposta é um beco sem saída que
  fala de comprar coisas. Bate com o funil: quem desiste para na cidade, nível 1.
- **Como corrigir:** (a) enquanto o tutorial estiver nos passos "attack"/"loot", tocar num boneco de
  treino mostra "Este é para treino offline. Os bonecos de palha ficam no pátio, saindo pelo portão
  leste" e a bússola aponta o pátio; (b) melhor ainda, trocar de lugar: os bonecos offline perto do
  Mestre Oren (13,32) e os 3 bonecos de palha na praça, ao lado da chegada. Assim a primeira luta
  acontece em segundos.

### 2. "O Despertar" não se entrega sozinho depois das três perguntas — P
- **O que acontece:** depois das três perguntas, o rastreador mostra tudo 1/1, mas a missão continua
  ativa. É preciso clicar de novo em "Missões" na janela do Arauto e depois "Entregar". O cartão diz
  "entregue O Despertar em Missões", e a janela de Missões do menu não tem botão de entregar (ela só
  mostra "Return to The Herald"). Captura: `img/1109_03_arauto_tres_perguntas.png`; log do teste:
  `QUEST BUTTONS ["Quests","Hunting tasks","Completed","Open tracker","Tracking","Details"]`.
- **Por que dói:** é a primeira missão. O jogador fez tudo, nada acontece, e o texto aponta para a
  janela errada. E o tutorial não avança sem essa entrega: no teste, o personagem chegou ao pátio dos
  bonecos de palha ainda no passo 3/8 (`img/1109_06_patio_tutorial_preso_3de8.png`), então bater no
  boneco ali não conta. O personagem foi caçar ratos em Greenwood e o cartão continuou em 3/8.
- **Como corrigir:** quando a última conversa da missão é com quem a entrega, entregar na hora (ou
  mostrar um botão "Entregar O Despertar" logo abaixo da terceira resposta). No `onboarding.json`, passo
  "herald", apontar também para `wbtn:npc:Quests` e escrever "...depois clique em Missões e Entregar,
  aqui mesmo na janela do Arauto".

### 3. A missão do Orc Chief abre no nível 8 — P
- **O que acontece:** "Crown of Ash" (`quests.json`, `orc_chief`, `level_req: 8`) é dada pela Warden
  Elsa, no centro da cidade. O Orc Chief tem 4200 de vida e bate até 55 (`monsters.json:54-56`); os orcs
  da fortaleza têm 150 de vida e batem até 25. O próprio jogo só mostra o botão Chefes no nível 20
  (`game_hud.gd`, `MENU_UNLOCK`: `"bosstiary": 20`, "com a Fortaleza Orc").
- **Por que dói:** um nível 8 aceita, vai sozinho e morre várias vezes. Morte repetida no começo é uma
  das maiores causas de abandono.
- **Como corrigir:** subir `level_req` para 20 (como o resto da Fortaleza), ou ao menos mostrar
  "recomendado: nível 20, em grupo" na descrição.

### 4. Nomes de NPC em inglês no meio do português — P
- **O que acontece:** acima das cabeças aparecem "Guide Wren", "The Herald", "Master Oren", "Pell the
  Peddler", "Warden Elsa", enquanto a janela diz "O Arauto". Até o aviso do tutorial mistura: "Feito:
  Conheça a Guide Wren". Captura: `img/1109_05_nomes_em_ingles.png`.
- **Por que dói:** parece tradução pela metade bem nos primeiros 30 segundos; o tutorial manda falar
  com "o Arauto" e o mapa mostra "The Herald".
- O mesmo acontece com itens do baú diário ("Thread Knot", "Training Sword", "Loom Heart",
  `img/1109_07_bau_diario.png`) e com "Straw Dummy" na lista de batalha.
- **Como corrigir:** traduzir só o título e manter o nome (Guia Wren, O Arauto, Mestre Oren, Pell, o
  Mascate, Guardiã Elsa) no `pt_BR.json` e usar a tradução também na plaquinha do mapa.

### 5. O baú diário não aparece na primeira sessão — P
- **O que acontece:** a janela do baú só abre sozinha quando a mensagem "daily" chega no login, e nunca
  durante o tutorial (`game_hud.gd:1264-1268`). Quando o tutorial acaba, nada a reabre: só aparece o
  aviso "Novo no menu: ...". O dia 1 vale 500 de ouro (`daily.json`), mais de 3x o ouro inicial (150).
- **Por que dói:** é a recompensa que paga o primeiro equipamento e começa a sequência de 7 dias que
  traz o jogador de volta amanhã. Quem não acha o botão perde o motivo para voltar.
- **Como corrigir:** ao terminar (ou pular) o tutorial, se `can_claim`, abrir o baú (ou piscar o botão
  com "Seu primeiro baú está pronto"). E no "Você está pronto" do `onboarding.json` citar o baú.
  Detalhe: com o baú de hoje ainda fechado, a janela já diz "Sequência: 1 dia. Volte amanhã para o dia
  2." (`img/1109_07_bau_diario.png`), o que parece que já foi pego; trocar para "Abra o baú de hoje
  para começar a sequência".

### 6. Duas missões "principais" iguais ao mesmo tempo — P
- **O que acontece:** "First Threads" (história, nível 3: falar com Tamsin, matar 3 thornlings) e "Tracks
  That End" (`loose_threads_1`, principal, nível 2, Warden: falar com Tamsin, matar 6 thornlings) mandam
  ao mesmo NPC e ao mesmo monstro, cada uma com sua história (`quests.json`).
- **Por que dói:** contraria a regra do D-083 ("nunca mandar o novato para dois lados"); o rastreador
  fica com duas linhas parecidas e o jogador não sabe qual é "a" história.
- **Como corrigir:** fazer `loose_threads_1` exigir `first_threads` (e reduzir para "mais 3
  thornlings"), ou juntar as duas numa só.

### 7. Respawn travado e poucos monstros para a onda do lançamento — M
- **O que acontece:** um monstro não renasce se houver jogador a até 5 casas do centro do spawn
  (`config_combat.json:19`, `respawn_block_radius_tiles: 5`; `spawn_service.gd:52-58`), e os spawns de
  Greenwood têm raio 3-4. Greenwood tem só 11 ratos, 17 lobos e 7 thornlings (45 s). As primeiras
  missões pedem 6+8 ratos (+12 da diária), 3+6 thornlings e 4 feixes de espinho (40% de chance cada),
  e o pátio tem 3 bonecos.
- **Por que dói:** quem fica parado no acampamento de ratos esperando "não vem mais nada" — o novato não
  conhece a regra do Tibia. E no lançamento, com o reset, todos estarão no nível 1 no mesmo mapa: fila
  por monstro. O crédito dividido ajuda nas mortes, mas não nos itens de coleta.
- **Como corrigir:** nos spawns de Greenwood e do pátio, `block_radius` 0-1 (o pátio já usa 0);
  dobrar ratos e thornlings na semana do lançamento (ou criar um segundo acampamento de thornlings perto
  de Tamsin); deixar o feixe de espinho cair para cada um que bateu, como já acontece com o boné.

### 8. A janela de Missões fica ilegível em 1366x768 — P–M
- **O que acontece:** aberta pelo menu, ela entra na coluna da esquerda e só mostra as abas e "Escolha
  o que aparece no acompanhamento"; a lista de missões fica abaixo da dobra. Captura:
  `img/1109_04_janela_missoes_1366.png`.
- **Por que dói:** 1366x768 é a tela de muitos notebooks; a janela que o tutorial manda abrir não mostra
  a missão.
- **Como corrigir:** em telas baixas, abrir Missões como janela flutuante no centro (como as janelas de
  NPC) ou esconder a frase de ajuda e dar a altura toda para a lista.

### 9. O tutorial ocupa os primeiros minutos sem luta — M
- **O que acontece:** cena de chegada (~10 s no teste), andar, Wren, Arauto com três perguntas, voltar
  para entregar, e só então atravessar a cidade até o pátio. No teste, aos 50 s o personagem ainda
  estava no passo 3 de 8, sem nenhum combate.
- **Por que dói:** a mediana da primeira sessão era 8,6 min; quanto mais tarde vem a primeira luta e a
  primeira recompensa, mais gente sai antes de sentir o jogo.
- **Como corrigir:** com o item 1(b) (pátio na praça), o combate vem logo depois da Wren; o Arauto pode
  vir em seguida, já com o boné na cabeça. Medir de novo no funil depois.

### 10. Medir de novo antes de mexer em mais coisas — P
- **O que acontece:** o relatório de métricas mais novo é de 21/10, com 30 personagens; desde então
  mudaram a curva de XP, o menu do novato e o tutorial.
- **Por que dói:** sem números novos não dá para saber se os itens acima resolvem.
- **Como corrigir:** rodar `tools/collect_metrics.ps1` agora e de novo uma semana depois do lançamento;
  olhar "parou no nível 1, na cidade" e a duração da primeira sessão.

## Capturas
- `docs/launch/img/1109_01_chegada_bonecos.png`: a chegada, com os cinco bonecos de treino abaixo.
- `docs/launch/img/1109_02_boneco_da_praca.png`: o boneco da praça diz que precisa de item de treino.
- `docs/launch/img/1109_03_arauto_tres_perguntas.png`: três perguntas feitas, missão ainda ativa.
- `docs/launch/img/1109_04_janela_missoes_1366.png`: a janela de Missões em 1366x768.
- `docs/launch/img/1109_05_nomes_em_ingles.png`: "The Herald" no mapa, "O Arauto" na janela.
- `docs/launch/img/1109_06_patio_tutorial_preso_3de8.png`: no pátio dos bonecos, tutorial ainda em 3/8.
- `docs/launch/img/1109_07_bau_diario.png`: o baú do dia 1 fechado, já dizendo "Volte amanhã".
- `docs/launch/img/1109_08_bonecos_atras_do_muro.png`: os bonecos de palha do outro lado do muro.

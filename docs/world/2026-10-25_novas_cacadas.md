# Revisão dos mapas: caçadas novas, subterrâneas e em montanhas (25/10/2026)

Pedido do dono:
- as entradas de caverna e as paredes estão quadradas demais;
- as muralhas da cidade se confundem com o chão de dentro;
- o esgoto e todos os mapas têm só um andar;
- faltam cavernas maiores, com espaço de caça e rotação para times;
- faltam montanhas com áreas para caçar sozinho e em grupo.

Esta revisão olhou os 22 mapas (dados, conexões, monstros) e renderizou os que importam aqui.
Nada foi mudado no jogo: são propostas para você escolher.

Imagens, com os pontos numerados: `docs/world/img/01_cidade.png` … `06_sunscar.png`.

## 1. O que está como está hoje

| Mapa | Tipo | Tamanho | Monstros | Ligações |
|---|---|---|---|---|
| Hollowmere (cidade) | cidade | 64×44 | bonecos | Greenwood, Bramble, esgoto |
| Esgoto | caverna, **1 andar** | 44×26 | ratos, morcegos | cidade |
| Mossy Cave | caverna, **1 andar** | 64×44 | goblin, esqueleto, rato, morcego, stonejaw | Greenwood |
| Greenwood / Bramble / Frostfen / Sunscar / Mirefen / Rootwood / Blighted | superfície | 64×44 a 96×64 | do rato ao colosso | entre si |
| Ashen, Fortaleza Orc, Frayed, Criptas, Galerias, Santuário, Turfa | masmorras | 56×44 a 84×70 | esqueletos a sentinelas | por portal |

O que já existe e permite andares (não precisa mudar o motor):
- **Andares são mapas ligados por escada ou escada de mão.** O jogo já faz isso: a Fortaleza leva ao covil do chefe, as Grutas de Turfa às Profundezas e as Galerias às Criptas.
- **Tiles prontos para relevo:**
  - `stairs` (H) e `ladder` (L);
  - parede de caverna com face frontal (dá profundidade de penhasco);
  - rocha, pedregulho e rocha nevada.
- **Não existe nenhuma montanha** nem bioma de altitude: todo mapa de superfície é plano.

### Escada de força dos monstros (XP por monstro)

| Faixa | Monstros (XP) | Onde caçam hoje |
|---|---|---|
| T1 (5–28) | rato, morcego, sapo, lobo, thornling, goblin, besouro, rimewisp | Greenwood, Bramble, esgoto |
| T2 (39–70) | esqueleto 39, spawnling 45, stonejaw 50, bog lurker 60, sandcoil 60, ghoul 65, orc 70, fen spitter 70 | Mossy Cave, Ashen, Mirefen, Sunscar |
| T3 (90–165) | sporecap 90, orc guard/shaman 95, peat crawler 100, wisp 105, shambler 115, toad 125, brute 130, wraith 130, glacier brute 135, chanter 155, sentry 160, scorchback 165, spindle hound 165 | Fortaleza, Frostfen, Rootwood, masmorras do pântano |
| T4 (195–440) | brood keeper 195, loomstalker 210, revenant 210, sentinel 275, colosso 440 | Frayed Ruins, Santuário, Blighted |

**O que falta:**
- T2 tem poucas caçadas boas para grupo;
- T3 fica quase toda em masmorras fechadas;
- não há caçada "aberta" grande para grupo no fim do jogo.

## 2. Problemas visuais que você apontou

| Letra | Problema | Onde | Proposta | Esforço |
|---|---|---|---|---|
| A | Muralha da cidade no mesmo cinza do calçamento | `01_cidade.png` | Muralha com blocos maiores e mais escuros, rejunte fundo, base sombreada e coroa de ameias clara; calçamento interno num tom mais quente, bege, para separar | P (arte) |
| B | Cavernas com corredores retos e quinas em 90° | `03_caverna_musgo.png` | Reformar a Mossy Cave com o mesmo método do pântano: salões arredondados e corredores de 2–3 tiles que serpenteiam; peças de canto arredondado na parede de caverna | M |
| C | Entradas de masmorra/caverna como blocos quadrados no campo | `04_bramble.png` (Ashen), entrada da Mossy no Greenwood | "Boca" de caverna: afloramento de rocha arredondado de 5×4 em volta do portal, com o vão escuro no meio e pedras soltas na frente | P–M |
| D | Trilhas de terra de 1 tile com "dentes" em Bramble | `04_bramble.png` | Estrada de 2 tiles em rampa, como no Greenwood e no pântano | P |

## 3. Caçadas novas, numeradas como nas imagens

Cada uma usa monstros que já existem, salvo onde está dito.

**Como funciona uma rotação para times:**
- um anel de 5–7 salões ligados entre si, com o tempo de renascimento ajustado para que o grupo, ao fechar a volta, encontre o primeiro salão cheio de novo;
- os bolsões de caça solo ficam em becos laterais, fora do anel, para o solo não disputar com o grupo.

### Subterrâneas

**1. Galerias Velhas e Cisterna Afogada (abaixo do esgoto)**, `02_esgoto.png`
- **Acesso:** escada no canto leste do esgoto, em (38,18).
- **B2 — Galerias Velhas** (≈64×44):
  - túneis antigos de tijolo que viram rocha;
  - ratos, morcegos, goblins contrabandistas e uma ala de cripta com esqueletos;
  - faixa T1→T2, solo e dupla.
- **B3 — Cisterna Afogada** (≈56×44):
  - salão com água e passarelas;
  - bog lurkers e ghouls;
  - anel de 5 salões para grupo (T2).
- **Por quê:** dá ao esgoto o que você pediu (vários andares) e cria um caminho de nível sem sair da cidade.

**2. Profundezas Musgosas (abaixo da Mossy Cave)**, `03_caverna_musgo.png`
- **Acesso:** fenda no salão nordeste, em (55,8).
- **B2** (≈96×64):
  - caverna grande e arredondada;
  - stonejaws, esqueletos e ghouls;
  - anel de 6 salões em volta de um abismo central para times (T2);
  - 3 bolsões solo.
- **B3** (≈64×44):
  - hollow wraiths e glacier brutes de cristal (T3);
  - um salão final para grupo.
- **Por quê:** é a caverna "maior, com mais espaço" que você pediu, ligada à primeira caçada do jogo.

**3. Toca dos Goblins (leste de Bramble)**, `04_bramble.png`
- **Acesso:** uma boca de caverna numa elevação de rocha, em (88,38).
- **Dois andares** (≈64×44 cada):
  - goblins, besouros e thornlings no primeiro (T1);
  - no segundo, goblins em maior número e um mini-chefe goblin. É o único monstro novo, e opcional.
- **Caçada:** solo e dupla nos níveis 10–20.
- **Feito (A29, 28/10):** `goblin_warren` (Goblin Warren, 64×44, laço de 6 salões para solo e dupla: goblins, besouros, thornlings, gloomwings) e `goblin_warren_deep` (Warren Depths, 4 salões em volta do salão do chefe). Boca de caverna em Bramble (88,38). Monstro novo **Goblin Warchief** (elmo de osso com chifres, cutelo; abaixo de 70% de vida chama 2 goblins; volta em 10 min). Salões vestidos com braseiros, ossos, caixotes, barris e barricadas; estandartes no salão do chefe. Missões do Brannoc: The Goblin Warren (nv 10) e The Warchief (nv 14). Imagens: `img/a29_bramble_boca.png`, `img/a29_toca_chefe.png`.

**5. Gruta Rimefall (norte de Frostfen)**, `05_frostfen.png`
- **Acesso:** fenda de gelo na neve, em (50,8).
- **Dois andares** de gelo (≈80×56):
  - rimewisps e glacier brutes;
  - no segundo, um anel de salões para grupo e uma passagem secreta para a câmara do Wyrm (T3).
- **Feito (A28, 28/10):** `rimefall_grotto` (64×44, laço de salões pequenos para solo e dupla; boca de caverna em Frostfen (50,8)) e `rimefall_deep` (80×56, seis salões em volta de um lago negro, para grupo). Rocha fria própria (`ice_cave_wall`, `ice_cave_floor`). Como o Wyrm continua pausado (D-085), a passagem termina numa parede de gelo azul com placa. Missões da Corra: The Rimefall Grotto (nv 16) e The Black Lake (nv 24). Imagens: `img/a28_*.png`.

**7. Tocas de Areia (sob a Sunscar)**, `06_sunscar.png`
- **Acesso:** dentro de uma das mesas de rocha, em (17,15).
- **Dois andares:**
  - sandcoils e scorchbacks;
  - o segundo desce até uma ala superior das Frayed Ruins (T3→T4), para grupo.
- **Feito (A29, 28/10):** `sand_burrows` (Sand Burrows, 64×44, solo e dupla: sandcoils e scorchbacks) com boca de arenito no bloco de rocha oeste da Sunscar (10,16), e `frayed_approach` (Frayed Approach, 72×50): a metade leste é toca de areia, a oeste já é alvenaria das Frayed Ruins, com um desabamento no meio; anel de 6 salões para grupo (T3→T4) e escada que desce para as Frayed Ruins (com escada de volta lá em (7,3)). Rocha própria `sand_cave_*`, escura para o contraste dos dois monstros. Missões da Tamsin: The Sand Burrows (nv 22) e The Frayed Approach (nv 30). Imagens: `img/a29_sunscar_boca.png`, `img/a29_aproximacao.png`.

### Montanhas

**4. Serra Partida (montanha nova, saindo do noroeste de Bramble)**, `04_bramble.png`
- **Acesso:** trilha que sobe em zigue-zague a partir de (12,8).
- **Mapa novo** (≈96×64) em degraus de penhasco (parede de caverna com face), com rampas e escadas entre os patamares.
- **Patamares, de baixo para cima:**
  - **Encostas:** stonejaws e goblins em trilhas estreitas, solo (T2 baixo).
  - **Platô do posto orc:** orcs, arqueiros, guardas e xamãs. Anel de 6 acampamentos para times (T2→T3).
  - **Cume:** orc brutes e um pico com vista, para grupo.
- **Cavernas dentro da montanha:** ligam a Serra às Profundezas Musgosas (2). Assim montanha e subsolo formam uma rede só.
- **Feito (A27, 28/10):** mapa `split_ridge` (Split Ridge), com teleporte em Bramble (8,2) e missão The Split Ridge (Brannoc, nv 18). Os patamares usam tiles próprios (`cliff`, `ledge`, `scree`, `alpine`, `cliff_shadow`) em vez da parede de caverna. **Ainda falta:** a caverna interna ligando às Mossy Depths. Imagens: `img/a27_*.png`.

**6. Espinha do Wyrm (montanha nevada a nordeste de Frostfen)**, `05_frostfen.png`
- **Acesso:** subida em (64,6).
- **Patamares nevados:**
  - glacier brutes em grupo no platô;
  - rimewisps nas saliências estreitas, solo.
- **No topo:** um segundo acesso ao covil do Wyrm, dando ao chefe uma "jornada" de subida.
- **Feito (A28, 28/10):** `wyrm_spine` (80×56), feito pelo mesmo gerador da Split Ridge, com teleporte na borda leste de Frostfen (69,15). Tem pinheiral no sopé, encostas de neve com cascalho (rimewisps, solo), geleira de gelo (brutes e wraiths, grupo) e a crista. Usa tiles de neve próprios (`snow_cliff`, `snow_ledge`, `snow_scree`, `snow_shadow`). A "fenda que respira" no topo fica selada até o Wyrm voltar. Missão do Hesk: The Wyrm's Spine (nv 20).

**8. Mesas Altas (planalto da Sunscar)**, `06_sunscar.png`
- **Acesso:** escadas talhadas nas mesas a leste, em (54,10).
- **Platôs pequenos** para caça solo de scorchbacks e sandcoils (T3 baixo), com vista para o deserto.
- **Feito (A29, 28/10):** `high_mesas` (High Mesas, 80×56), pelo `mountain_layout.py`, que agora aceita vários maciços separados por nível: cinco mesas de arenito vermelho na areia, cada uma com uma escada talhada; a do meio tem um segundo patamar. Acesso por uma fenda na rocha do norte da Sunscar (53,2). Tiles `mesa_*` (penhasco, borda contínua por lado, trilha de arenito, degraus). Missão da Tamsin: The High Mesas (nv 25). Imagem: `img/a29_mesas_topo.png`.

## 4. Ordem que eu sugiro

| Ordem | O quê | Por quê | Esforço |
|---|---|---|---|
| 1 | A, C e D: muralha, bocas de caverna e trilhas de Bramble | São os problemas visíveis que você citou, e são rápidos | P |
| 2 | **2. Profundezas Musgosas** + B (refazer a Mossy Cave) | Caverna grande, com rotação de time, ligada ao começo do jogo; resolve "cavernas quadradas" junto | G |
| 3 | **1. Esgoto B2/B3** | Atende "o esgoto tem 1 andar" e cria caça perto da cidade | M |
| 4 | **4. Serra Partida** | A primeira montanha: solo nas encostas, grupo no platô | G |
| 5 | 5 + 6 (Frostfen), depois 3, 7 e 8 | Expandem as regiões que já existem | M cada |

**Para cada caçada nova:**
- um mapa feito por gerador, como o do pântano, com a checagem de alcance;
- spawns com o renascimento ajustado para a rotação;
- uma missão de entrada, as placas e o guia no wiki;
- capturas no cliente real e a revisão do crítico.

## 5. O que preciso de você

- Quais números fazer, e em que ordem (a sugestão é a tabela acima).
- Se aceita um monstro novo, o mini-chefe goblin (3), ou prefere só monstros que já existem.
- Para as montanhas: se o "andar de cima" pode ser um mapa separado ligado por escada, como já é com as masmorras. Essa é a forma recomendada, sem mudar o motor.

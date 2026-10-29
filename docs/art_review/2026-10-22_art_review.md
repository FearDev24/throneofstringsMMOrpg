# Revisão de direção de arte — 22/10/2026

Revisão do visual do jogo inteiro, feita como diretor de arte. **Só sugestões:** nenhum arquivo do jogo foi alterado (arte, mapa, dado ou código). Os únicos arquivos novos são este relatório e as imagens em `docs/art_review/img/`.

## Veredito curto

O jogo **já tem identidade**:

- **Paleta disciplinada.** Medi todos os PNGs: nenhum tile, objeto, monstro, NPC, item, efeito, mascote ou cosmético tem mais de 30% de cores fora da DB32 + tons de pele (`art_src/palette.json`).
- **Contorno escuro de 1 px** em todos os sprites.
- **Luz que dá clima nas masmorras.**
- **Peças-assinatura fortes:** o Grande Portal e a fonte da praça.
- **Logo com o fio dourado,** que conta a história do nome.

O que ainda denuncia "beta" não é o estilo, e sim quatro coisas que se repetem:

1. **Superfícies grandes e planas**, que acabam sendo o que mais aparece na tela:
   - os telhados da cidade, que parecem tapetes;
   - a grama do Greenwood, com 91% de uma cor só;
   - o pátio da Fortaleza, com lajes que parecem pedras soltas.
2. **Grade de 16 px visível**, apesar da regra 2 do Art Pass 3.1: a mesma marca se repete a cada tile no pátio da Fortaleza e nos telhados.
3. **Criaturas que somem no chão do próprio habitat:** sete casos abaixo do mínimo de 15 L da regra 1.
4. **Primeira impressão menos cuidada que o mundo:**
   - a key art do login é esticada em escala fracionada e mostra um chefe fechado;
   - o painel do login não usa a moldura de bronze;
   - a cena de chegada é desenhada com linhas vetoriais, não em pixel art.

Quase tudo se resolve nos geradores que já existem (`tools/art/*.py`), sem arte nova do zero.

## Como foi feita

- **Capturas do cliente real** (`%LOCALAPPDATA%\StringsE2E\out\`):
  - `e2e_launch/scene/cena_{cidade,floresta,pantano,fortaleza}.png`: mundo limpo, PC 1366×768;
  - `e2e_round5/hud/*` e `windows/*` (PC) e `e2e_round5_m/*` (celular 1600×720);
  - `e2e_round7/context/*`: NPC, loja e cartão de item;
  - `e2e_newbie/*` e `e2e_newbie_m3/*`: primeiro minuto;
  - `e2e_signs/*`: placas;
  - `e2e_ban/login_banido.png`: única captura da tela de login.
- **Zoom por recorte** (PIL, vizinho mais próximo) para ver pixel a pixel.
- **Medições nos assets:**
  - aderência à paleta (todos os PNGs);
  - luminância média de cada criatura, sem o contorno, contra o chão do seu habitat (regra 1 do Art Pass 3.1). Os habitats saem dos spawns em `resources/maps/*.json`;
  - proporção de cada tipo de chão por mapa;
  - cores de copa e grama.
- **Código lido** para confirmar a causa de cada problema:
  - `world_view.gd`: `Roof._draw` e `_light_texture`;
  - `game_client.gd`: `_show_backdrop`;
  - `game_hud.gd`: `MENU_ICONS`;
  - geradores `town_art.py`, `fort_ground_art.py`, `nature_art.py` e `key_art.py`.

Não refiz nada que já foi feito nas rodadas 1–14 do `POLISH_BACKLOG.md`, na auditoria de UI de 21/10 ou nas sugestões da revisão de lançamento.

## Ranking

**Esforço:** P = horas, M = um dia, G = vários dias. A tabela vem ordenada com os ganhos rápidos primeiro.

### Ganhos rápidos

| # | Área | Problema | Por que importa | Proposta concreta (arquivo / gerador) | Esforço | Impacto |
|---|---|---|---|---|---|---|
| 1 | Fortaleza Orc: pátio (`6` fort_floor) | As "lajes gastas" são blocos cinza-azulados com borda clara, sombra projetada e um tufo oliva embaixo: parecem pedras soltas, espalhadas como bolinhas. Os riscos (um "L", um tufo, um traço) ficam centrados em cada variante e se repetem a cada 16 px, contra a regra 2 do Art Pass 3.1. Provas: `cena_fortaleza.png`, `hud_fortaleza.png`, zoom em `img/01_fortaleza_lajes_zoom.png` | É a área mais nova e a imagem de vitrine da revisão de lançamento (`11_cena_fortaleza.png`). O piso é 90% da tela ali | `tools/art/fort_ground_art.py`, `yard()` e `flagstone()`:<br>• laje na rampa da terra (db_umber, db_brown, db_tan só no lábio), embutida: lábio de 1 px, sem sombra projetada, sem o tufo;<br>• lajes em uma variante só, em grupos de 2–3 (trilhas perto dos portões e do altar);<br>• marcas menores, fora do centro, em posições diferentes por variante.<br>Mockup 1 | P | Alto |
| 2 | Cidade: telhados (os 4 de Hollowmere) | O telhado é uma linha de cumeeira no topo e o mesmo tile repetido até o beiral: um "tapete" sem volume. O tile não tem variantes e o padrão da palha usa coordenadas locais, então o mesmo desenho volta a cada 16 px. São as maiores superfícies da cidade e também aparecem em `login_bg.png` e nas imagens do site | É a primeira tela de todo jogador (`novato_02_11s.png`). Volume e luz do topo-esquerda são a regra base do `ART_STANDARD.md` | `client/scripts/world/world_view.gd`, `Roof._draw`:<br>• telhado de quatro águas: cumeeira no meio da altura (não no topo);<br>• água norte um passo mais clara;<br>• água sul em 3 faixas que escurecem até o beiral;<br>• pontas triangulares: a da esquerda clara, a da direita escura (luz do topo-esquerda), com a junta em 1 px de arte.<br>`tools/art/town_art.py`, `roof()`: 4 variantes por estilo e padrão em coordenadas do mundo (palha em feixes desencontrados, telha deslocada por fileira). Mockup 2 | P–M | Alto |
| 3 | Login e lobby (key art) | 1) A `key_art.png` (960×540, 4 px por pixel de arte) é esticada 1,42× para cobrir 1366×768 (`STRETCH_KEEP_ASPECT_COVERED` em `game_client.gd` `_show_backdrop`): pixels de 5 e de 6 px misturados, contra a regra da escala inteira. 2) A cena mostra o Unspooler, chefe ainda fechado (o mesmo problema que a revisão de lançamento viu no vídeo). 3) Os heróis ficam atrás do painel. 4) O painel é um retângulo liso de borda cinza, não a moldura de bronze usada no resto do jogo. Prova: `e2e_ban/login_banido.png` | É literalmente a primeira imagem do jogo, e a mesma arte vai para o site (`site/img/key_art.jpg`) | `tools/art/key_art.py`:<br>• exportar também a cena de 240×135 em 1×;<br>• refazer a cena com um chefe aberto (Orc Chief ou Mire Matriarch);<br>• vocações no terço esquerdo e chefe no direito, centro calmo para o painel.<br>`game_client.gd`: desenhar o fundo com fator inteiro (o menor inteiro que cobre a tela, centralizado e cortado).<br>Painel do login (`client/scripts/ui/screens.gd`): `BronzeStyleBox`, como as janelas. (Os campos Servidor, Porta e Editor de mapas visíveis ao jogador ficam para o conselheiro de lançamento.) Mockup 3 | P | Alto |
| 4 | Luz em faixas (masmorras, Fortaleza, cavernas) | Cada tocha ou braseiro é um `PointLight2D` com uma textura radial de 128 px esticada por `texture_scale` fracionado. A borda das faixas sai suave e em pixel de tela (zoom do pátio: diagonal com degradê), e as luzes vizinhas se somam desenhando anéis sobrepostos, um efeito de "alvo de tiro" (`cena_fortaleza.png`, fileira de braseiros) | A luz é o diferencial do jogo (revisão de lançamento e auditoria de UI). Com borda de pixel de arte e sem anéis, fica "pixel art de verdade", como o resto | `world_view.gd`, `_light_texture()` e `_make_light()`:<br>• textura com 1 texel = 1 pixel de arte (raio em px de arte), filtro Nearest, escala inteira;<br>• somar todas as luzes numa camada (SubViewport de 640×360 ou `CanvasModulate` + luz em MIX) e quantizar em faixas uma vez só, depois da soma (shader de 5 degraus). As faixas das luzes vizinhas viram um contorno único | P–M | Alto |
| 5 | Leitura das criaturas no chão do habitat | Medido (luminância média do sprite sem contorno menos a do chão; a regra 1 pede pelo menos 15):<br>• `mire_toad` +10, `fen_spitter` +7, `bog_lurker` +9 no `marsh_grass` (e todos verdes sobre verde);<br>• `gloomwing` −3 no `cave_floor` e −8 no `sewer_floor`;<br>• `orc_shaman` +11 no `fort_floor` (pior com a penumbra);<br>• NPCs no `town_stone`: `huntmaster` +8 (Huntmaster Corra, cinza sobre pedra cinza em `cena_cidade.png`), `blacksmith` +11, `warden` 0 (só o roxo a salva).<br>Prova visual: lagarto no zoom do pântano | Bicho que some no chão pune o jogador (ataque surpresa) e faz a área parecer vazia | `tools/art/swamp_monster_art.py`:<br>• sapos e spitter com costas em ocre ou oliva quente e barriga clara (db_tan/db_moss), olhos db_yellow;<br>• bog_lurker com 1 passo a mais de valor.<br>`tools/art/monster_art.py`: gloomwing com asas db_purple e um brilho db_rose nos olhos.<br>NPCs (`tools/art/` do NPC, `shade_pass.py`): capa ou tabardo com uma cor saturada (Corra em db_teal, ferreiro com avental db_brown claro).<br>Depois, um teste unitário que mede a regra 1 para todo monstro e o chão do seu mapa | P | Alto |
| 6 | Greenwood: grama e copas | O tile `grass` tem 91% de uma cor só (#4b692f). As copas de `tree_oak_*` e `bush` têm 47% de db_green (#6abe30), dois passos mais claro que o chão, mais o lime. Resultado: um chão chapado com "adesivos" verde-limão (`cena_floresta.png`, `hud_floresta.png`) | É o primeiro campo de caça de todos (níveis 1–8) | `tools/art/ground_art.py`, família grass: manchas de db_darkolive e db_moss em 15–20% da área (blobs, como já se faz no swamp), menos pontinhos brancos.<br>`tools/art/nature_art.py`, `LEAF`: massa da copa em db_olive com db_green só na metade de cima e o lime só na borda do topo-esquerdo; sombra interna em db_darkolive | P | Médio-alto |
| 7 | Cena de chegada | Os arcos do redemoinho são linhas vetoriais suaves, finas e desenhadas em pixel de tela (`arrival_scene.gd`, `draw_arc`): `novato_01_5s.png` parece outro jogo | São os primeiros 10 segundos de todo novato | `client/scripts/ui/arrival_scene.gd`:<br>• desenhar num SubViewport de 640×360 com traço de 1 px de arte e filtro Nearest, escalado inteiro;<br>• cores do `GreatPortalFlow` (índigo e violeta da DB32);<br>• o fim da cena "vira" o portal que o jogador vê ao acordar | P | Médio |
| 8 | Ícones do menu lateral (PC) | `game_hud.gd` `MENU_ICONS` mistura fontes:<br>• **Grupo e Amigos** usam o mesmo `ui/menu_party`;<br>• Passe e Mascotes usam fichas de mascote (`pet_token_*`);<br>• Caça é um arco, Chefes é uma coroa de item, Ficha é o próprio boneco;<br>• tamanhos e contornos diferentes (`side.png` do zoom de `hud_fortaleza.png`) | São 21 botões sempre na tela. Um conjunto único de ícones dá cara de produto | `tools/art/menu_icons.py`: 21 glifos de 12 px no mesmo estilo (contorno, luz do topo-esquerdo, uma cor de destaque por grupo), um ícone novo para Amigos e outro para Passe. Os `slot_*.png` (silhuetas do equipamento, hoje em cinzas fora da paleta) entram no mesmo passe, em db_slate e db_stone | P–M | Médio |
| 9 | Runas na loja e na mochila | Todas as runas são a mesma lápide cinza com um símbolo de poucos pixels: Ember, Frost, Storm, Rock e Shock Burst ficam quase iguais em `npc_brom_loja.png` | Na loja e na barra de atalhos, o jogador escolhe pela cor antes de ler | `tools/art/rune_skill_art.py` / `item_art.py`: pedra tingida pelo elemento (rampa de 3 tons: fogo db_umber/db_orange, gelo db_navy/db_ice, energia db_purple/db_pink, terra db_olive/db_moss) e símbolo maior (8–9 px). A Blank Rune continua cinza | P | Médio |
| 10 | Cidade: composição | 1) O cinturão de árvores ao sul é uma fileira de clones alternando carvalho e pinheiro em linha reta (`cena_cidade.png`, base). 2) Os cinco manequins ficam em fila reta no meio da praça do portal (`novato_02_11s.png`) | Fileira perfeita de clones é o sinal clássico de "mapa gerado" | `tools/art/town_layout.py`:<br>• cinturão em 2–3 fileiras desencontradas, carvalhos (3 variantes) em grupos com pinheiros atrás, arbustos e fetos na borda;<br>• manequins em dois pares sobre um tablado de areia ou terra batida (o "campo de treino"), com uma estante de armas (`2`) ao lado | P | Médio |

### Melhorias médias

| # | Área | Problema | Por que importa | Proposta concreta (arquivo / gerador) | Esforço | Impacto |
|---|---|---|---|---|---|---|
| 11 | Greenwood: layout | O mapa tem 64% `.`, 15% árvores espalhadas em densidade uniforme e só 1% de estrada: uma estrada reta de 1 tile e árvores isoladas a distâncias iguais (`cena_floresta.png`). Contraria a regra do `TILE_KIT.md` ("formas planejadas, nunca manchas espalhadas") | É o mapa onde o novato passa os primeiros 30–60 minutos | `resources/maps/greenwood.json` (pelo escritor do editor, `tools/resave_maps.gd`):<br>• bosques de 6–15 árvores com copas sobrepostas, chão `,` e `e` embaixo, fetos `E` e tocos `U` na borda;<br>• clareiras com flores `f`;<br>• estrada de 2 tiles com curvas suaves, um lago redondo com juncos;<br>• os caminhos dos lobos e ratos passam entre os bosques | M–G | Alto |
| 12 | Pântano (Mirefen Verge) | 1) Caminhos de lama com degraus de 90° (a borda é orgânica, a forma do caminho não). 2) Bosque em grade: 4×3 árvores idênticas alinhadas (topo de `cena_pantano.png`). 3) Juncos parecem "código de barras" (hastes verticais iguais). 4) O `marsh_grass` tem pontinhos turquesa em "u" que viram ruído | O pântano é a expansão 3.0 inteira | `resources/maps/mirefen_verge.json`: caminhos em diagonal e curvas, bosques desalinhados.<br>`tools/art/swamp_art.py`: menos pontos turquesa no marsh_grass (manchas, não confete).<br>Juncos (`R`, `nature_art.py`): 2–3 variantes com hastes de alturas e inclinações diferentes, uma com flor de taboa | M | Médio |
| 13 | Fortaleza: topo de muralha × piso ritual | Medido: o topo de `fort_wall` (L 45) e o `fort_ritual` (L 48) quase não se distinguem. No canto superior direito de `cena_fortaleza.png` não dá para ver onde é chão andável e onde é muralha. A regra 1 pede o topo 1–2 passos mais escuro que o chão | Ler o chão é ler para onde ir | `fort_ground_art.py`, `wall_top()`: topo um passo mais escuro e mais frio (db_night/db_plum), ou piso ritual um passo mais claro com as runas em db_crimson. Contorno da borda do topo como nas outras muralhas | P–M | Médio |
| 14 | Efeito de subir de nível | `fx_levelup` é uma coluna amarela fina com cruzinhas "+" (as mesmas do `fx_heal`) | É o momento de recompensa mais frequente do jogo | `tools/art/anim_fx_art.py`: 8 quadros de 32×48, com fios dourados que sobem em espiral, dão um nó acima da cabeça e soltam faíscas. É o motivo do nome *Strings*. Manter a luz e os anéis que já existem (rodada 22) | M | Médio |
| 15 | Diálogo com NPC | A janela de conversa só tem o nome (`npc_brom.png`); o rosto de quem fala fica no mapa, pequeno | Um retrato liga a fala ao personagem e dá cara de RPG pronto | Na janela de diálogo: o quadro 0 do NPC em 3× numa moldura de bronze de 52 px ao lado do texto (é só reaproveitar o sprite, sem arte nova) | P | Médio-baixo |
| 16 | Barra de atalhos (PC) | Os ícones de 16 px ficam em 1× dentro de casas de 34 px (`hud_fortaleza.png`): parecem pequenos e escuros | São os botões mais usados no combate | Ícones em 2× (32 px) em casas de 38 px, ou 1× com uma placa de fundo na cor do elemento. As teclas já foram arrumadas na rodada 6 | M | Médio-baixo |

### A verificar (não consegui ver numa captura atual)

| # | Área | O que vi | Próximo passo |
|---|---|---|---|
| 17 | Cavernas (Mossy Cave, Ashen Dungeon, esgoto) | Só há capturas antigas (`docs/art_screens/terrain_v3/after_cave.png`, de antes do Art Pass 3.1): caverna cinza monocromática, topo e chão parecidos, pilares soltos de `r` (a regra 4 pede `O`). Medido hoje: `cave_wall` L 51 contra `cave_floor` L 86, que está dentro da regra | Capturar com o runner e conferir. Se ainda estiver monocromática: musgo db_moss e db_teal nas juntas da Mossy Cave e poças com reflexo |
| 18 | Bramble Hills, Sunscar, Frostfen | Sem captura atual | Mesma checagem de contraste e composição |

## Mockups (antes / depois)

As três imagens são edições em PIL da captura real. Mostram a direção, não a arte final.

1. **`img/01_fortaleza_lajes.png`** (+ `_zoom`): metade das lajes some; as que ficam são embutidas no tom da terra, sem sombra projetada nem tufo oliva. O pátio para de parecer "salpicado".
2. **`img/02_telhado_cumeeira.png`**: o mesmo telhado de palha com cumeeira no meio, água norte clara, água sul em três faixas e as pontas iluminadas pela esquerda. O tapete vira casa.
3. **`img/03_login_escala_inteira.png`** (+ `_zoom`):
   - a key art reconstruída em 240×135 e ampliada a 6× exatos (pixels todos iguais);
   - o painel com a moldura de bronze do jogo.
   O mockup também mostra o segundo problema: com a escala certa, os heróis ficam ainda mais escondidos atrás do painel. Por isso a proposta inclui reencenar a key art.

## Ordem sugerida

1. **Itens 1, 2, 3, 5 e 6:** cerca de 2 dias. Mudam as três imagens de vitrine (cidade, floresta, fortaleza) e a primeira tela.
2. **Item 4:** a luz. Pede um teste cuidadoso no celular, por desempenho.
3. **Itens 7 a 10:** polimento barato.
4. **Itens 11 e 12:** relayout do Greenwood e do pântano, com captura antes e depois pelo `scene_e2e.gd`.
5. **Itens 13 a 16**, e depois a verificação dos itens 17 e 18.

Depois de mexer nos geradores, rodar `tools/art/ambient_anim_art.py` (memória do Art Pass 3.1), `test_depth_rules` e recapturar com `tests/e2e/scene_e2e.gd`.

## O que não consegui verificar

- **Telas de escolha e criação de personagem:** nenhuma captura existe e o roteiro de auditoria não tem essa fase. Só vi o login, na captura de banimento.
- **Cavernas, esgoto, Bramble Hills, Sunscar e Frostfen no estado atual:** só capturas antigas, de antes do Art Pass 3.1. Não fiz capturas novas porque o `scene_e2e.gd` só visita 4 mapas fixos e eu não podia alterar testes.
- **Animação em movimento:** idle, andar, ambiente, água, tochas, magias, acertos, loot e subir de nível. Julguei pelos quadros dos PNGs (folhas de efeito) e por capturas paradas, não pelo tempo nem pela sensação.
- **Asas e mascotes no personagem:** a pasta `e2e_pets2` não existe em `StringsE2E\out`. As asas também aguardam decisão do dono.
- **Celular de verdade:** as capturas "mobile" são o cliente de PC no layout de celular.
- **Contraste sob a luz real de cada mapa:** a medição usa a arte crua, sem a penumbra das masmorras. Nas áreas escuras o contraste real é menor.

## Andamento (rodadas de arte A1–A26, 22/10, commits locais)

| Rodada | Item | O que mudou | Prova |
|---|---|---|---|
| A1 | 3, 5 | Fundo do login em escala inteira; monstros e NPCs com contraste (regra 1, teste) | `img/10_contraste_monstros.png` |
| A2–A3 | 1, 13 | Pátio da Fortaleza: terra calma, calçamento raro (`rare_variant`); topo da muralha mais escuro | `img/11_*`, `img/13_*` |
| A4 | 4 | Luz em pixel de arte, queda suave em 8 degraus, sem anéis | `img/14_luz_antes_depois.png` |
| A5, A7 | 5 | bog_lurker em lama (+40 L), separado do spitter | `img/15_lurker_spitter.png` |
| A6, A8 | 6, 10 | Carvalhos com volume; grama sem margaridas; árvores deslocadas por célula | `img/16_*`, `img/18_*` |
| A7, A10, A17 | 2 | Telhado de quatro águas em pixel de arte; palha mais forte | `img/17_*` |
| A9, A10 | 9 | Runas tingidas pelo elemento | `img/20_*` |
| A10 | 15 | Retrato do NPC no diálogo | `img/21_retrato_npc.png` |
| A11, A16 | 7 | Vórtice de chegada em pixel de arte, 3 braços, faixa atrás das falas | `img/22_*` |
| A12 | 10 | Pinheiro só sem árvore na frente; borda do bosque não cobre o portal | `img/18_cinturao_v2.png` |
| A13, A15 | 8 | Ícones próprios: Amigos, Passe, Ficha, Chefes, Batalha, Mascotes, Loja | `img/23_*` |
| A14 | 17 | Piso da Ashen Dungeon um passo mais escuro; criaturas no teste | `img/24_masmorra_piso.png` |
| A18–A19 | 12 | Marsh grass sem confete; juncos em touceira | `img/26_*`, `img/27_juncos.png` |
| A20 | 11 | Greenwood redesenhado (`tools/art/greenwood_layout.py`): 23 bosques com borda de fetos e folhas, clareiras floridas, grama escura em manchas, estrada de 2 tiles que sobe para o norte e desce até a caverna, lago com juncos e um laguinho a sudeste. Spawns, pontos de quest e saídas no mesmo lugar | `img/36_greenwood_antes_depois.png`, `img/37_greenwood_estrada_lago.png`, `img/38_greenwood_lago.png` (cliente real, `tests/e2e/greenwood_e2e.gd`) |
| A20b | 11 | Retoques do crítico: estrada em rampa (1 tile a cada 4 colunas), lagos ovais com margem de lama e juncos num canto, sem serapilheira nas bordas, frente dos bosques recuada, árvores e tocos no campo central. Aprovado pelo crítico | `img/39_greenwood_lago_v2.png`, `img/40_greenwood_estrada_v2.png` |
| A21 | 12, 18 | Regiões externas fotografadas pela primeira vez (`tests/e2e/regions_e2e.gd`, 22 capturas) e polidas por `tools/art/region_polish.py`: Bramble sem os rabiscos de areia, clareiras arredondadas, pedras e lajes soltas raleadas (aprovado); Frostfen com faixas onduladas, estrada em rampa e sem quadrados de grama na lama (aprovado); Mirefen e Sunscar só com cantos arredondados (o crítico pede rodadas próprias: estrada em rampa no pântano, mesas de rocha e cactos agrupados no deserto). Santuário (tile `S`) refeito como lajes de pedra com borda de grama e runa só em ~1/4 das lajes | `regions/antes_depois_*.png`, `img/41_santuario_lajes.png` |
| A22 | 12 | Mirefen redesenhado (`tools/art/mirefen_layout.py`, a partir do mapa do construtor): a malha de lama em 90° deu lugar a uma estrada principal de 2 tiles, da vila às ruínas, em rampas que se sobrepõem no degrau, com dois ramais (leste até a saída de Rootwood pelo pé da ponte, oeste até o portal nas rochas); as 7 poças viraram ovais com anel raso e juncos; pontes, ninhos, placas, NPC, saídas e pontos de missão intactos, alcance conferido. Aprovado pelo crítico após alargar as rampas | `regions/antes_depois_mirefen_v2.png` |
| A23 | 18 | Sunscar: rochas internas redesenhadas como mesas arredondadas (elipse de mesma área e centro), afloramentos presos à muralha arredondados sem tocar a muralha, cactos em grupos pequenos, pontinhos do campo de mato removidos. Família de areia (todos os mapas): ondinha de vento só em 2 de 7 variantes, uma única pedrinha numa variante rara (a variante antiga tinha duas na mesma coluna e desenhava tracejados, achado do crítico) | `regions/antes_depois_sunscar_v2.png` |
| A24 | dono | Muralha da cidade em calcário frio (massa violeta-acinzentada, juntas índigo, adarve um passo mais escuro que o calçamento); bocas de caverna como um objeto desenhado (`cave_mouth`, 80×64 sobre 5×3: blocos de rocha com luz própria, arco com brilho de portal) na Mossy Cave e na Ashen Dungeon, com chegada na frente do arco; estradas do Bramble com 2 tiles, curvas e passando pelas clareiras. Aprovado pelo crítico | `docs/world/img/a24_*.png` |
| A25 | dono | Cavernas em vários andares (`tools/art/cave_layout.py`): Mossy Cave redesenhada (túneis de 3 tiles sinuosos, escada para baixo com placa), **Mossy Depths** nova (96×64: 6 salões em anel em volta de um abismo para rotação de grupo, 3 bolsões solo) e **Crystal Hollow** nova (64×44: anel de 4 salões e um grande salão). Abismo com tiles próprios (borda iluminada com face de rocha, aro em degradê, fundo com cristais distantes); gelo como superfície sólida (azul com rachaduras, sem ondas), com contraste testado contra glacier brute e rimewisp. Missões da Corra: Below the Moss (nv 20) e The Crystal Hollow (nv 32). Aprovado pelo crítico | `docs/world/img/a25_*.png` |
| A26 | dono | Andares sob o esgoto (`cave_layout.py` com zonas de material, poça central e revestimento de 1 tile): **Old Galleries** (64×44: galerias de tijolo, ala de criptas, leste desabado em caverna; ratos, gloomwings, goblins contrabandistas e esqueletos, em laço para solo e dupla) e **Drowned Cistern** (72×50: anel de 5 salões de tijolo em volta de uma cisterna de água funda; bog lurkers, ghouls e esqueletos, para grupo). Escada e aviso no esgoto; missões do Brannoc: Smugglers Below (nv 10) e The Drowned Cistern (nv 22). Aprovado pelo crítico | `docs/world/img/a26_*.png` |
| A27 | dono | A primeira montanha, **Split Ridge** (96×64, `tools/art/mountain_layout.py`), saindo do noroeste das Bramble Hills: patamares em altura (sopé de grama e bosques; encostas de `scree` com stonejaws e goblins para solo; platô de prado seco `alpine` com um posto orc de 6 acampamentos em anel para grupo; dois cumes de neve com orc brutes). Tiles novos em `tools/art/cliff_art.py`: `cliff` (topo de rocha escuro e quente e frente com caneluras, 2 tiles onde o desnível olha para o sul), `ledge` (afloramentos onde olha para norte, leste ou oeste) e `cliff_shadow` ao pé dos penhascos. Trilha de 2 tiles que corta rampas; o gerador garante que só se sobe pelas rampas. Missão do Brannoc: The Split Ridge (nv 18). Crítico: "parece pasto com muretas" → chão por altitude, sombra e rocha que não lê como gelo | `docs/world/img/a27_*.png` |
| A28 | dono | Frostfen ganha três caçadas. **Rimefall Grotto** e **Rimefall Deep**: dois andares de gelo pelo `cave_layout.py`, rocha fria `ice_cave_*` (`tools/art/ice_cave_art.py`, recolor com pingentes) e manchas de gelo arredondadas; o segundo andar tem anel de 6 salões em volta de um lago negro e uma parede de gelo selada. **Wyrm's Spine**: o `mountain_layout.py` passou a funcionar por planos e ganhou tiles de neve (`snow_cliff`, `snow_ledge`, `snow_scree`, `snow_shadow`). O **gelo** compartilhado foi refeito: superfície steel cortada por uma rede de rachaduras fundas navy, que entram e saem de cada tile nos mesmos pontos e por isso se ligam de tile a tile. Pedidos do crítico: "gelo lê como água" e "patamares todos brancos". O steel puro falhava na regra 1 contra o glacier brute | `docs/world/img/a28_*.png` |
| A29 | dono | Últimas caçadas do plano. **Goblin Warren** (2 andares, `cave_layout.py` com objetos de acampamento encostados nas paredes) e o monstro novo **Goblin Warchief**. **Sand Burrows** e **Frayed Approach**: rocha `sand_cave_*` (recolor em `ice_cave_art.py`, chão escuro para que sandcoil e scorchback passem na regra 1), abismo com lábio de arenito (`sand_chasm_*`), metade oeste em alvenaria das ruínas. **High Mesas**: `mountain_layout.py` aceita listas de maciços; tiles `mesa_cliff`, `mesa_rim_n/e/w`, `mesa_path`, `mesa_steps`, `mesa_scree`, `mesa_shadow` (`cliff_art.py`, `desert_art.py`) e boca `sand_mouth`. Pedidos do crítico: o anel de seixos lia como cerca de curral (virou borda contínua com lábio e face), trilha oliva (virou arenito com degraus nas rampas), toca sem cara de goblin, lábio cinza no abismo, montes de areia que brilhavam (removidos) | `docs/world/img/a29_*.png` |

**Pendentes (revisor, 22/10):**
- rato com dorso quente (some no chão cinza da caverna e do esgoto);
- aranhas e fantasmas da masmorra um passo mais claros;
- musgo de verdade na Mossy Cave;
- ícones Caça e Magias;
- portal sul da cidade ainda sob a copa da fileira de trás;
- itens 14 (efeito de subir de nível), 16 e 18.

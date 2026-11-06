# Varredura gráfica do mundo — 06/11/2026

Pedido do dono: muito conteúdo das atualizações recentes nunca teve inspeção gráfica minuciosa.
Esta varredura cobre **todos os 38 mapas** do jogo, em duas frentes:

1. **Verificação automática** (`tools/art/visual_sweep.py`, relatório em `img/sweep_report.json`):
   arte faltando, contraste de cada monstro e NPC contra o chão onde ele realmente fica (as
   células andáveis dentro do raio do seu spawn, regra dos 15 L), células "comidas" pelas bordas
   (o defeito que a lava tinha), líquidos sem animação, animações de monstro incompletas.
2. **Cliente de verdade** (`tests/e2e/world_sweep_e2e.gd`, 105/0): a entrada e os principais
   pontos de caça de cada mapa, 105 vistas, olhadas uma a uma (pranchas `img/varredura_00..11.png`).

O que já estava bem: nenhuma arte faltando (o `void` preto e o `fort_prop` são intencionais),
nenhum líquido parado (água, pântano, poças tóxicas e lava animados), todos os 47 monstros com
os 7 quadros e a entrada de animação, todos com cadáver. Montanhas e vulcão: revisados hoje (D-121/D-122).

## Achados, do mais visível ao menos

Esforço: P = horas, M = 1–2 dias. Impacto no quanto o jogo parece acabado.

| # | Onde | Problema | Por que importa | Proposta | Esforço | Impacto |
|---|---|---|---|---|---|---|
| 1 | Split Ridge, Sunscar, ruínas, pântano, Crystal Hollow | **14 monstros/NPCs somem no chão**: Bruto Orc na terra (0,5), Orc, Xamã e Arqueiro no prado alpino e na terra (0,8–11), Stonejaw na terra (2,7), Fenwarden no piso de madeira (2,5), Rootbound na lama (4,3), Loomstalker no piso das ruínas (4,8), Scorchback na terra (6,3), Hollow Wraith no chão de caverna (8,0) | o jogador não vê o que vai atacar; a Split Ridge é a pior: o acampamento orc inteiro se mistura com o platô | ajustar a paleta de cada um (como fizemos com o Cão de Cinza) ou o tom do chão do habitat; incluir os 14 pares no `test_art_contrast` | P–M | **alto** |
| 2 | Cavernas naturais (Mossy, Crystal, Goblin Warren, Magma, Sand Burrows, Peat, Rimefall) | **a face das paredes é tijolo**, e toda caverna tem tochas de parede em fila | caverna natural lida como alvenaria construída; todas as cavernas parecem o mesmo prédio | uma face de **rocha natural** por família (fendas, estratos, sem juntas de tijolo); nas cavernas naturais, trocar as tochas por luz do lugar: cristais (gelo), fungos brilhantes (musgo, turfa), veios de lava (magma), lanternas só onde alguém mora (goblins) | M | **alto** |
| 3 | Sunscar Wastes | **bordas e afloramentos de rocha em blocos retangulares** de pedra cinza, cortes retos | o deserto parece montado com caixas; contrasta com as High Mesas, que já são arredondadas | redesenhar bordas e afloramentos com contorno irregular e a rocha de arenito das mesas (penhasco com face, sombra), no padrão `mountain_layout` | M | alto |
| 4 | Arenas de chefe (Orc Lair, Unspooler Lair, Wyrm Lair, Matriarch Lair) | **pisos enormes lisos e vazios** | a luta mais importante de cada região acontece no cenário mais pobre | vestir a arena sem tirar espaço de luta: rachaduras e marcas no chão, colunas/estalagmites nas bordas, entulho, estandartes, poças; um ponto focal atrás do chefe (trono, altar, ninho) | M | alto |
| 5 | Frostfen Reach | **transições neve/grama/lama em faixas retas** horizontais | cara de mapa feito à régua; é uma das primeiras regiões que o jogador cruza | divisas com ruído (como as bordas do pântano), manchas de transição (neve derretendo na grama, lama congelada) | P–M | médio |
| 6 | Frayed Approach, Sand Burrows | **parede e chão no mesmo vermelho-alaranjado** | a caverna vira uma mancha monocromática; difícil ler onde se anda | escurecer e esfriar a parede (umber/ameixa) e deixar o chão de areia mais claro; areia solta em manchas | P | médio |
| 7 | Orc Fortress, Matriarch Sanctum, Ashen Dungeon, covis | **grandes áreas pretas** (vazio) fora das paredes | um quarto da tela preto parece mapa inacabado | preencher o vazio com rocha/teto escuro com textura (o `wall_fill` das galerias), e só o limite real do mapa preto | P | médio |
| 8 | Ashen Dungeon, Hollowmere Sewers, Drowned Cistern | **massa roxa de topo de parede** domina a tela | o roxo do tijolo vira a cor principal do mapa | parede de tijolo só como revestimento de 1 quadrado, o resto rocha (regra A26 que as galerias já seguem) | P | médio |
| 9 | Magma Caverns e Depths | **manchas de rocha quente em retângulos** com textura pontilhada que lê como grade | o chão parece um mosaico; a lava já chama atenção suficiente | manchas menores e arredondadas, só perto da lava; uma variante de rocha quente mais calma | P | médio |
| 10 | Split Ridge (platô), Wyrm's Lair, Goblin Warren, Mirefen, Mossy Depths, Blighted Ruins | **22 células comidas pelas bordas**: pontinhos soltos de terra no prado alpino (14), gelo, poça tóxica, raso, chão de caverna | viram cruzinhas no chão, como a lava tinha | trocar cada célula isolada pelo chão vizinho ou por uma variante "chão exposto" do próprio tile; regra no gerador para nunca deixar célula isolada | P | baixo |
| 11 | Sunken Galleries, Drowned Crypts | **muito escuras e turvas**, a água rasa some no piso | difícil ler o caminho e os monstros | um pouco mais de luz ambiente, reflexo na água rasa, borda clara das poças | P | médio |
| 12 | Todos os mapas com grupos grandes | **nomes empilhados** sobre os monstros (Orc Guard, Rat, Sandcoil...) viram uma pilha ilegível | poluição visual em toda caçada de grupo | nome só do alvo e de quem está sob o mouse, ou nomes menores e com transparência em grupos | M | médio |

## Recomendação

Começar pelos **ganhos rápidos de maior impacto**: **1** (contraste dos 14), **7** (vazio preto),
**8** (massa roxa), **6** (cavernas vermelhas), **9** e **10**. Depois as rodadas de arte maiores:
**2** (rocha natural e luz própria nas cavernas), **4** (arenas de chefe), **3** (Sunscar) e **5** (Frostfen).
Por fim **11** e **12**.

Cada item, quando feito, ganha a sua verificação: os pares de contraste no teste, a regra de
célula isolada no `visual_sweep.py`, e a passada `world_sweep_e2e.gd` para o antes e depois.

# Atlas de Fios

## Direção

Isométrica 2:1; losangos de 64×32 px. Personagens em billboard diagonal.

**Tamanhos:** 64×32 px; célula de ator 40×48 px, guerreiro visível aproximadamente 30×39 px. O canvas inclui margem para armas.

**Paleta:** #202f3d, #344a4c, #597263, #84977a, #bdc49b, #dacba4, #816857, #594954, #963c4b, #e06859, #7d929c, #c6d5cd, #f1e4bd, #d9ae58, #62c8c0, #3e7f80.

**Contornos e luz:** Contorno seletivo em azul ardósia; sem borda preta contínua. Faces superiores claras e laterais direitas escuras. Fonte de luz no alto à esquerda; sombras duras projetadas à direita.

## Relação com Strings

O mundo aparece como placas reunidas em um atlas; caminhos e estrado seguem a trama diagonal. O mockup representa uma licença visual da borda leste de Hollowmere: portal, árvores e uma incisão de fios. Não estabelece localização canônica de monstros ou fendas.

## Adoção

Alto: reconstruir mapas e TileSet em grade isométrica, reposicionar colisões, converter clique e navegação entre coordenadas de tela e mundo. Ordenar atores e objetos pela base no eixo Y, recortar telhados e ocultadores. Redesenhar monstros e direções diagonais; preservar regras de servidor apenas se desacopladas da projeção. São estimativas qualitativas, sem auditoria do código ou dos mapas existentes.

## Prós e contras

**Prós:** Boa leitura espacial e arquitetura com volume; kit modular pequeno.

**Contras:** Telhados escondem jogadores; produção de paredes e cantos cresce.

## Autocrítica

O piso está deliberadamente vazio; falta uma prova com dezenas de jogadores. O portal frontal é um billboard sobre base isométrica, e merece um estudo diagonal completo antes da produção. As seis poses são estudos estáticos: caminhada de dois quadros e ataque sem antecipação/recuperação; não constituem animação final.

## Leitura MMO e mobile

Reservar áreas lisas para combate; mostrar nomes apenas de seleção/grupo, indicar alvo por cantos e manter armas fora do tronco. Antes de adotar, testar 30–50 atores, magias e oclusão. O rótulo “12 nearby” é interface ilustrativa, não uma simulação de carga. Barra inferior de mockup para PC; mobile precisa de layout próprio com alvos de toque maiores.

## Entregáveis e reprodução

`scene.png`: 640×360 nativo. `scene_3x.png`: 1920×1080 nearest neighbour. `hero_sheet.png`: seis células nativas de 40×48 em cima e suas ampliações exatas 6× abaixo, na ordem idle, walk A, walk B, attack, front, back.

Executar `python draw.py` nesta pasta (Pillow 12.3.0). O script é independente, escolhe a proposta pelo prefixo da pasta e só grava nela. Formas em coordenadas inteiras, pixels planos, fonte bitmap sem antialiasing; nenhum redimensionamento para baixo, filtro, blur ou ruído procedural.

## Duas rodadas de revisão visual

1. Inspeção das quatro cenas: copas confundiam-se com o terreno; corrigidos valores, massas e suavização indevida da fonte. Na isometria, removido o xadrez excessivo.
2. Inspeção das cenas e folha: botas invisíveis no fundo; corrigidas cores e separação dos passos, frente e costas. Adicionados detalhes controlados de costura/pedra e revisado o painel final.

Fontes: somente os três arquivos públicos de lore autorizados. Nenhum arquivo privado lido.

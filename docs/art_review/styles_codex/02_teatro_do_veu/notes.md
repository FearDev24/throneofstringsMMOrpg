# Teatro do Véu

## Direção

Diorama lateral de ângulo baixo, piso em faixas de profundidade e cenário vertical.

**Tamanhos:** Módulos de cenário de 32×32 px; atores em células 40×48 px, guerreiro aproximadamente 30×45 px. O canvas inclui margem para armas.

**Paleta:** #252c42, #41445c, #646179, #9290a0, #bfc1b0, #dfcfac, #8f705e, #5e4c5c, #8c374d, #d96362, #8095ae, #c7d6d9, #f7e4bc, #e7b45b, #73c3bd, #407e87.

**Contornos e luz:** Massas sem contorno global; silhuetas escuras e luz superior esquerda. Fundo de valor agrupado, sem textura aleatória. Fonte de luz no alto à esquerda; sombras duras projetadas à direita.

## Relação com Strings

O portal vira uma boca de cena; os fios suspensos funcionam como cordas de um teatro e o mundo como cenários costurados. O mockup representa uma licença visual da borda leste de Hollowmere: portal, árvores e uma incisão de fios. Não estabelece localização canônica de monstros ou fendas.

## Adoção

Muito alto: reconstruir mapas em faixas laterais, rever alcance, seleção, colisões, navegação, câmera e regras de profundidade sincronizadas. Não basta mudar a câmera. Monstros precisam de perfis novos; duas direções principais barateiam animação, mas encontros e visibilidade exigem redesenho. São estimativas qualitativas, sem auditoria do código ou dos mapas existentes.

## Prós e contras

**Prós:** Silhuetas altas, gestos claros e cenários feitos de módulos repetíveis.

**Contras:** Multidões se sobrepõem na mesma faixa; exploração perde liberdade visual.

## Autocrítica

A cena ainda só mostra quatro entidades; não comprova legibilidade em raid. As árvores são muito angulosas e a cena precisaria de camadas mais ricas. Frente e costas são referências de modelo, não direções principais desta câmera. As seis poses são estudos estáticos: caminhada de dois quadros e ataque sem antecipação/recuperação; não constituem animação final.

## Leitura MMO e mobile

Reservar áreas lisas para combate; mostrar nomes apenas de seleção/grupo, indicar alvo por cantos e manter armas fora do tronco. Antes de adotar, testar 30–50 atores, magias e oclusão. O rótulo “12 nearby” é interface ilustrativa, não uma simulação de carga. Barra inferior de mockup para PC; mobile precisa de layout próprio com alvos de toque maiores.

## Entregáveis e reprodução

`scene.png`: 640×360 nativo. `scene_3x.png`: 1920×1080 nearest neighbour. `hero_sheet.png`: seis células nativas de 40×48 em cima e suas ampliações exatas 6× abaixo, na ordem idle, walk A, walk B, attack, front, back.

Executar `python draw.py` nesta pasta (Pillow 12.3.0). O script é independente, escolhe a proposta pelo prefixo da pasta e só grava nela. Formas em coordenadas inteiras, pixels planos, fonte bitmap sem antialiasing; nenhum redimensionamento para baixo, filtro, blur ou ruído procedural.

## Duas rodadas de revisão visual

1. Inspeção das quatro cenas: copas confundiam-se com o terreno; corrigidos valores, massas e suavização indevida da fonte. Na isometria, removido o xadrez excessivo.
2. Inspeção das cenas e folha: botas invisíveis no fundo; corrigidas cores e separação dos passos, frente e costas. Adicionados detalhes controlados de costura/pedra e revisado o painel final.

Fontes: somente os três arquivos públicos de lore autorizados. Nenhum arquivo privado lido.

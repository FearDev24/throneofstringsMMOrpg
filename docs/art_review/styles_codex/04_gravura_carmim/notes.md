# Gravura Carmim

## Direção

Vista elevada ortogonal; fachadas frontais e volumes sugeridos por hachuras.

**Tamanhos:** Grade proposta de 32×32 px; células de ator 40×48 px, guerreiro aproximadamente 30×39 px. O canvas inclui margem para armas.

**Paleta:** #292c3b, #69735c, #c4b990, #e7d8ad, #957a60, #a7494f, #778e99.

**Contornos e luz:** Sete cores compartilhadas por todo o mockup. Tinta escura só em bordas estruturais; hachuras direcionais na sombra direita. Sem dithering ou ruído. Fonte de luz no alto à esquerda; sombras duras projetadas à direita.

## Relação com Strings

O mundo parece um registro impresso em tecido antigo; o carmim marca os viajantes e linhas cortadas revelam a trama. O mockup representa uma licença visual da borda leste de Hollowmere: portal, árvores e uma incisão de fios. Não estabelece localização canônica de monstros ou fendas.

## Adoção

Médio: conservar mapas lógicos; redesenhar tiles, monstros e efeitos para a paleta limitada. Revisar indicadores de equipe e raridade, usando formas além de cor. Sem necessidade de nova projeção; ajustar atlas, pivôs e contraste em cada bioma. São estimativas qualitativas, sem auditoria do código ou dos mapas existentes.

## Prós e contras

**Prós:** Paleta econômica, assinatura gráfica forte e boa separação entre personagem vermelho e ambiente claro.

**Contras:** Pouca liberdade cromática para classes e magias; efeitos podem competir com texto.

## Autocrítica

O elmo perde sensação metálica e o escudo perde parte do volume. A cena é mais estudo de linguagem do que ambiente final; hachuras em paredes grandes ainda precisam de um kit modular. As seis poses são estudos estáticos: caminhada de dois quadros e ataque sem antecipação/recuperação; não constituem animação final.

## Leitura MMO e mobile

Reservar áreas lisas para combate; mostrar nomes apenas de seleção/grupo, indicar alvo por cantos e manter armas fora do tronco. Antes de adotar, testar 30–50 atores, magias e oclusão. O rótulo “12 nearby” é interface ilustrativa, não uma simulação de carga. Barra inferior de mockup para PC; mobile precisa de layout próprio com alvos de toque maiores.

## Entregáveis e reprodução

`scene.png`: 640×360 nativo. `scene_3x.png`: 1920×1080 nearest neighbour. `hero_sheet.png`: seis células nativas de 40×48 em cima e suas ampliações exatas 6× abaixo, na ordem idle, walk A, walk B, attack, front, back.

Executar `python draw.py` nesta pasta (Pillow 12.3.0). O script é independente, escolhe a proposta pelo prefixo da pasta e só grava nela. Formas em coordenadas inteiras, pixels planos, fonte bitmap sem antialiasing; nenhum redimensionamento para baixo, filtro, blur ou ruído procedural.

## Duas rodadas de revisão visual

1. Inspeção das quatro cenas: copas confundiam-se com o terreno; corrigidos valores, massas e suavização indevida da fonte. Na isometria, removido o xadrez excessivo.
2. Inspeção das cenas e folha: botas invisíveis no fundo; corrigidas cores e separação dos passos, frente e costas. Adicionados detalhes controlados de costura/pedra e revisado o painel final.

Fontes: somente os três arquivos públicos de lore autorizados. Nenhum arquivo privado lido.

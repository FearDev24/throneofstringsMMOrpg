# Jardim Bordado

## Direção

Vista elevada ortogonal, com fachada frontal e vegetação achatada como aplicações de tecido.

**Tamanhos:** Grade proposta de 32×32 px; células de ator 40×48 px, guerreiro aproximadamente 30×39 px. O canvas inclui margem para armas.

**Paleta:** #243e46, #38564e, #5d795b, #8b9e6a, #b9b98b, #d6c8a1, #967050, #624d49, #a7464c, #e07560, #829c9b, #c5d1bf, #f4e5bc, #d4b15e, #74c8bc, #427e7d.

**Contornos e luz:** Sem contorno externo contínuo; separação por blocos de valor. Pontos diagonais desenhados individualmente, apenas em bordas e roupas. Fonte de luz no alto à esquerda; sombras duras projetadas à direita.

## Relação com Strings

A costura passa a ser material visual do mundo: caminhos com bainha, roupas bordadas e corte com fios transversais. A cosmologia permanece implícita. O mockup representa uma licença visual da borda leste de Hollowmere: portal, árvores e uma incisão de fios. Não estabelece localização canônica de monstros ou fendas.

## Adoção

Médio: manter topologia ortogonal e lógica de movimento; substituir tiles e atlas, ajustar origem dos sprites, colisões visuais e ordenação pela base. Refazer monstros com silhuetas limpas e padronizar os pontos. Importação nearest, sem mipmaps; testar escala inteira no mobile. São estimativas qualitativas, sem auditoria do código ou dos mapas existentes.

## Prós e contras

**Prós:** Identidade ligada ao tema, poucas cores por objeto e menor risco de migração.

**Contras:** Bordado demais vira ruído; ausência de contorno exige disciplina de contraste.

## Autocrítica

Ainda é um bordado discreto, não uma tapeçaria integral. As roupas usam a mesma base anatômica das outras propostas para facilitar comparação; uma produção definitiva merece gestos e volumes próprios. As seis poses são estudos estáticos: caminhada de dois quadros e ataque sem antecipação/recuperação; não constituem animação final.

## Leitura MMO e mobile

Reservar áreas lisas para combate; mostrar nomes apenas de seleção/grupo, indicar alvo por cantos e manter armas fora do tronco. Antes de adotar, testar 30–50 atores, magias e oclusão. O rótulo “12 nearby” é interface ilustrativa, não uma simulação de carga. Barra inferior de mockup para PC; mobile precisa de layout próprio com alvos de toque maiores.

## Entregáveis e reprodução

`scene.png`: 640×360 nativo. `scene_3x.png`: 1920×1080 nearest neighbour. `hero_sheet.png`: seis células nativas de 40×48 em cima e suas ampliações exatas 6× abaixo, na ordem idle, walk A, walk B, attack, front, back.

Executar `python draw.py` nesta pasta (Pillow 12.3.0). O script é independente, escolhe a proposta pelo prefixo da pasta e só grava nela. Formas em coordenadas inteiras, pixels planos, fonte bitmap sem antialiasing; nenhum redimensionamento para baixo, filtro, blur ou ruído procedural.

## Duas rodadas de revisão visual

1. Inspeção das quatro cenas: copas confundiam-se com o terreno; corrigidos valores, massas e suavização indevida da fonte. Na isometria, removido o xadrez excessivo.
2. Inspeção das cenas e folha: botas invisíveis no fundo; corrigidas cores e separação dos passos, frente e costas. Adicionados detalhes controlados de costura/pedra e revisado o painel final.

Fontes: somente os três arquivos públicos de lore autorizados. Nenhum arquivo privado lido.

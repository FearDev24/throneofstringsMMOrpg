# Legibilidade dos cosméticos espirituais

Todas as situações foram capturadas na cena isolada da Godot (`tools/cosmetic_fx_lab/lab.gd`),
no tamanho real do jogo (2x), sobre capturas reais com o HUD. Os GIFs e quadros estão em
`legibilidade/` e `configuracoes/`.

## Regras que valem em todas as cenas
- O efeito é uma camada de VFX própria. Ele não altera o sprite do corpo, a animação, o
  equipamento nem a colisão, e não recebe clique: é só `Sprite2D`, sem `Area2D`.
- **Ordem de camadas:**
  1. chão e preenchimento das telegrafias;
  2. **camada de cosméticos** (`back`/`main`);
  3. criaturas (jogadores, monstros, NPCs);
  4. bordas das telegrafias;
  5. barras de vida e nomes;
  6. HUD.

  Uma manifestação, portanto, nunca cobre um monstro, outro jogador, uma borda de perigo ou a
  interface. Só a pequena camada `front` das auras passa sobre o próprio corpo.
- **Recuo de segurança, sempre ativo:**
  - um efeito sobre uma casa telegrafada cai para 30%;
  - uma manifestação ou asa periódica sobre um monstro hostil cai para 60%.

## Situações
| Cena | Resultado | Observação |
|---|---|---|
| 1 Solo (cidade) | Lê bem | As Asas do Arauto emolduram o personagem sem cobrir cabeça nem barra de vida. |
| 2 Contra monstros | Lê bem; os monstros ficam sempre na frente | O Avatar Carmesim surge atrás dos monstros e cai para 60%. Achado corrigido: em vermelho-escuro ele sumia no chão de terra, então ganhou uma borda alaranjada "em brasa" que lê no chão escuro e no marrom. |
| 3 Grupo de 5 | Lê bem | As auras (coroa, chamas, fios) são discretas. A Sentinela e o Lobo ficam atrás do grupo. |
| 4 Muitos jogadores com cosméticos | Legível, mas carregado quando várias manifestações coincidem | Por isso as fases são defasadas por jogador e existem as configurações abaixo. |
| 5 Arena de chefe | Com a regra, as casas telegrafadas e as bordas ficam limpas | Na captura "SEM a regra", as Asas do Abismo e o Avatar escondem parte da área de perigo: é exatamente o que o recuo evita. |
| 6 Cena clara × escura | As asas brancas e as chamas azuis leem nas duas | A Coroa Espectral é a mais discreta (de propósito, é um halo). No esgoto escuro, os efeitos claros ganham destaque, sem esconder ratos e morcegos (que ficam na frente). |

## Configurações propostas para o jogador
| Opção | O que faz |
|---|---|
| Mostrar todos (padrão) | Tudo |
| Reduzir efeitos dos outros | Efeitos dos outros a 45% e com partículas reduzidas |
| Apenas os meus | Esconde os efeitos dos outros |
| Ocultar manifestações grandes | Esconde manifestações e asas periódicas dos outros; as auras ficam |
| Reduzir partículas | Remove os pixels fracos (rastros, brasas, poeira) de todas as folhas |

## Recomendações
- **Loot no chão:** se for integrado, o loot deve ficar acima da camada de cosméticos (como as
  criaturas). No lab ele não aparece porque o protótipo não tem loot.
- **Cidades cheias:** sugerimos ativar "Reduzir efeitos dos outros" automaticamente quando
  houver mais de cerca de 12 jogadores na tela, e limitar a 4 o número de manifestações
  simultâneas na tela (as demais esperam o próximo ciclo).
- **Batalha:** durante o *battle lock* (combate), as manifestações dos outros jogadores podem
  ficar suspensas. As do próprio jogador continuam, com o recuo de segurança.

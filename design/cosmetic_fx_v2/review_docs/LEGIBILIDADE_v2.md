# Legibilidade — Cosmetic FX 2.0

Capturado na cena isolada da Godot, em escala 2× exata, sobre capturas reais do jogo com HUD.
**O laboratório não equivale à integração em produção.**

## Garantias mantidas
- Sem colisão, sem mudança de hitbox, sem bônus de poder. Os efeitos são `Sprite2D` sem
  `Area2D` e sem input, então o clique passa por eles.
- Ordem de camadas:
  1. chão e preenchimento das telegrafias;
  2. **cosméticos**;
  3. criaturas e jogadores;
  4. bordas das telegrafias;
  5. barras e nomes;
  6. HUD.

  Assim, os monstros, as bordas de perigo e as barras sempre ficam por cima das manifestações.
- Recuo de segurança:
  - 30% sobre uma casa telegrafada;
  - 60% para uma manifestação grande sobre um monstro hostil.
- Opções de exibição: mostrar todos, reduzir os dos outros, apenas os meus, ocultar
  manifestações grandes e reduzir partículas.
- **Novo: limite de manifestações simultâneas.**
  - Quando as vagas estão cheias, uma manifestação que ia começar **espera** (tenta de novo a
    cada meio segundo). Ela não corta outra no meio.
  - A do próprio jogador sempre toca.

## O caso mais intenso (pedido)
| Cena | O que se vê | Avaliação |
|---|---|---|
| Grupo de 5, cinco manifestações grandes ao mesmo tempo, sem limite | Avatar, Guardião, Sentinela, Espírito e Lobo juntos | Os monstros continuam por cima e com barra visível, mas a cena fica **carregada demais**. |
| Mesmo grupo, limite de 2 | Só a do jogador e mais uma; as outras esperam a vez | **Recomendado**: o grupo continua vistoso e legível. |
| Chefe + cinco manifestações, regra ligada | As figuras sobre a área telegrafada e sobre o chefe caem para 30–60% | As casas de perigo e as bordas ficam limpas. |
| Chefe + cinco manifestações, SEM a regra | O Avatar e o Guardião cobrem o chefe e parte da área de perigo | É exatamente o que a regra evita. |
| Chefe + regra + limite de 2 | A cena mais limpa | **Recomendado** em arenas de chefe. |

## Outras cenas
| Cena | Avaliação |
|---|---|
| Solo | As Asas do Arauto, agora articuladas, emolduram o personagem acima dos ombros. |
| Contra monstros | O Avatar surge atrás e recua para 60% sobre os monstros, que continuam inteiros na frente. |
| Grupo de 5 (normal) | As auras ficam discretas e a Sentinela fica atrás do grupo. |
| Multidão na cidade | Com 10 efeitos, ficou carregado; com limite de 3, aceitável. |
| Cena clara × escura | Os vermelhos, dourados e azul-gelo leem nas duas. A borda escura e o brilho externo de 1 px ajudam no chão claro; o brilho ajuda no escuro. |

## Tamanho
- As manifestações grandes ficaram com 80×100 a 96×104 px, isto é, cerca de 5 a 6 tiles de
  altura acima do personagem.
- Só os efeitos de presença cresceram. As auras (Coroa, Chamas, Tecelagem) continuam pequenas.
- Os intervalos foram ampliados para 10 a 12 s, para que o momento continue raro.

## Recomendações para a integração
1. **Limite de manifestações simultâneas:**
   - padrão de 3 na tela;
   - 2 em grupo, em combate e em arena de chefe.
2. Durante o *battle lock*, as manifestações dos outros jogadores podem ser suspensas.
3. No celular, usar "Reduzir efeitos dos outros" por padrão.
4. O loot deve ficar acima da camada de cosméticos.
5. Testar no cliente real, com rede, antes de qualquer liberação.

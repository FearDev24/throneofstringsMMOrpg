# Arquitetura e performance — Cosmetic FX 2.0

**Proposta.** Nada disto está no jogo.

## O que mudou na produção da arte
- **Renderizador de "marionete" em pixel art** (`tools/art/cosmetic_fx_v2.py`, classe `Puppet`).
  - As manifestações grandes são montadas por partes: elipses, membros afunilados, cadeias
    curvas (chifres, raízes, caudas) e polígonos.
  - O sombreamento usa 4 tons DB32, com luz do alto à esquerda.
  - Há contorno interno onde uma parte passa na frente de outra, contorno externo escuro de 1 px
    e brilho externo de 1 px.
- **Cada quadro é redesenhado a partir das articulações.**
  - Ombro, cotovelo e pulso usam ângulos; o cavaleiro usa IK de dois ossos.
  - Por isso os quadros intermediários continuam nítidos: nada de reamostrar pixels.
- **As sete etapas** em cada manifestação: preparação, energia, materialização, antecipação,
  ação, permanência e dissolução. As fases ficam registradas no manifesto.
- **Asas:**
  - ossos articulados (úmero, antebraço, mão);
  - penas primárias e secundárias com atraso de movimento;
  - subida lenta e descida rápida;
  - saída de recolhimento;
  - vista lateral com duas asas em escorço.
  - Nas Asas do Abismo, a membrana é recortada entre os dedos e ondula.
- **A 1ª rodada fica preservada** em `design/cosmetic_fx/`. A 2ª rodada fica em
  `design/cosmetic_fx_v2/`, com o mesmo formato. Coroa Espectral e Chamas da Alma foram copiadas
  sem alteração.

## O laboratório
- `--fx=` escolhe a rodada, e a escala é 2× exata.
  - Antes, o lab herdava o modo "fractional" do projeto e escalava 2,133×. Isso foi corrigido, e
    as duas rodadas foram recapturadas.
- Ganhou:
  - o limite de manifestações simultâneas (`max_large`);
  - a saída das asas contínuas;
  - enquadramento proporcional ao efeito, com zoom só inteiro;
  - as cenas intensas.

## Integração proposta (inalterada, só após aprovação)
- **Servidor:**
  - `cosmetics.json`;
  - lista de desbloqueios na conta;
  - um campo `cfx` validado no snapshot.
- **Cliente:**
  - nó `CosmeticFx` no `EntityView`, com `cosmetic_layer` abaixo das entidades;
  - fase local defasada pelo id;
  - limite de simultâneas;
  - opções em `ui_prefs`.
- **Não muda:**
  - outfits (D-091), dye, animação do corpo, colisão, clique, combate, saves.

## Performance (RTX 2060 SUPER, `gl_compatibility`, vsync desligado)
| Personagens com efeito | fps | ms/quadro | Script | Draw calls |
|---|---|---|---|---|
| 50 | 987 | 1,01 | 0,37 ms | 87 |
| 400 | 159 | 6,29 | 3,05 ms | 702 |

A tabela completa está em `perf.json`.

- O custo por personagem não mudou em relação à 1ª rodada: os quadros são maiores, mas
  continua sendo um sprite por camada.
- **Memória das folhas da 2ª rodada:** 9,5 MB em RGBA8, contando as duas alternativas; uma
  escolha final por efeito fica em cerca de 7 MB. As maiores são as manifestações de 80×100 a
  96×104, com 36 a 38 quadros: de 1,2 a 1,4 MB cada.
- **Recomendações:**
  - um atlas por efeito, carregado só quando alguém na tela usa aquele cosmético;
  - descarregar o atlas quando ninguém mais usa.

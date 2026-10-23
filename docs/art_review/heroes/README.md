# Rodada H1 — heróis mais profissionais (23/10/2026)

Só propostas: nenhum sprite do jogo mudou. Comparador: `tools/art/hero_style_lab.py`.

- `01_todos_os_herois_6x.png`: os 27 sprites atuais (4 vocações, 5 trajes, 3 vistas, 8 poses).
- `02_heroi_no_jogo_4x.png`: o herói atual numa captura real.
- `03_estilos_lado_a_lado.png`: A0 atual, A1 16×16 refinado, B 24×24, C 32×32 (guerreiro e mago, 6 quadros).
- `04_estilos_no_jogo.png`: cada estilo em escala real (2×) numa captura, com rato, orc e o Bram atual.
- `proposals/<estilo>/*.json`: as fontes de cada proposta.

## Parecer do crítico

1. **B (24×24): recomendado.** Lê melhor em 2×, fica maior que o rato e ~1,4× o orc, com o melhor golpe do guerreiro.
   - Antes de virar padrão:
     - mago de costas sem barba;
     - magia do mago como a do C (faíscas na ponta), não um arco;
     - braço do guerreiro relaxado e respiração de 1 px;
     - ombro e cintura nas vistas de frente e de costas;
     - andar em 4 quadros;
     - ~12 cores por sprite;
     - contorno escuro completo por fora;
     - nome e barra de vida ancorados na altura do sprite.
2. **C (32×32):** o mais detalhado, mas tem o dobro do orc e exigiria refazer o mundo.
3. **A1 (16×16 refinado):** custo baixo, mas continua do tamanho do rato e some na grama.

**Se o B for escolhido:**
- orc, goblin, esqueleto, os outros humanoides e os 14 NPCs vão para 24;
- a fauna fica em 16;
- o lançamento sai num update só, em 2 etapas:
  1. vocações e NPCs da cidade;
  2. trajes, humanoides, asas e cosméticos.

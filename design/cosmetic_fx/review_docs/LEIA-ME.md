# STRINGS — Cosméticos Espirituais (pacote de revisão)

Abra **index.html** (catálogo com todos os GIFs).

- `conceitos/<efeito>/`:
  - `sheet_*.png`: spritesheets;
  - `quadros_*.png`: quadro a quadro com as fases;
  - `*_x2.gif`: tamanho real, frente / lado / lado / costas;
  - `*_x4.gif`: ampliado;
  - `*_walk.gif`: andando e virando;
  - `*_compare.gif`: sem efeito / 100% / 60% / 30% / partículas reduzidas.
- `previews_mapa/`: cada efeito no mapa da sua região (tamanho real e ampliado).
- `comparacao_de_tamanhos.png`: os 10 efeitos ao lado do corpo 16×16.
- `legibilidade/`: solo, monstros, grupo de 5, multidão, arena de chefe (com e sem a regra de
  segurança), cena clara e escura.
- `configuracoes/`: as cinco opções de exibição propostas.
- `relatorios/`:
  - `LEGIBILIDADE.md`;
  - `ARQUITETURA_E_PERFORMANCE.md`;
  - `COSMETIC_FX.md` (técnico);
  - `perf.json`;
  - `manifest.json`.

Todas as animações foram capturadas da Godot (cena isolada `tools/cosmetic_fx_lab/lab.gd`).
Nada foi integrado ao jogo.

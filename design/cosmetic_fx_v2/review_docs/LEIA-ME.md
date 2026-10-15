# STRINGS — Cosmetic FX 2.0 (segunda revisão)

Abra o **index.html**: é o catálogo com todos os GIFs.

| Pasta | Conteúdo |
|---|---|
| `alternativas/` | Avatar Carmesim e Guardião das Cordas: a 1ª rodada lado a lado com as propostas A e B, em tamanho real e ampliado, e os quadros-chave das sete etapas. |
| `conceitos/<efeito>/` | Versões refinadas e alternativas: veja os arquivos de cada efeito na tabela abaixo. |
| `antes_depois/` | 1ª rodada × 2ª rodada, em GIF e em imagem. |
| `modelos_anteriores/` | A 1ª rodada intacta: folhas, GIF e quadros. |
| `previews_mapa/` | Cada efeito no mapa da sua região, em tamanho real e ampliado. |
| `comparacao_de_tamanhos.png` | Os efeitos ao lado do corpo 16×16. |
| `legibilidade/` | Solo, monstros, grupo de 5 (normal e intenso), multidão, arena de chefe (normal e intensa, com e sem a regra de segurança e com limite), e cena clara e escura. |
| `configuracoes/` | As cinco opções de exibição, mais o limite de manifestações simultâneas. |
| `relatorios/` | `LEGIBILIDADE_v2.md`, `ARQUITETURA_E_PERFORMANCE_v2.md`, `COSMETIC_FX.md`, `perf.json` e os dois manifestos. |

Arquivos de cada efeito em `conceitos/<efeito>/`:

| Arquivo | O que é |
|---|---|
| `sheet_*.png` | Spritesheets |
| `quadros_individuais/` | Cada quadro em PNG transparente |
| `quadros_*.png` | Quadro a quadro com as fases |
| `*_x2.gif` | Tamanho real, nas 4 direções |
| `*_x4.gif` | Ampliado |
| `*_walk.gif` | Andando com o efeito ativo |
| `*_compare.gif` | Sem efeito, 100%, 60%, 30% e partículas reduzidas |

Todas as animações foram capturadas da Godot (cena isolada `tools/cosmetic_fx_lab/lab.gd`, em escala 2× exata). Nada foi integrado ao jogo, e o laboratório não equivale à integração em produção.

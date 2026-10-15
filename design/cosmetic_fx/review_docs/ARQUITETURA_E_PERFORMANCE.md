# Arquitetura técnica e performance — cosméticos espirituais

**Proposta.** Nada disto está no jogo. Versão técnica em inglês: `COSMETIC_FX.md`.

## Pipeline
1. **Arte:** `tools/art/cosmetic_fx_lab.py`
   - desenha os 10 efeitos em DB32, por código (grades de pixels e formas procedurais);
   - gera `design/cosmetic_fx/sheets/*.png` (uma tira horizontal por camada) e `manifest.json`.
2. **Teste:** `tools/cosmetic_fx_lab/lab.gd`
   - cena isolada da Godot 4.7.1 que carrega as folhas em tempo de execução, aplica as regras e
     captura cada quadro;
   - usa os outfits reais da segunda rodada e capturas reais do jogo.
3. **Pacote:** `tools/art/cosmetic_fx_review.py` gera os GIFs, as pranchas, o catálogo e estes
   relatórios.

## Formato de dados (por efeito)
- `w`, `h`: tamanho do quadro (de 32×32 a 64×56; o corpo continua 16×16).
- `anchor`: os pés do personagem.
- `frames`, `frame_ms`.
- `layers`: `back` + `front` (auras) ou `main` (asas e manifestações).
- `phases`: `enter` / `loop`, ou `enter` / `action` / `hold` / `exit`.
- `interval_s`: só nos periódicos (7 a 11 s, configurável).
- `facing`: `same`, `mirror` ou `wings`.
  - Nas asas, a folha frontal vai atrás do corpo; de costas, vai na frente; de lado, usa a
    folha `_side` (espelhada para a esquerda).

## Integração proposta (só após aprovação)
- **Servidor:**
  - `resources/data/cosmetics.json` (id, nome, como se obtém);
  - lista de cosméticos desbloqueados no save da conta;
  - um campo validado no snapshot da entidade (`cfx`: id ou vazio), conferindo que o jogador
    possui o cosmético.
  - O servidor não envia quadros nem fases.
- **Cliente:**
  - `EntityView` cria um nó `CosmeticFx` quando `cfx` existe;
  - o sprite `back`/`main` fica num nó `cosmetic_layer` do `WorldView`, abaixo da camada de
    entidades;
  - o sprite `front` é filho do personagem;
  - a fase é local, defasada pelo id da entidade (uma multidão não dispara junta);
  - as configurações ficam em `ui_prefs` (janela de Opções).
- **Não muda:**
  - outfits (continuam inteiros, D-091), dye, animação do corpo, colisão, clique, combate,
    saves existentes.

## Performance medida no lab
- **Máquina:** NVIDIA GeForce RTX 2060 SUPER, renderer `gl_compatibility` (o mesmo do jogo),
  vsync desligado.
- **Cena:** cena real da cidade, com personagens parados, cada um com um dos 10 efeitos
  em fases aleatórias, por 3 s.

| Personagens com efeito | fps | ms/quadro | Atualização (script) | Draw calls |
|---|---|---|---|---|
| 0 | 3079 | 0,32 | 0,003 ms | 1 |
| 25 | 1371 | 0,73 | 0,20 ms | 45 |
| 50 | 973 | 1,03 | 0,36 ms | 84 |
| 100 | 584 | 1,71 | 0,71 ms | 177 |
| 200 | 325 | 3,08 | 1,38 ms | 344 |
| 400 | 169 | 5,92 | 2,79 ms | 695 |

- **Custo por personagem:** cerca de 7 µs de script e 1,7 draw call, linear.
- **Texturas na VRAM:** cerca de 2 MB para as 15 folhas em RGBA8. O lab mantém também as
  versões "partículas reduzidas" (mais cerca de 2 MB).
- **Leitura:** com 50 jogadores com efeito na tela, o custo fica em cerca de 0,7 ms por quadro,
  bem dentro do orçamento de 16,6 ms (60 fps). Numa GPU fraca ou no celular, o gargalo serão
  as draw calls.

## Recomendações para a integração
- Juntar todas as folhas num único atlas, para os sprites do mesmo material agruparem (batching).
- Atualizar só os personagens visíveis na câmera.
- Limitar as manifestações simultâneas na tela (sugestão: 4).
- No celular (HUD mobile), usar "Reduzir efeitos dos outros" por padrão.

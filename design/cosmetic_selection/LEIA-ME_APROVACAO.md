# STRINGS — Revisão para aprovação dos cosméticos

Abra o **index.html**: é o catálogo com tudo animado.

**Nada foi liberado.** O sistema de seleção (D-092) já está no jogo, com a arquitetura e as
regras aprovadas, mas nenhum cosmético está habilitado em produção. Os modelos aparecem aqui
como protótipos de laboratório, para você escolher.

| Pasta ou arquivo | Conteúdo |
|---|---|
| `1_interface/` | Capturas reais da nova interface, no cliente do jogo e num servidor de teste: abas Outfits e Cosméticos, estado vazio, bloqueado, prévia (direções, sem efeito, ampliada), confirmar, opções de exibição, relog. |
| `2_multiplayer/` | GIFs gravados em tempo real por dois clientes ao mesmo tempo, Bram e Lyra. Bram vê o próprio efeito; Lyra vê o de Bram. Inclui asas paradas, andando e virando, e o Lobo Ancestral a cada 10 s fora de combate. Os arquivos `_2x` são ampliados. |
| `3_alternativas_AB/` | Avatar Carmesim e Guardião das Cordas, versões A e B: lado a lado com a 1ª rodada, ampliados, quadros-chave e, para cada versão, GIFs completos, caminhada, antes e depois, quadro a quadro e spritesheets. |
| `4_cosmeticos_refinados/` | Todos os demais cosméticos, com GIFs completos nas 4 direções, caminhada, ampliado, antes e depois, intensidades e spritesheets. |
| `5_legibilidade/` | Grupo de 5 e arena de chefe no caso mais intenso, com e sem a regra de segurança e o limite, além das opções de exibição. |
| `relatorios/` | `STRINGS_COSMETIC_SELECTION_SYSTEM.md` (relatório técnico), `RESULTADOS_DOS_TESTES.md`, resultados do E2E por fase, benchmark e performance. |
| `FICHA_DE_APROVACAO.md` | Marque A ou B e aprovar, ajustar ou rejeitar cada cosmético. |

Sem push, merge ou deploy.

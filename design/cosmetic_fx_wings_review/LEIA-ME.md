# STRINGS — Revisão anatômica das asas

Abra o **index.html**.

**Para sua avaliação visual. Nenhuma asa foi marcada como aprovada e nenhum cosmético foi
habilitado em produção.** São protótipos de laboratório. Não houve deploy, push nem merge.

| Pasta | Conteúdo |
|---|---|
| `01_diagnostico/` | A causa-raiz, medida e explicada, com a prancha das asas originais. |
| `02_asas_originais/` | As asas antes da correção: folhas e GIFs (4 direções, ampliado, andando). |
| `03_asas_corrigidas/` | Folhas novas (`main` = frente, `n` = costas, `side` = lado distante, `side_front` = lado próximo); GIFs nas 4 direções, ampliados, andando e em intensidades; todos os quadros por direção. |
| `04_antes_depois/` | Antes e depois lado a lado, parado e andando, e as pranchas antes e depois. |
| `05_cliente_real/` | **Gravações no cliente do jogo**, em 1366×768 com zoom 2× e 1×, dois clientes ao mesmo tempo. Os arquivos `_ampliado` são as mesmas gravações aumentadas; `tela_*` são telas inteiras. |
| `06_pranchas_de_ancoragem/` | Capturas reais ampliadas com cabeça, tronco, linha dos ombros e pontos de fixação marcados (o corpo é localizado pela posição que o cliente gravou); as mesmas pranchas sobre as folhas e sobre outros outfits. |
| `07_testes/` | Resultados dos testes. |
| `08_arquivos_modificados/` | Lista dos arquivos e o diff do código. |

O que aparece nas gravações do cliente real:
1. parado de frente;
2. parado de costas;
3. parado olhando à direita;
4. parado olhando à esquerda;
5. caminhada nas quatro direções, com um Guerreiro, cujo tronco sobe 1 px nos passos;
6. troca de direção no meio da animação;
7. abertura completa;
8. recolhimento;
9. dois personagens juntos;
10. outfits diferentes (Guerreiro e Arauto) com a mesma asa.

Também estão lá as Asas do Abismo de frente, de costas e de lado, e vistas pelo outro jogador.

## Pendências

- Sua avaliação visual das duas asas. Elas só ficam prontas com a sua aprovação.
- **Ainda mais anatomia:**
  - um ombro levemente erguido no corpo quando as asas abrem exigiria mudar o sprite do outfit,
    e o pedido foi não alterar outfits;
  - a vista de costas cobre parte das costas do personagem quando as asas estão dobradas, o que é
    fisicamente correto, mas posso deixar mais translúcido se você preferir.
- No celular (tela menor), conferir no aparelho a leitura do zoom 1×.
- As demais manifestações (Avatar, Guardião, Lobo, Espírito, Sentinela) continuam aguardando a
  ficha de aprovação anterior.

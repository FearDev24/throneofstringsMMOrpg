# Auditoria de camadas: pixels da camada FRONTAL sobre o corpo do dono

**Método:** para cada cosmético e cada direção, contei os pixels da folha desenhada **na frente**
do personagem que caem dentro da caixa da cabeça (linhas 0–8 do corpo 16×16, mais uma linha para o
tronco que sobe nos passos) e do tronco e das pernas (linhas 9–15), somando todos os quadros. A
regra de qual folha vai na frente é a mesma do jogo.

## Antes (folhas e lógica do commit 3bec0ebb)

| Cosmético | Direção | Folha na frente | Pixels na cabeça | Pixels no tronco | Causa |
|---|---|---|---|---|---|
| Asas do Arauto | costas | `n` (a asa inteira) | 2.134 | 2.261 | asa inteira desenhada na frente do corpo |
| Asas do Abismo | costas | `n` (a asa inteira) | 1.737 | 2.403 | idem |
| Asas do Arauto | lado | `side_front` (a asa próxima inteira) | 967 | 1.146 | a asa próxima sobe pela nuca |
| Asas do Abismo | lado | `side_front` (a asa próxima inteira) | 689 | 1.122 | idem |
| Chamas da Alma | costas | `back` (as labaredas altas) | **615** | 632 | **bug do renderizador**: de costas ele trocava as metades e punha as labaredas de trás na frente do corpo |
| Tecelagem Arcana | costas | `back` | 137 | 102 | a mesma troca indevida |
| Coroa Espectral | todas | `front` | 0 | 0 | — |
| Espíritos (Avatar A/B, Guardião A/B, Lobo, Espírito da Floresta, Sentinela) | todas | nenhuma | 0 | 0 | sempre atrás do dono, mas o esmaecimento ignorava outros jogadores |

## Depois

| Cosmético | Classe | Direção | Atrás | Na frente | Cabeça | Tronco por quadro |
|---|---|---|---|---|---|---|
| Asas do Arauto | `behind_body` | frente | `main` | — | 0 | 0 |
| | | costas | `n_back` (penas) | `n` (só as articulações) | 0 | ≤ 2 discos de raiz |
| | | lado | `side` (asa distante + penas da próxima) | `side_front` (só a articulação) | 0 | ≤ 1 disco de raiz |
| Asas do Abismo | `behind_body` | igual ao Arauto | | | 0 | ≤ discos de raiz |
| Coroa Espectral | `above_head` | todas | `back` | `front`, só acima da linha da cabeça | 0 | 0 |
| Chamas da Alma | `around_body` | todas, **sem troca** | `back` | `front` (anel nos pés) | 0 | 25,8 a **55%** de opacidade |
| Tecelagem Arcana | `around_body` | todas, **sem troca** | `back` | `front` (órbita da cintura) | 0 | 12,3 a **55%** |
| Espíritos | `manifest_behind` | todas | `main` | **nunca** | 0 | 0 |

Na regra aplicada às folhas (`layer_rules_report.json`), passaram para trás da cabeça:
- 3.032 pixels das Asas do Arauto e 2.313 das Asas do Abismo;
- 15 pixels da Coroa.

Dentro do corpo, passaram para trás:
- 1.861 pixels de braço das Asas do Arauto;
- 1.635 pixels de braço das Asas do Abismo.

Os testes unitários (`test_no_front_sheet_ever_covers_the_head` e
`test_wings_cover_the_body_only_with_their_root_joints`) leem as folhas e falham se isso voltar a
acontecer.

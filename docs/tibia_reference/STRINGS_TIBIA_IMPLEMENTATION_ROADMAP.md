# Strings × Tibia: roteiro de implementação

Base: `STRINGS_TIBIA_REFERENCE_AUDIT.md`, de 16/10/2026.

## Status (16/10/2026)

Os lotes **L1 a L7 estão implementados** (D-093), em commits locais, sem push nem deploy. O
**L8**, o layout configurável, espera a escolha da direção visual: A, B ou C.

| Lote | Commit | Testes |
|---|---|---|
| L1 e L2: minimapa e mapa-múndi | `41443a2e` | E2E mm 7/0, mm2 3/0, wm 8/0 |
| L3: mensagens privadas e ignorados | `1b0c5fed` + `0d7c7d20` | unidade 3/16; E2E 9/0 |
| L4: conjuntos e cooldowns de grupo | `cf38ebdc` | E2E 11/0 |
| L5: mochila, divisão, quantidade no NPC | `59d720ed` | unidade 4/13; E2E 16/0 |
| L6: troca segura | `0008d304` | unidade 6/27; E2E com dois jogadores 18/0 |
| L7: analisador | `7bd441b2` | unidade 4/10; E2E 5/0 |

Totais com todos os lotes:
- **Suíte completa:** 623 testes, 0 falhas.
- **Integração:** 70 verificações, 0 falhas.

## Recomendação: as cinco primeiras melhorias

| # | Melhoria | Por que primeiro | Base |
|---|---|---|---|
| 1 | **Minimapa com névoa, marcas e zoom** | Alto uso diário, risco quase zero (arquivo local), protótipo pronto | Protótipo `minimap`, 11/0 |
| 2 | **Mensagens privadas e lista de ignorados** | É a maior falta social; o servidor decide; protótipo pronto. A lista de ignorados vem junto, contra assédio. | Protótipo `pm`, 3/0 unidade e 7/0 E2E |
| 3 | **Barra de ações com conjuntos e barra de cooldowns por grupo** | Melhora o combate de todas as vocações; o servidor já envia os cooldowns | Protótipo `presets`, 7/0 |
| 4 | **Busca e filtros na mochila, e quantidade livre no NPC** | Caçadas longas e reabastecimento; só cliente, e o servidor já aceita `count` | Matriz #27, #28 e #30 |
| 5 | **Troca segura entre jogadores** | É o maior sistema que falta. Precisa de transação atômica, e por isso vem depois das quatro rápidas. | Matriz #32 |

## Plano em lotes

Cada lote é pequeno o bastante para validar sozinho. Os lotes alternam entre Claude Code e Codex,
e cada um entrega código, testes e documentação.

| Lote | Escopo | Arquivos | Reaproveita | Dados novos | Testes | Impacto visual | Riscos | Tamanho | Concluído quando |
|---|---|---|---|---|---|---|---|---|---|
| **L1** (Claude) | Promover o minimapa: névoa, marcas com ícone e texto, zoom com botões e roda, "centralizar" | `client/scripts/ui/hud_widgets.gd`, `proto_flags.gd` | Protótipo `minimap` | `user://minimap.cfg` (local) | E2E `mm`/`mm2` sem `--proto`; captura 1366 e 1920 | Médio | Arquivo grande em mapas grandes (já é comprimido) | Pequeno, cerca de 1 dia | Ligado para todos; E2E verde; nenhum save do servidor tocado |
| **L2** (Codex) | Mapa-múndi: janela grande que reaproveita a névoa e as marcas; lista de mapas visitados | Nova `world_map_window.gd`, `game_hud.gd` | L1 | — | E2E: abrir, arrastar, marcar | Alto | Desempenho (textura única por mapa) | Médio | Abre em menos de 100 ms em 1366; marcas iguais às do minimapa |
| **L3** (Claude) | Mensagens privadas com aba por pessoa no chat; lista de ignorados na janela Amigos | `chat_service.gd`, `friend_service.gd`, `hud_panels.gd`, `friends_window.gd` | Protótipo `pm` | Campo `ignore` na conta (opcional) | `test_proto_pm` vira `test_private_messages`; E2E com dois jogadores | Médio | Assédio e spam: limite por minuto e ignorar | Médio | Tudo ligado sem `--proto`; testes verdes; política de spam documentada |
| **L4** (Codex) | Conjuntos da barra (3) com indicador; barra de cooldowns por grupo; trava de arrastar | `game_hud.gd`, `windows.gd` (HotkeyWindow) | Protótipo `presets`; `cooldowns` do servidor | `spellbar.cfg` (local) | E2E `pre`; captura em combate | Médio | Conflito de teclas (Ctrl+J) | Pequeno | Conjunto 1 idêntico ao de hoje; cooldowns por grupo corretos em teste |
| **L5** (Claude) | Mochila com busca e filtros; quantidade livre ao comprar e ao mover pilha (diálogo) | `windows.gd` (InventoryWindow, NPC), `inventory_service.gd` (se `count` faltar no mover) | `C_SHOP_BUY count`, `C_INV_MOVE` | — | Unidade: comprar 37, dividir pilha; E2E: buscar | Baixo | Duplicação ao dividir: o servidor valida | Pequeno | Testes verdes; sem regressão no loot rápido |
| **L6** (Codex) | Troca segura: pedido, janela dos dois lados, os dois aceitam, transação atômica, cancelar ao se afastar ou desconectar | Novo `trade_service.gd`; Proto `C_TRADE_*`; nova `trade_window.gd` | `InventoryService.add_to_list`, `can_fit_list` | — | Unidade: concorrência, queda de conexão, sem espaço, 100 itens; E2E com dois jogadores | Médio | **Duplicação**: salvar os dois personagens juntos | Grande | Nenhum caminho duplica ou perde item em 10 cenários de teste |
| **L7** (Claude) | Analisador: rastreio de drop, gráfico de XP/h, histórico das 5 últimas sessões | `hunt_session_service.gd`, `windows.gd` (Analyzer) | `HuntStats` | Histórico em memória (não salvo) | Unidade dos totais; captura | Médio | Memória por sessão (limite de 5) | Médio | Números batem com a sessão; sem crescimento de memória |
| **L8** (Codex) | Layout configurável: 1 a 3 colunas e "restaurar layout"; janela única de Opções | `game_hud.gd`, `game_window.gd`, `windows.gd` | Encaixe atual | `ui_prefs` (local) | E2E de layout em 1366, 1920 e celular | Alto | Regressões de layout: só depois da aprovação das propostas A/B/C | Grande | Aprovação visual; E2E de todas as janelas em 3 resoluções |

Depois desses lotes, pela prioridade P1 e P2 da matriz:
- canais de Ajuda e Comércio;
- arcos de vida e mana;
- loot por categoria;
- segunda lista de batalha;
- passe de arte nos interiores;
- imbuing, bênçãos e casas (decisões de economia).

## Propostas visuais (Etapa 8)

Estão em `STRINGS_TIBIA_UI_PROPOSALS.zip`. Para cada proposta (A Clássica, B Moderna, C Híbrida)
há maquetes em 1366×768 e 1920×1080 e um quadro com os componentes:
- HUD;
- barra de ações com cooldowns e conjuntos;
- minimapa;
- lista de batalha;
- analisador;
- equipamento;
- mochila;
- opções;
- outfits e cosméticos;
- party;
- chat.

Todo o material é do Strings: paleta da `UiKit`, sprites do jogo, mapas reais e cenas reais
capturadas do cliente. **A aprovação de uma direção vem antes do L8.** Os lotes L1 a L7 servem
a qualquer uma das três.

## Matriz completa

Estado e prioridade atualizados depois dos lotes. O CSV está em `STRINGS_TIBIA_MATRIX.csv`.

| # | Sistema | Referência Tibia | Evidência | Strings atual | Estado | Diferença | Proposta | Viabilidade | Complexidade | Dependências | Riscos | Prioridade | Arquivos | Validação |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Movimento por SQM, teclado e diagonais | Setas/WASD; numpad 7-9-1-3 em diagonal; Ctrl+seta vira | DOC controls | C_MOVE com 8 direções, diagonal mais lenta (multiplicador); WASD, setas, numpad, QEZC; Shift+seta vira | Existe | Nenhuma relevante | Manter | - | - | - | - | Manter | server/scripts/world/world_service.gd:197; client/scripts/ui/game_hud.gd:1705 | Já coberto |
| 2 | Clique para andar (rota) | Menor rota; para se o destino é inalcançável | DOC controls | C_WALK_TO com AStarGrid2D (diagonal só sem obstáculos); clique no mapa e no minimapa | Existe | Nenhuma | Manter | - | - | - | - | Manter | server/scripts/world/map_instance.gd:53 | Já coberto |
| 3 | Seguir jogador | Seguir pelo menu de contexto de qualquer jogador amigo | DOC controls | C_FOLLOW, oferecido na janela de party | Existe | Seguir já existe no menu de qualquer jogador (corrigido na revisão) | Manter | Alta | Pequena | Menu de contexto | Seguir em zona proibida (servidor já valida) | Manter | client/scripts/ui/windows.gd:1517 | E2E: seguir um não-membro |
| 4 | Andares e escadas | Andares no mesmo mapa; minimapa por andar | DOC interface | Mapas separados ligados por escadas e teleportes | Diferente (por design) | Sem andares empilhados | Manter o modelo atual; o minimapa mostra o mapa atual | - | - | - | Mudança profunda de mundo | Descartar | resources/maps/*.json (teleports) | - |
| 5 | Alvo, autoataque e próximo alvo | Atacar pelo menu, Alt+clique; moldura vermelha; Esc para | DOC controls | C_TARGET; moldura animada vermelha/verde; Espaço/Tab próximo alvo; Esc | Existe | Strings já tem tecla de próximo alvo | Manter | - | - | - | - | Manter | client/scripts/world/entity_view.gd:500; game_hud.gd target_next | Já coberto |
| 6 | Modos de combate | Parado ou perseguir; modos PvP (pomba, mãos, punho) | DOC interface | C_FIGHT_MODE perseguir/parado; tecla X | Existe (PvE) | Modos PvP não se aplicam (sem PvP) | Manter | - | - | - | - | Manter | server/scripts/combat | Já coberto |
| 7 | Lista de batalha | Filtros por grupo; 4 ordenações; listas secundárias com nome (premium) | DOC interface | Filtros Mon/Jog/NPC/Grp e 4 ordenações (dist, idade, vida, nome) | Parcial | Uma lista só | Segunda lista opcional (ex.: só party) | Alta | Média | Colunas laterais | Espaço na tela em 1366 | P2 | client/scripts/ui/hud_panels.gd:8 | E2E: duas listas com filtros diferentes |
| 8 | Números de dano e feedback | Números flutuantes, moldura de alvo, mensagens de status no rodapé do mundo | OBS capturas 2026-03-12 | Números flutuantes (golpes fortes maiores), tremor e flash, ícones de veneno/lentidão | Existe | - | Manter | - | - | - | - | Manter | client/scripts/world/world_view.gd:1312; ui/hud_widgets.gd:12 | Já coberto |
| 9 | Arcos de vida e mana no personagem | Arcos verde/azul ao redor do personagem (opção de HUD) | OBS capturas 2026-03-12 e 2026-08-08 | Barras no topo e barrinha sob o nome | Ausente | Leitura da vida sem tirar o olho do personagem | Opção 'Arcos de vida/mana' (só cliente) | Alta | Pequena | Opções | Poluir a tela; deixar desligado por padrão | P1 | client/scripts/world/entity_view.gd | Captura com e sem a opção |
| 10 | Barras de ação e hotkeys | Várias barras de 50 botões; conjuntos de hotkeys; multi-ação; modo inteligente; alvo de runas; trava | DOC interface | 1 barra de 12 (PC) / 6 (celular), teclas regraváveis, magias/itens/ações, mira de runas | Existe | Sem segunda linha (fica para o L8) | Feito: 3 conjuntos por personagem (Ctrl+J) | Alta | Pequena | Barra, spellbar.cfg | Nenhum para saves (preferência local) | Feito (L4) | client/scripts/ui/game_hud.gd:48,1185 | E2E proto pre: 7/0 |
| 11 | Barra de cooldowns | Faixa acima do console com cooldowns de grupo e de magias | DOC interface | Sombra de cooldown sobre cada slot | Existe | — | Feito: barras de cooldown por grupo | Alta | Pequena | Servidor já envia cooldowns | Nenhum | Feito (L4) | client/scripts/ui/game_hud.gd:100,971 | Captura em combate |
| 12 | Magias por palavras | Palavras mágicas digitadas além de hotkeys | DOC magic | Só hotkeys (D-077, regra canônica) | Diferente (regra) | - | Manter a regra | - | - | - | - | Descartar | server/scripts/chat/chat_service.gd | - |
| 13 | Respawn, lures, boxes, rotas | Rotas, respawn, lures (manual: estratégia de combate) | DOC combat + INF | Rotas circulares, lures e boxes nas regiões 2.0-3.0; simulador de XP/h | Existe | - | Manter; medir com métricas reais | - | - | - | - | Manter | docs/DUNGEONS.md; tools/fortress_sim.py | Métricas do servidor |
| 14 | Tarefas de caça | Prey, Task Board, Bounty, Weekly | DOC combat | Hunters' Lodge (3 tarefas, pontos, ranks) e tarefas semanais | Existe (equivalente) | Sem bônus aleatório por criatura (Prey) | Opcional: 'presa da semana' com bônus pequeno | Média | Média | Hunting, economia | Inflação de XP | P2 | server/scripts/hunting/hunt_service.gd | Teste de unidade do bônus |
| 15 | Analisador de caça | Sessão, Loot, Suprimentos, Impacto, Dano recebido, XP, Drop Tracker, Party, Cooldowns de chefes | DOC interface | Pessoal e party: XP, dano causado/recebido, cura, mortes, loot com valor, custo de suprimentos, abates, divisão de lucro | Existe | — | Feito: dano e cura por minuto, drops valiosos, preço do mercado | Alta | Média | HuntSessionService | Custo de memória por sessão (limitar) | Feito (L7) | server/scripts/hunt/hunt_session_service.gd; ui/windows.gd:1077 | Teste de unidade + captura |
| 16 | Loot rápido | Lota até 30 corpos no tile e vizinhos; lista de pular/aceitar; contêineres por categoria | DOC controls | C_QUICK_LOOT (tecla F) e lista de loot | Existe | Sem destino por categoria | Categorias de destino (ouro, suprimentos, loot) | Média | Média | Inventário, mochila | Saves (campo novo opcional) | P1 | server/scripts/loot; docs/BACKPACKS.md | Teste de unidade do destino |
| 17 | Nível e XP | Níveis sem limite | DOC characters | Sem limite de nível; penalidade de morte limitada a meio nível | Existe | - | Manter (regra) | - | - | - | - | Manter | server/scripts/combat/experience* | Já coberto |
| 18 | Skills pelo uso | Skills e magic level sobem pelo uso | DOC characters | Skills por uso, treino offline | Existe | - | Manter | - | - | - | - | Manter | server/scripts/skills; training | Já coberto |
| 19 | Bestiário e charms | 3 estágios por criatura; charms | DOC interface | Bestiário por estágios, pontos e charms | Existe | - | Manter | - | - | - | - | Manter | server/scripts/bestiary/charm_service.gd | Já coberto |
| 20 | Bosstiário | Categorias, marcos de abates, slots de chefe, chefe em destaque | DOC interface | Janela com abates, bônus de loot, cooldown e alavanca | Existe | Sem slots de chefe nem chefe em destaque | Chefe em destaque diário (opcional) | Média | Pequena | Bosses | Economia de loot | P2 | client/scripts/ui/bosstiary_window.gd | Teste de unidade |
| 21 | Forja de tiers | Exaltation Forge: fusão, transferência, conversão | DOC characters | Weaver's Anvil: fusão, transferência, conversão | Existe | - | Manter | - | - | - | - | Manter | server/scripts/forge | Já coberto |
| 22 | Imbuing | Encantamentos temporários em equipamento | DOC characters | Ausente | Ausente | Sem afixos temporários | Avaliar depois da economia estabilizar | Média | Alta | Itens, economia, saves | Desequilíbrio, saves novos | P2 | - | - |
| 23 | Roda do Destino | Árvore de bônus por vocação | DOC characters | Ausente | Ausente | - | Não implementar (complexidade e identidade) | Baixa | Alta | Vocações | Balanceamento | Descartar | - | - |
| 24 | Morte e bênçãos | Perda reduzida por bênçãos compradas | DOC characters | Penalidade limitada a meio nível; sem bênçãos | Parcial | Sem forma de reduzir a perda | Discutir: 'proteção' comprável com ouro (consumo de ouro) | Média | Média | Economia, morte | Mudança de regra: precisa de decisão | P2 | server/scripts/combat | Teste de unidade |
| 25 | Conquistas | Conquistas com graus e pontos | DOC achievements | Conquistas | Existe | - | Manter | - | - | - | - | Manter | server/scripts/achievements | Já coberto |
| 26 | Inventário, peso e capacidade | Peso por item e capacidade do personagem; contêineres aninhados | DOC interface | Inventário por casas (30 a 50) e mochila separada (15/30); sem peso | Diferente (por design) | Sem peso | Manter casas (mais simples no celular) | - | - | - | - | Manter | docs/BACKPACKS.md | - |
| 27 | Mover e dividir pilhas | Arrastar; Shift move 1; Ctrl move tudo; diálogo de quantidade | DOC controls | Arrastar e soltar; descartar 1 ou tudo | Existe | — | Feito: Dividir com quantidade; Shift move 1 | Alta | Pequena | C_INV_MOVE (já tem count?) | Duplicação: o servidor valida | Feito (L5) | client/scripts/ui/windows.gd; server inventory_service.gd | Teste de unidade de divisão |
| 28 | Ordenar, buscar e filtrar | Ordenar por nome, peso, validade, pilha; ordem manual | DOC controls | Botão Ordenar (C_INV_SORT) | Existe | — | Feito: busca e filtros na mochila | Alta | Pequena | Janela de inventário | Nenhum | Feito (L5) | client/scripts/ui/windows.gd:352 | E2E: buscar 'potion' |
| 29 | Card do item | Look/Inspect com detalhes | DOC controls | Card com tiers, bônus de conjunto, comparação com o equipado (corrigido na v15) | Existe | - | Manter | - | - | - | - | Manter | client/scripts/ui/item_tooltip.gd | E2E ui_tickets tip |
| 30 | Comércio com NPC | Ordenar; quantidade com controle deslizante; comprar em mochilas; paga com o banco | DOC controls_trading | Comprar ×1 ou ×10; vender | Existe | — | Feito: quantidade 1-100 | Alta | Pequena | C_SHOP_BUY (count já existe) | Nenhum (servidor valida) | Feito (L5) | client/scripts/ui/windows.gd:1306 | Teste: comprar 37 |
| 31 | Mercado | No depósito; ofertas 30 dias; taxa 2,5%; anônimo; histórico 600; estatísticas | DOC controls_trading | No depósito; ofertas; estatísticas de 30 dias | Existe | Sem anonimato e sem histórico pessoal (a verificar) | Histórico das próprias ofertas | Alta | Pequena | market_service | Nenhum | P2 | server/scripts/market/market_service.gd | Teste de unidade |
| 32 | Troca segura entre jogadores | Os dois aceitam; capacidade conferida; até 100 itens | DOC controls_trading | Ausente | Existe | — | Feito: troca segura atômica | Média | Alta | Inventário, saves, anti-duplicação | Duplicação; trapaça; precisa de transação atômica | Feito (L6) | server/scripts/inventory | Testes de concorrência e queda de conexão |
| 33 | Banco e depósito | Banco e depósito por cidade | DOC | Banco e depósito | Existe | - | Manter | - | - | - | - | Manter | C_BANK, C_STORAGE_* | Já coberto |
| 34 | Party e XP compartilhada | Lista de party com barras; XP compartilhada | DOC interface | Party, XP compartilhada, analisador de party | Existe | - | Manter | - | - | - | - | Manter | server/scripts/party | Já coberto |
| 35 | Guildas | Guildas, ranks, guerras | DOC guilds | Guildas com ranks | Existe | Guerras dependem de PvP | Manter (sem PvP) | - | - | - | - | Manter | server/scripts/guilds | Já coberto |
| 36 | Amigos (VIP) | Lista VIP 20/100 | DOC interface | Amigos (30), online e nível | Existe | - | Manter | - | - | - | - | Manter | server/scripts/social/friend_service.gd | Já coberto |
| 37 | Mensagens privadas | Mensagem a um jogador, em aba própria | DOC controls_communication | Ausente (protótipo 3 feito: @Nome) | Existe | — | Feito: @Nome, 20 por minuto | Alta | Média | Chat, amigos | Assédio: precisa da lista de ignorados junto | Feito (L3) | server/scripts/chat/chat_service.gd | Unidade 3/15; E2E pm 7/0 |
| 38 | Lista de ignorados | Ignorar jogadores | DOC controls_communication | Ausente (protótipo 3 feito) | Existe | — | Feito: lista na conta (Amigos) | Alta | Pequena | Conta | Nenhum (campo novo na conta) | Feito (L3) | server/scripts/social/friend_service.gd | Unidade + E2E |
| 39 | Canais de chat | Lista de canais (comércio, ajuda, etc.); cópia de canal | DOC interface | Local, party, guilda | Parcial | Sem canal de comércio ou ajuda | Canal de Ajuda e de Comércio, com limite de frequência | Média | Média | Chat, moderação | Spam e moderação | P1 | server/scripts/chat/chat_service.gd | Teste de limite |
| 40 | PvP e skulls | Modos PvP, skulls, injustificados | DOC combat | Sem PvP (regra) | Diferente (regra) | - | Não introduzir sem decisão | - | - | - | - | Descartar | - | - |
| 41 | Inspecionar jogador | Ver equipamento com consentimento | DOC controls | 'Look' com texto | Parcial | Sem ver equipamento | Inspeção com consentimento | Média | Média | Social | Privacidade | P2 | client/scripts/ui/game_hud.gd:1445 | E2E |
| 42 | Colunas laterais e janelas | Quantas colunas couberem; arrastar janelas entre colunas; posições salvas | DOC interface | PC: coluna direita e esquerda quando cabe; janelas encaixáveis com tamanho salvo | Parcial | Número de colunas fixo; sem restaurar layout | Escolher 1-3 colunas; 'restaurar layout padrão' | Média | Média | GameHud, GameWindow | Resoluções baixas; testes de layout | P1 | client/scripts/ui/game_hud.gd:381-428; game_window.gd | E2E em 1366 e 1920 |
| 43 | Minimapa | Zoom; andares; marcas com ícone; névoa; mapa da Cyclopedia | DOC interface | Zoom fixo; clique para andar; mapa todo revelado | Existe | — | Feito: névoa, marcas e zoom | Alta | Pequena | Preferências locais | Nenhum (arquivo local) | Feito (L1) | client/scripts/ui/hud_widgets.gd:115 | E2E proto mm 7/0 + mm2 4/0 |
| 44 | Mapa-múndi | Mapa da Cyclopedia com marcas e áreas descobertas | DOC interface | Ausente | Existe | — | Feito: janela Mapa-múndi (N) | Alta | Média | Minimapa | Desempenho em mapas grandes | Feito (L2) | client/scripts/ui/hud_widgets.gd | Captura |
| 45 | Opções | Opções básicas e avançadas; gerenciar botões | DOC interface | Janela Interface (tamanho, texto, efeitos), Som, idioma | Parcial | Opções espalhadas | Janela única de Opções com seções | Alta | Média | Várias janelas | Nenhum | P1 | client/scripts/ui/windows.gd:89 | E2E |
| 46 | Atalhos de janela | Ctrl+B batalha, Ctrl+U missões, etc. | DOC controls | Teclas I, K, J, H, P, M, G, B | Existe | - | Mostrar os atalhos nas dicas | Alta | Pequena | - | - | P2 | client/scripts/ui/game_hud.gd:1757 | - |
| 47 | Registro e rastreador de missões | Registro e rastreador | DOC interface | Registro com abas (inclui Concluídas) e rastreador | Existe | - | Manter | - | - | - | - | Manter | client/scripts/ui/windows.gd:815 | Já coberto |
| 48 | Compêndio e ajuda | Compendium e ajuda | DOC interface | Codex | Existe | - | Manter | - | - | - | - | Manter | client/scripts/ui/codex_window.gd | Já coberto |
| 49 | Recompensa diária | Reward Wall | DOC interface | Baú diário com sequência | Existe | - | Manter | - | - | - | - | Manter | server/scripts/daily | Já coberto |
| 50 | Casas | Casas com aluguel e decoração | DOC houses | Ausente | Ausente | - | Projeto grande; depois do lançamento | Média | Alta | Mundo, economia, saves | Saves e mapa | P2 | - | - |
| 51 | Montarias | Montarias cosméticas com velocidade | DOC controls | Ausente | Ausente | - | Só cosmética (sem poder), se houver demanda | Média | Média | Cosméticos | Regra 'cosmético não dá poder' | P2 | - | - |
| 52 | Interiores e densidade de decoração | Pisos variados (madeira, tapete), muita decoração, paredes com volume | OBS capturas 2026-03-12, 2026-08-08 | Regra de profundidade em todo asset; cidades com menos objetos por casa | Parcial | Interiores menos preenchidos | Passe de arte nos interiores de Hollowmere | Alta | Média | Arte, mapas | Desempenho de desenho | P2 | docs/ART_STANDARD.md | Captura antes/depois |
| 53 | Mensagens no mundo | Mensagens brancas no centro e de status no rodapé | OBS capturas | Avisos do HUD (notify) e chat Sistema | Existe | - | Manter | - | - | - | - | Manter | client/scripts/ui/game_hud.gd notify | Já coberto |

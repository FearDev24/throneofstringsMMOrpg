"""The Tibia reference comparison matrix (2026-10-16): one record per system, written once and
rendered as the Markdown table of docs/tibia_reference/STRINGS_TIBIA_IMPLEMENTATION_ROADMAP.md and
as a CSV for spreadsheets.

Evidence tags: DOC = official Tibia manual (tibia.com/gameguides, read 2026-10-16), OBS = the
owner's own client screenshots (Tibia 15.32), COD = Strings code/data read in this audit,
REA = REA evidence (Strings artifacts only; never run on the Tibia client), INF = inferred.

    python tools/tibia_reference_matrix.py <out_dir>"""
import csv
import os
import sys

COLS = ["#", "Sistema", "Referência Tibia", "Evidência", "Strings atual", "Estado", "Diferença", "Proposta", "Viabilidade",
        "Complexidade", "Dependências", "Riscos", "Prioridade", "Arquivos", "Validação"]

M = [
    # ---- movimento
    ("Movimento por SQM, teclado e diagonais", "Setas/WASD; numpad 7-9-1-3 em diagonal; Ctrl+seta vira", "DOC controls", "C_MOVE com 8 direções, diagonal mais lenta (multiplicador); WASD, setas, numpad, QEZC; Shift+seta vira", "Existe", "Nenhuma relevante", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/world/world_service.gd:197; client/scripts/ui/game_hud.gd:1705", "Já coberto"),
    ("Clique para andar (rota)", "Menor rota; para se o destino é inalcançável", "DOC controls", "C_WALK_TO com AStarGrid2D (diagonal só sem obstáculos); clique no mapa e no minimapa", "Existe", "Nenhuma", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/world/map_instance.gd:53", "Já coberto"),
    ("Seguir jogador", "Seguir pelo menu de contexto de qualquer jogador amigo", "DOC controls", "C_FOLLOW, oferecido na janela de party", "Parcial", "Só membros da party", "Opção Seguir no menu de contexto de jogadores", "Alta", "Pequena", "Menu de contexto", "Seguir em zona proibida (servidor já valida)", "P2", "client/scripts/ui/windows.gd:1517", "E2E: seguir um não-membro"),
    ("Andares e escadas", "Andares no mesmo mapa; minimapa por andar", "DOC interface", "Mapas separados ligados por escadas e teleportes", "Diferente (por design)", "Sem andares empilhados", "Manter o modelo atual; o minimapa mostra o mapa atual", "-", "-", "-", "Mudança profunda de mundo", "Descartar", "resources/maps/*.json (teleports)", "-"),
    # ---- combate
    ("Alvo, autoataque e próximo alvo", "Atacar pelo menu, Alt+clique; moldura vermelha; Esc para", "DOC controls", "C_TARGET; moldura animada vermelha/verde; Espaço/Tab próximo alvo; Esc", "Existe", "Strings já tem tecla de próximo alvo", "Manter", "-", "-", "-", "-", "Manter", "client/scripts/world/entity_view.gd:500; game_hud.gd target_next", "Já coberto"),
    ("Modos de combate", "Parado ou perseguir; modos PvP (pomba, mãos, punho)", "DOC interface", "C_FIGHT_MODE perseguir/parado; tecla X", "Existe (PvE)", "Modos PvP não se aplicam (sem PvP)", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/combat", "Já coberto"),
    ("Lista de batalha", "Filtros por grupo; 4 ordenações; listas secundárias com nome (premium)", "DOC interface", "Filtros Mon/Jog/NPC/Grp e 4 ordenações (dist, idade, vida, nome)", "Parcial", "Uma lista só", "Segunda lista opcional (ex.: só party)", "Alta", "Média", "Colunas laterais", "Espaço na tela em 1366", "P2", "client/scripts/ui/hud_panels.gd:8", "E2E: duas listas com filtros diferentes"),
    ("Números de dano e feedback", "Números flutuantes, moldura de alvo, mensagens de status no rodapé do mundo", "OBS capturas 2026-03-12", "Números flutuantes (golpes fortes maiores), tremor e flash, ícones de veneno/lentidão", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "client/scripts/world/world_view.gd:1312; ui/hud_widgets.gd:12", "Já coberto"),
    ("Arcos de vida e mana no personagem", "Arcos verde/azul ao redor do personagem (opção de HUD)", "OBS capturas 2026-03-12 e 2026-08-08", "Barras no topo e barrinha sob o nome", "Ausente", "Leitura da vida sem tirar o olho do personagem", "Opção 'Arcos de vida/mana' (só cliente)", "Alta", "Pequena", "Opções", "Poluir a tela; deixar desligado por padrão", "P1", "client/scripts/world/entity_view.gd", "Captura com e sem a opção"),
    ("Barras de ação e hotkeys", "Várias barras de 50 botões; conjuntos de hotkeys; multi-ação; modo inteligente; alvo de runas; trava", "DOC interface", "1 barra de 12 (PC) / 6 (celular), teclas regraváveis, magias/itens/ações, mira de runas", "Parcial", "Sem conjuntos, sem segunda linha, sem trava", "Conjuntos (protótipo 2 feito); segunda linha; trava contra arrastar", "Alta", "Pequena", "Barra, spellbar.cfg", "Nenhum para saves (preferência local)", "P0", "client/scripts/ui/game_hud.gd:48,1185", "E2E proto pre: 7/0"),
    ("Barra de cooldowns", "Faixa acima do console com cooldowns de grupo e de magias", "DOC interface", "Sombra de cooldown sobre cada slot", "Parcial", "Sem visão dos grupos (ataque, cura, suporte)", "Faixa de cooldowns por grupo acima da barra", "Alta", "Pequena", "Servidor já envia cooldowns", "Nenhum", "P0", "client/scripts/ui/game_hud.gd:100,971", "Captura em combate"),
    ("Magias por palavras", "Palavras mágicas digitadas além de hotkeys", "DOC magic", "Só hotkeys (D-077, regra canônica)", "Diferente (regra)", "-", "Manter a regra", "-", "-", "-", "-", "Descartar", "server/scripts/chat/chat_service.gd", "-"),
    # ---- hunts
    ("Respawn, lures, boxes, rotas", "Rotas, respawn, lures (manual: estratégia de combate)", "DOC combat + INF", "Rotas circulares, lures e boxes nas regiões 2.0-3.0; simulador de XP/h", "Existe", "-", "Manter; medir com métricas reais", "-", "-", "-", "-", "Manter", "docs/DUNGEONS.md; tools/fortress_sim.py", "Métricas do servidor"),
    ("Tarefas de caça", "Prey, Task Board, Bounty, Weekly", "DOC combat", "Hunters' Lodge (3 tarefas, pontos, ranks) e tarefas semanais", "Existe (equivalente)", "Sem bônus aleatório por criatura (Prey)", "Opcional: 'presa da semana' com bônus pequeno", "Média", "Média", "Hunting, economia", "Inflação de XP", "P2", "server/scripts/hunting/hunt_service.gd", "Teste de unidade do bônus"),
    ("Analisador de caça", "Sessão, Loot, Suprimentos, Impacto, Dano recebido, XP, Drop Tracker, Party, Cooldowns de chefes", "DOC interface", "Pessoal e party: XP, dano causado/recebido, cura, mortes, loot com valor, custo de suprimentos, abates, divisão de lucro", "Existe (quase completo)", "Sem rastreio de drop, sem gráfico, sem histórico de sessões", "Rastreio de drop e gráfico XP/h; histórico das 5 últimas sessões", "Alta", "Média", "HuntSessionService", "Custo de memória por sessão (limitar)", "P1", "server/scripts/hunt/hunt_session_service.gd; ui/windows.gd:1077", "Teste de unidade + captura"),
    ("Loot rápido", "Lota até 30 corpos no tile e vizinhos; lista de pular/aceitar; contêineres por categoria", "DOC controls", "C_QUICK_LOOT (tecla F) e lista de loot", "Existe", "Sem destino por categoria", "Categorias de destino (ouro, suprimentos, loot)", "Média", "Média", "Inventário, mochila", "Saves (campo novo opcional)", "P1", "server/scripts/loot; docs/BACKPACKS.md", "Teste de unidade do destino"),
    # ---- progressão
    ("Nível e XP", "Níveis sem limite", "DOC characters", "Sem limite de nível; penalidade de morte limitada a meio nível", "Existe", "-", "Manter (regra)", "-", "-", "-", "-", "Manter", "server/scripts/combat/experience*", "Já coberto"),
    ("Skills pelo uso", "Skills e magic level sobem pelo uso", "DOC characters", "Skills por uso, treino offline", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/skills; training", "Já coberto"),
    ("Bestiário e charms", "3 estágios por criatura; charms", "DOC interface", "Bestiário por estágios, pontos e charms", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/bestiary/charm_service.gd", "Já coberto"),
    ("Bosstiário", "Categorias, marcos de abates, slots de chefe, chefe em destaque", "DOC interface", "Janela com abates, bônus de loot, cooldown e alavanca", "Existe", "Sem slots de chefe nem chefe em destaque", "Chefe em destaque diário (opcional)", "Média", "Pequena", "Bosses", "Economia de loot", "P2", "client/scripts/ui/bosstiary_window.gd", "Teste de unidade"),
    ("Forja de tiers", "Exaltation Forge: fusão, transferência, conversão", "DOC characters", "Weaver's Anvil: fusão, transferência, conversão", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/forge", "Já coberto"),
    ("Imbuing", "Encantamentos temporários em equipamento", "DOC characters", "Ausente", "Ausente", "Sem afixos temporários", "Avaliar depois da economia estabilizar", "Média", "Alta", "Itens, economia, saves", "Desequilíbrio, saves novos", "P2", "-", "-"),
    ("Roda do Destino", "Árvore de bônus por vocação", "DOC characters", "Ausente", "Ausente", "-", "Não implementar (complexidade e identidade)", "Baixa", "Alta", "Vocações", "Balanceamento", "Descartar", "-", "-"),
    ("Morte e bênçãos", "Perda reduzida por bênçãos compradas", "DOC characters", "Penalidade limitada a meio nível; sem bênçãos", "Parcial", "Sem forma de reduzir a perda", "Discutir: 'proteção' comprável com ouro (consumo de ouro)", "Média", "Média", "Economia, morte", "Mudança de regra: precisa de decisão", "P2", "server/scripts/combat", "Teste de unidade"),
    ("Conquistas", "Conquistas com graus e pontos", "DOC achievements", "Conquistas", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/achievements", "Já coberto"),
    # ---- itens
    ("Inventário, peso e capacidade", "Peso por item e capacidade do personagem; contêineres aninhados", "DOC interface", "Inventário por casas (30 a 50) e mochila separada (15/30); sem peso", "Diferente (por design)", "Sem peso", "Manter casas (mais simples no celular)", "-", "-", "-", "-", "Manter", "docs/BACKPACKS.md", "-"),
    ("Mover e dividir pilhas", "Arrastar; Shift move 1; Ctrl move tudo; diálogo de quantidade", "DOC controls", "Arrastar e soltar; descartar 1 ou tudo", "Parcial", "Sem escolher quantidade", "Diálogo de quantidade ao arrastar com Shift", "Alta", "Pequena", "C_INV_MOVE (já tem count?)", "Duplicação: o servidor valida", "P1", "client/scripts/ui/windows.gd; server inventory_service.gd", "Teste de unidade de divisão"),
    ("Ordenar, buscar e filtrar", "Ordenar por nome, peso, validade, pilha; ordem manual", "DOC controls", "Botão Ordenar (C_INV_SORT)", "Parcial", "Sem busca e sem filtro por categoria", "Campo de busca e filtros na mochila (só cliente)", "Alta", "Pequena", "Janela de inventário", "Nenhum", "P0", "client/scripts/ui/windows.gd:352", "E2E: buscar 'potion'"),
    ("Card do item", "Look/Inspect com detalhes", "DOC controls", "Card com tiers, bônus de conjunto, comparação com o equipado (corrigido na v15)", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "client/scripts/ui/item_tooltip.gd", "E2E ui_tickets tip"),
    # ---- economia
    ("Comércio com NPC", "Ordenar; quantidade com controle deslizante; comprar em mochilas; paga com o banco", "DOC controls_trading", "Comprar ×1 ou ×10; vender", "Parcial", "Sem quantidade livre", "Campo de quantidade (1-100) na compra", "Alta", "Pequena", "C_SHOP_BUY (count já existe)", "Nenhum (servidor valida)", "P0", "client/scripts/ui/windows.gd:1306", "Teste: comprar 37"),
    ("Mercado", "No depósito; ofertas 30 dias; taxa 2,5%; anônimo; histórico 600; estatísticas", "DOC controls_trading", "No depósito; ofertas; estatísticas de 30 dias", "Existe", "Sem anonimato e sem histórico pessoal (a verificar)", "Histórico das próprias ofertas", "Alta", "Pequena", "market_service", "Nenhum", "P2", "server/scripts/market/market_service.gd", "Teste de unidade"),
    ("Troca segura entre jogadores", "Os dois aceitam; capacidade conferida; até 100 itens", "DOC controls_trading", "Ausente", "Ausente", "Jogadores não trocam itens diretamente", "Troca segura atômica no servidor", "Média", "Alta", "Inventário, saves, anti-duplicação", "Duplicação; trapaça; precisa de transação atômica", "P1", "server/scripts/inventory", "Testes de concorrência e queda de conexão"),
    ("Banco e depósito", "Banco e depósito por cidade", "DOC", "Banco e depósito", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "C_BANK, C_STORAGE_*", "Já coberto"),
    # ---- social
    ("Party e XP compartilhada", "Lista de party com barras; XP compartilhada", "DOC interface", "Party, XP compartilhada, analisador de party", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/party", "Já coberto"),
    ("Guildas", "Guildas, ranks, guerras", "DOC guilds", "Guildas com ranks", "Existe", "Guerras dependem de PvP", "Manter (sem PvP)", "-", "-", "-", "-", "Manter", "server/scripts/guilds", "Já coberto"),
    ("Amigos (VIP)", "Lista VIP 20/100", "DOC interface", "Amigos (30), online e nível", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/social/friend_service.gd", "Já coberto"),
    ("Mensagens privadas", "Mensagem a um jogador, em aba própria", "DOC controls_communication", "Ausente (protótipo 3 feito: @Nome)", "Ausente", "Sem conversa privada", "Promover o protótipo: aba privada por pessoa", "Alta", "Média", "Chat, amigos", "Assédio: precisa da lista de ignorados junto", "P0", "server/scripts/chat/chat_service.gd", "Unidade 3/15; E2E pm 7/0"),
    ("Lista de ignorados", "Ignorar jogadores", "DOC controls_communication", "Ausente (protótipo 3 feito)", "Ausente", "-", "Promover junto com as mensagens privadas", "Alta", "Pequena", "Conta", "Nenhum (campo novo na conta)", "P0", "server/scripts/social/friend_service.gd", "Unidade + E2E"),
    ("Canais de chat", "Lista de canais (comércio, ajuda, etc.); cópia de canal", "DOC interface", "Local, party, guilda", "Parcial", "Sem canal de comércio ou ajuda", "Canal de Ajuda e de Comércio, com limite de frequência", "Média", "Média", "Chat, moderação", "Spam e moderação", "P1", "server/scripts/chat/chat_service.gd", "Teste de limite"),
    ("PvP e skulls", "Modos PvP, skulls, injustificados", "DOC combat", "Sem PvP (regra)", "Diferente (regra)", "-", "Não introduzir sem decisão", "-", "-", "-", "-", "Descartar", "-", "-"),
    ("Inspecionar jogador", "Ver equipamento com consentimento", "DOC controls", "'Look' com texto", "Parcial", "Sem ver equipamento", "Inspeção com consentimento", "Média", "Média", "Social", "Privacidade", "P2", "client/scripts/ui/game_hud.gd:1445", "E2E"),
    # ---- interface
    ("Colunas laterais e janelas", "Quantas colunas couberem; arrastar janelas entre colunas; posições salvas", "DOC interface", "PC: coluna direita e esquerda quando cabe; janelas encaixáveis com tamanho salvo", "Parcial", "Número de colunas fixo; sem restaurar layout", "Escolher 1-3 colunas; 'restaurar layout padrão'", "Média", "Média", "GameHud, GameWindow", "Resoluções baixas; testes de layout", "P1", "client/scripts/ui/game_hud.gd:381-428; game_window.gd", "E2E em 1366 e 1920"),
    ("Minimapa", "Zoom; andares; marcas com ícone; névoa; mapa da Cyclopedia", "DOC interface", "Zoom fixo; clique para andar; mapa todo revelado", "Parcial", "Sem marcas, névoa e zoom", "Promover o protótipo 1 (névoa, marcas, zoom); depois, mapa-múndi", "Alta", "Pequena", "Preferências locais", "Nenhum (arquivo local)", "P0", "client/scripts/ui/hud_widgets.gd:115", "E2E proto mm 7/0 + mm2 4/0"),
    ("Mapa-múndi", "Mapa da Cyclopedia com marcas e áreas descobertas", "DOC interface", "Ausente", "Ausente", "-", "Janela de mapa grande que reaproveita o minimapa", "Alta", "Média", "Minimapa", "Desempenho em mapas grandes", "P1", "client/scripts/ui/hud_widgets.gd", "Captura"),
    ("Opções", "Opções básicas e avançadas; gerenciar botões", "DOC interface", "Janela Interface (tamanho, texto, efeitos), Som, idioma", "Parcial", "Opções espalhadas", "Janela única de Opções com seções", "Alta", "Média", "Várias janelas", "Nenhum", "P1", "client/scripts/ui/windows.gd:89", "E2E"),
    ("Atalhos de janela", "Ctrl+B batalha, Ctrl+U missões, etc.", "DOC controls", "Teclas I, K, J, H, P, M, G, B", "Existe", "-", "Mostrar os atalhos nas dicas", "Alta", "Pequena", "-", "-", "P2", "client/scripts/ui/game_hud.gd:1757", "-"),
    ("Registro e rastreador de missões", "Registro e rastreador", "DOC interface", "Registro com abas (inclui Concluídas) e rastreador", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "client/scripts/ui/windows.gd:815", "Já coberto"),
    ("Compêndio e ajuda", "Compendium e ajuda", "DOC interface", "Codex", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "client/scripts/ui/codex_window.gd", "Já coberto"),
    ("Recompensa diária", "Reward Wall", "DOC interface", "Baú diário com sequência", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "server/scripts/daily", "Já coberto"),
    ("Casas", "Casas com aluguel e decoração", "DOC houses", "Ausente", "Ausente", "-", "Projeto grande; depois do lançamento", "Média", "Alta", "Mundo, economia, saves", "Saves e mapa", "P2", "-", "-"),
    ("Montarias", "Montarias cosméticas com velocidade", "DOC controls", "Ausente", "Ausente", "-", "Só cosmética (sem poder), se houver demanda", "Média", "Média", "Cosméticos", "Regra 'cosmético não dá poder'", "P2", "-", "-"),
    # ---- arte
    ("Interiores e densidade de decoração", "Pisos variados (madeira, tapete), muita decoração, paredes com volume", "OBS capturas 2026-03-12, 2026-08-08", "Regra de profundidade em todo asset; cidades com menos objetos por casa", "Parcial", "Interiores menos preenchidos", "Passe de arte nos interiores de Hollowmere", "Alta", "Média", "Arte, mapas", "Desempenho de desenho", "P2", "docs/ART_STANDARD.md", "Captura antes/depois"),
    ("Mensagens no mundo", "Mensagens brancas no centro e de status no rodapé", "OBS capturas", "Avisos do HUD (notify) e chat Sistema", "Existe", "-", "Manter", "-", "-", "-", "-", "Manter", "client/scripts/ui/game_hud.gd notify", "Já coberto"),
]


def main(out):
    os.makedirs(out, exist_ok=True)
    rows = [(i + 1,) + r for i, r in enumerate(M)]
    with open(os.path.join(out, "STRINGS_TIBIA_MATRIX.csv"), "w", encoding="utf-8-sig", newline="") as f:
        w = csv.writer(f)
        w.writerow(COLS)
        w.writerows(rows)
    md = ["| " + " | ".join(COLS) + " |", "|" + "---|" * len(COLS)]
    for r in rows:
        md.append("| " + " | ".join(str(c).replace("|", "/") for c in r) + " |")
    open(os.path.join(out, "matrix_table.md"), "w", encoding="utf-8").write("\n".join(md) + "\n")
    count = {}
    for r in M:
        count[r[11]] = count.get(r[11], 0) + 1
    print(len(M), "rows;", count)


if __name__ == "__main__":
    main(sys.argv[1])

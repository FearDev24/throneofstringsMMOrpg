# Revisão pré-lançamento — Strings (04/11/2026, build 29)

Só sugestões: nenhum código, dado, arte ou mapa foi alterado; nada foi publicado.

**De onde vem cada afirmação**
- Capturas do cliente real em `%LOCALAPPDATA%\StringsE2E\out\` (layout C a 1920, celular 1280x720, loja, menu do novato, cavernas A29); as usadas aqui estão em `img/1104_*`.
- Dados: `resources/data/*.json` (quests, monsters, hunting, bosses, battle_pass, achievements, cash_shop).
- Documentos: `docs/DECISIONS.md` (até a D-113), `POLISH_BACKLOG.md`, `art_review/2026-10-22_art_review.md`, `launch/2026-10-22_*`, `BACKUPS.md`, `site/`.
- Tickets: `build/tickets/2026-11-04_1008/report.md` — **0 em aberto** (4 resolvidos).
- Métricas: só as de **21/10** (`build/metrics/2026-10-21_0029`). A coleta nova (`collect_metrics.ps1`) foi **negada pela permissão** nesta sessão; os números do funil são anteriores às D-097..D-113.

---

## Resumo

Desde a revisão de 22/10 quase todos os bloqueadores foram resolvidos: login criptografado (D-096), ban/mute e filtro de nomes (D-095), erros do cliente (D-098), senhas com 200 mil rodadas (D-099), Termos com privacidade (`site/termos.html` §7), missões 12–19 (D-097), placas nos portões, canal de Ajuda, menu do novato que se libera aos poucos e o passe de arte A1–A29. O jogo está bonito e coerente. **O que falta agora é: (1) segurança dos dados fora da VM, já que existe dinheiro real; (2) o plano escrito do reset; (3) motivos para voltar (eventos, passe alcançável, conquistas); (4) conteúdo do nível 32 ao 100; (5) a vitrine (logo, site, vídeo).**

| Área | Nota | Por quê |
|---|---|---|
| 1. Primeiros 10 minutos | 4 | Chegada, tutorial, menu do novato (`img/1104_04_novato_menu.png`), placas e "próximo passo" prontos. Falta medir de novo o funil (dados de 21/10). |
| 2. Ciclos de retenção | 3 | Baú diário, tarefas, quadro semanal, bestiário, passe. Mas o passe exige 15 vitórias em cada chefe de grupo e só há 26 conquistas; não há eventos. |
| 3. Conteúdo e ritmo | 3 | 1–32 bem coberto (68 missões, cavernas A25–A29). De 32 a 100 só há caçadas e 3 missões de outfit; Wyrm e Unspooler fechados. |
| 4. Interface e arte | 4 | Consistente e polida; no PC a 1920 os números de vida/mana ficam com ~8 px; pendências da revisão de arte. |
| 5. Social | 3 | Grupo, guilda, amigos, Ajuda, troca, mercado, ranking. Não há "procurando grupo" nem nada que junte gente num horário. |
| 6. Loja | 4 | Clara e justa nos cosméticos (`img/1104_05_loja_cosmeticos.png`), bônus do beta explicado. Zona cinzenta: arma de treino 25% mais rápida à venda. |
| 7. Apresentação | 2 | Logo 110x30, domínio duckdns, site sem nenhuma captura nem vídeo, vídeo de 08/10 com chefes fechados, key art com o Unspooler. |
| 8. Técnico | 3 | Testes, DTLS, watchdog, erros do cliente. Backups continuam só na mesma VM. Sem teste recente em celular real nem modo leve. |
| 9. Live-ops | 3 | Discord, tickets em dia, ferramentas de GM. Sem ferramenta de evento; plano do reset incompleto. |

---

## Bloqueadores de lançamento

### B1. Backups só na mesma máquina (agora com compras reais)
- **Evidência:** `docs/BACKUPS.md` — todas as cópias em `/var/lib/strings_backups/` na VM; nada de `rclone`/`s3`/offsite em `deploy/`. Desde a D-106 o registro `purchases/` guarda compras reais e o bônus do lançamento (D-109).
- **Mínimo:** uma cópia diária criptografada para fora da VM (object storage da própria nuvem) + um teste de restauração a partir dela. Esforço P–M.

### B2. Plano do reset ainda tem buracos
- **Evidência:** `DECISIONS.md` linha 1493: "decide what happens to bought Spools at the launch reset" ainda pendente. O passe `beta1` vai até 21/12 e dá asas e mascote como itens do personagem (`battle_pass.json`); nada no código os leva para depois do reset. Cosméticos da Loja são da conta (D-103) — o que acontece com eles no reset não está escrito.
- **Decidir e publicar** (Loja, Passe, site): (1) Carretéis comprados e cosméticos comprados sobrevivem? (sugestão: sim, ficam com a conta); (2) asas/mascote do passe beta viram direito da conta, resgatável no lançamento; (3) roteiro do dia do reset (parar, arquivar, manter `security/` e `purchases/`, rodar, conferir, `/launchbonus grant`). Esforço P (decisão) + M (script).

---

## Sugestões ordenadas (ganhos rápidos primeiro)

Esforço P = horas, M = 1–3 dias, G = mais. **[ARTE]** = rodada de arte.

### Ganhos rápidos

1. **Vida e mana legíveis no PC grande.** A 1920x1080 o painel de vitais tem ~150x45 px; os números "735 / 735" ficam com ~8 px e encostam na borda da barra; "Ataque/Cura/Suporte" são minúsculos (`img/1104_02_vitais_1920_zoom3x.png`). Fazer o painel acompanhar a largura da coluna (barras mais altas, número com contorno). P · impacto alto.
2. **Segunda fileira da barra vazia.** Todo personagem vê 12 casas vazias sob a barra (`img/1104_01_pc_layout_c_1920.png`). Recolher a fileira até o jogador pôr algo nela, ou pré-preencher com runas/poções úteis. P · médio.
3. **[ARTE] Key art e logo novos.** A arte do login e do site mostra o Unspooler, chefe fechado (`tools/art/key_art.py` linhas 3 e 75); o logo tem 110x30 px (`assets/ui/logo.png`, usado no topo do site). Refazer a cena com o Orc Chief ou a Matriarca e desenhar um logo grande com o motivo do fio. P–M · alto (é a primeira imagem do jogo).
4. **[ARTE] Pendências da revisão de arte** (`art_review/2026-10-22_art_review.md`, "Pendentes"): rato com dorso quente (some no chão cinza), musgo de verdade na Mossy Cave, ícones de Caça e Magias, portal sul sob a copa, ícones da barra em 2x (item 16). O chão da Goblin Warren também é um cinza chapado (`img/1104_06_goblin_warren.png`). P · médio.
5. **[ARTE] Arte dos botões do celular** — *já proposta*: dois "+" verdes idênticos no grupo de ações (`img/1104_03_celular_hud.png`). P · médio.
6. **Arma de treino só como recompensa grátis.** Continua à venda por 25 Carretéis, "treina 25% mais rápido" (`cash_shop.json`), ao lado da frase "nada aqui deixa você mais forte". Já levantado em 22/10, ainda aberto. P · médio (confiança).
7. **Coletar métricas novas antes de decidir mais nada.** As últimas são de 21/10 (funil: 23→16→9 entre níveis 2, 5 e 10). Não sabemos se D-097, placas e menu do novato mudaram isso. Rodar `collect_metrics.ps1` (não pude: permissão negada). P · alto para as decisões.

### Médios e grandes

8. **Eventos de mundo + `/event`.** Não há nenhum multiplicador nem evento no servidor (busca por `event`, `xp_event`, `double`: nada). O plano já existe (`launch/2026-10-22_pesquisa_melhorias.md` #1: invasões com aviso no jogo e no Discord). Com poucos jogadores por dia (máx. 15 em `daily.csv`), um horário marcado é o que junta gente. Proposto em 22/10, ainda aberto. M · alto.
9. **Passe de lançamento para todos os níveis.** O passe atual pede 15 Orc Chief + 15 Mire Matriarch (a Matriarca é feita para 4 jogadores nível 48, D-089) — com o reset, ninguém chega lá nas primeiras semanas. A temporada de lançamento deveria ter missões por faixa (missões da história, tarefas da Cabana, bestiário, baú diário) para o nível 10 também avançar. M · alto.
10. **Procurando grupo.** Nenhum `/lfg` no código. Um `/lfg <alvo>` que publica no canal de Ajuda ("Bram, nv 25, Warrior, procura grupo para Orc Chief") e um quadro simples na janela Grupo. P–M · médio-alto.
11. **Conteúdo 32–100.** Missões por nível (`quests.json`): depois de *The Crystal Hollow* (32) só há 3 de outfit (40, 40, 60). As Frayed Ruins (60–100, `MONSTERS.md`) só têm caçadas; Wyrm e Unspooler fechados, logo 10 lendários são inalcançáveis. Para o lançamento basta um plano: 6–8 missões 35–60 nas Ruínas e Mesas e o Update 4.0 (Wyrm) 4–6 semanas após abrir. G · alto (mas pode vir depois do lançamento).
12. **Mais conquistas e um registro de coleção.** Continuam 26 (`achievements.json`), iguais a 22/10, apesar de 13 caçadas novas, Goblin Warchief, pets e passe. Dobrar usando o que existe; depois a "Coleção" da pesquisa (#4). M · médio.
13. **Vitrine: domínio, capturas e vídeo.** O site não tem nenhuma captura de jogo nem vídeo (`site/index.html`: só GIFs de 64 px das vocações); domínio `duckdns` (`site/config.js`, `deploy/Caddyfile`); vídeo de 08/10 (`build/promo/`) com chefes fechados; link do YouTube vazio. Domínio próprio + 4 cenas limpas (`scene_e2e.gd`) + vídeo novo (há material em `YOUTUBE/`). M–G · alto. **[ARTE]** em parte.
14. **Modo leve e uma sessão num celular de verdade.** Não há limite de FPS nem modo leve no cliente (busca `max_fps`: nada); o celular só foi testado no PC a 1280x720. P–M · médio.

### Já propostos ao dono (continuam válidos, em ordem)
Botão "Restaurar layout" (P, médio) · arte dos botões do celular (item 5) · histórico de compras na Loja do jogo (P, médio) · exclusão da conta inteira no site (M, médio; a LGPD já está prometida nos Termos §7, hoje só por e-mail) · "antes conhecido como" no look (P, baixo) · GM `/deletedchars` (P, baixo) · painel de vendas do GM (M, baixo) · duas janelas por coluna (M, médio; resolveria a coluna esquerda quase vazia em `img/1104_01`).

---

## Depois do lançamento
Update 4.0 (Wyrm) e Unspooler; pesca; amigo-traz-amigo; acessibilidade (paleta daltônica); casas; L-itens P2 da matriz Tibia.

## O que já está bom
O mundo (cidade, Greenwood refeito, cavernas em andares), a luz, a loja honesta, as ferramentas de moderação, o tutorial e o menu do novato, as notas de atualização em dia (build 29) e os tickets todos respondidos.

## O que não consegui verificar
- **Métricas novas:** coleta negada pela permissão; tudo do funil é de 21/10.
- **Primeiros 10 minutos jogados agora:** não rodei o cliente nesta revisão; usei as capturas de 22/10–04/11.
- **Celular real, site renderizado, backups na VM:** sem aparelho, sem navegador, sem acesso à VM.
- **Testes:** `run_tests.ps1` rodado hoje terminou com código de saída 0 (sem falha). A linha com a contagem de testes não foi capturada; só aparecem os avisos de vazamento de memória do Godot ao sair, que já existiam antes.

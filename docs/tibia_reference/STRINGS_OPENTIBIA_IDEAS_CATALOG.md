# Catálogo de ideias do OpenTibia para o Strings

Data: 16/10/2026. Esta é uma passada sistemática pelo código aberto do servidor
`opentibiabr/canary` (`09fde48`) e do cliente `opentibiabr/otclient` (`53c3878`), em
`C:\Projetos\opentibia_ref\`.

**Como foi feito:**

- Os scripts foram lidos como texto, por análise estatística (`ot_monsters.py`, `ot_ratios.py`
  no scratchpad); nada foi executado.
- Os números vêm dos arquivos, e cada ideia diz o que o Strings já tem, conferido no código.

**Regra:** daqui saem só ideias e padrões de projeto. O canary é GPL-2.0, então nenhum código,
dado, nome ou mapa dele vai para o Strings. Tudo será reescrito com o conteúdo e a identidade do
Strings.

## Números de referência (canary)

| Medida | Valor |
|---|---|
| Monstros | 1.655 scripts, sendo 385 chefes e 976 comuns (fora os de missão) |
| Ataques por monstro | mediana 3 (de 2 a 5 no meio da distribuição; máximo 16) |
| Formato dos ataques | corpo a corpo 1.902 · onda/cone 736 · área em volta 721 · projétil 717 · **área sobre o alvo 473** · alvo direto 447 |
| Tipos de dano | físico 565 · terra 404 · fogo 378 · energia 366 · morte 331 · dreno de vida 330 · gelo 181 · dreno de mana 146 · sagrado 93 |
| Defesas | cura 657 · aceleração 258 · invisibilidade 107 · disfarce 55 |
| Comportamento (monstros comuns) | **32% fogem com pouca vida** · **100% têm falas** · 15% mantêm distância |
| Troca de alvo | a cada 4 s, com 10% de chance (mediana) |
| Estratégia de alvo | o mais próximo 82%, quem causa mais dano 6%, aleatório 6%, quem tem menos vida 6% |
| Imunidades | invisibilidade 1.384 · paralisia 1.243 |
| Condições do jogo | veneno, fogo, energia, sangramento, congelamento, deslumbrado, amaldiçoado, enraizado, medo, maldições (3 níveis), embriaguez |
| Chefes por raridade | Archfoe 105 · Nemesis 84 · Bane 60 |
| Loot | mediana de 8 itens por tabela (máximo 63) |

**O Strings hoje** (`resources/data/monsters.json`, `server/scripts/monsters/monster_ai_service.gd`):

- 41 monstros, 18 deles com habilidades.
- As habilidades são `aoe` (área em volta), `bolt`, `heal`, `snare` e `summon`.
- `walks_on_fields`, `keep_distance`, resistências por elemento e classe de bestiário já existem.
- Os chefes têm o sistema de mecânicas (D-087 e D-089): fases, marcações e chão contaminado.

## A. Monstros

| # | Ideia | Evidência | Strings hoje | Prioridade | Esforço |
|---|---|---|---|---|---|
| A1 | **Área lançada sobre o alvo** ("bola de fogo"): o golpe cai onde o jogador está, não em volta do monstro | 473 ataques | Só área em volta do monstro | **P0** | Pequeno: nova habilidade `target_aoe` reaproveitando o `aoe` |
| A2 | **Fuga com pouca vida**: abaixo de X% o monstro recua, e a perseguição vira parte da caçada | 32% dos comuns | Nenhum foge | **P0** | Pequeno: campo `flee_hp` na IA |
| A3 | **Falas dos monstros** (frases curtas de vez em quando, com tradução) | 100% dos comuns | Nenhuma | **P0** | Pequeno a médio: campo `voices`. Não há balão de fala no mundo hoje: ou um balão novo, ou as falas no chat local ("Rato: …") |
| A4 | **Troca de alvo** por intervalo e estratégia (mais próximo, menos vida, mais dano) | Mediana de 4 s e 10% | Mantém o primeiro alvo | **P1** | Pequeno: deixa a caçada em grupo mais viva (o tanque precisa segurar) |
| A5 | **Onda/cone** para monstros comuns, usando as marcações dos chefes | 736 ataques | Só chefes têm marcação | **P1** | Médio: reaproveita o `BossMechanics` |
| A6 | **Novas condições**: queimadura, eletrificação e sangramento (dano por tempo); depois enraizar e medo | Lista de condições | Veneno e lentidão | **P1** | Médio: cada uma precisa de ícone, regra e cura |
| A7 | **Campos no chão** deixados por ataques (fogo, veneno) | 57 ataques | Só as poças da Matriarca | **P1** | Pequeno: reaproveita as poças |
| A8 | **Imunidade a condições** (lentidão ou veneno) para criaturas grandes ou mortas-vivas | 1.243 imunes a paralisia | Não existe | **P1** | Pequeno |
| A9 | **Defesas ativas**: aceleração para fugir, invisibilidade curta, cura própria | 258 · 107 · 657 | Só cura | **P2** | Médio |
| A10 | **Dreno de mana e de vida** como tipo de dano | 146 · 330 | Não existe | **P2** | Médio: mexe no equilíbrio dos magos |

## B. Chefes

| # | Ideia | Evidência | Strings hoje | Prioridade | Esforço |
|---|---|---|---|---|---|
| B1 | **Recompensa por contribuição**: cada participante recebe a própria rolagem de loot. A pontuação é a média das partes de dano causado, dano recebido e cura; o fator diminui com muitos participantes e cresce para quem passou da média | `data/scripts/systems/reward_chest.lua` | Um cadáver só, do maior causador de dano: tanque e curandeiro ficam sem nada | **P0** | Médio: `LootService` e `BossService`; o Bosstiário continua multiplicando |
| B2 | **Menu de mecânicas para os próximos chefes** (Hoarfrost Wyrm, Unspooler) | `creaturescripts/*` | Fases, marcações e invocações | **P1** | Por chefe |
| | · pilares protetores: o chefe não sofre dano enquanto os pilares vivem | `pillar_health` | | | |
| | · vida compartilhada entre vários corpos | `shared_life` | | | |
| | · invulnerável até uma condição (apagar braseiros, quebrar cristais) | `invulnerable` | | | |
| | · reflexo de dano numa fase | `zarcorix_reflect_damage` | | | |
| | · forma que muda conforme a vocação de quem ataca | `mirror_image_transform` | | | |
| | · fragmento que nasce na morte e precisa ser destruído a tempo | `soul_splinter` | | | |
| | · objeto que cura o chefe enquanto ninguém fica sobre ele | `energy_prism` | | | |
| B3 | **Raridade de chefe no Bosstiário** (comum, raro, lendário), com metas de abates por raridade | Bane 25/100/300 · Archfoe 5/20/60 · Nemesis 1/3/5 | Estágios iguais para todos | **P2** | Pequeno |
| B4 | **Chefe em destaque do dia** (o abate conta triplo no Bosstiário) | Manual oficial | Não existe | **P2** | Pequeno |

## C. Mundo vivo

| # | Ideia | Evidência | Strings hoje | Prioridade | Esforço |
|---|---|---|---|---|---|
| C1 | **Invasões programadas**: zona, dias permitidos, chance por dia, mínimo de jogadores online, intervalo mínimo (ex.: 36 h), anúncio e ondas de monstros que avançam no tempo, aviso no Discord | `scripts/raids/*` (o DSL `Raid`) | Há anúncios e webhook do Discord, mas não há invasões | **P1** | Médio: um `RaidService` com dados em JSON |
| C2 | **NPCs que só aparecem à noite** (ou de dia) | `spawns_npc_by_time.lua` | Não há ciclo de dia e noite, só um gancho em `ambient_fx.gd` | **P2** | Médio: precisa do ciclo primeiro |
| C3 | **Mercador itinerante**: aparece em uma cidade por dia (33%), com estoque raro | `oriental_trader.lua` | Não existe | **P2** | Pequeno |
| C4 | **Portal do dia**: cada dia um portal temporário em uma cidade leva a uma área desafiadora | `fury_gates.lua` | Não existe | **P2** | Médio |
| C5 | **Evento de data** (um dia do mês, criaturas especiais numa área) | `grimvale_respawn_event.lua` | Não existe | **P2** | Pequeno |
| C6 | **Dificuldade opcional escolhida pelo jogador** (Hazard): numa área marcada, o jogador sobe um nível de risco e os monstros ganham crítico, esquiva e dano extra, com mais recompensa | `systems/hazard_primal.lua` | Não existe | **P2** | Médio. **Precisa da sua decisão:** não é escala automática (o jogador escolhe), mas mexe na regra de não escalar |

## D. Progressão (sistemas do Tibia atual)

| # | Ideia | Strings hoje | Prioridade |
|---|---|---|---|
| D1 | **Presa** (Prey): a cada período, 3 criaturas sorteadas dão um bônus pequeno (XP, loot ou dano) | Hunters' Lodge e semanais | P2 (economia) |
| D2 | **Encantamentos temporários** (Imbuing), com rastreador | Não existe | P2 (economia) |
| D3 | **Roda do Destino** | Não existe | Descartar (identidade) |
| D4 | **Domínio de arma** (Weapon Proficiency): bônus por uso de cada arma | Skills pelo uso | P2 |

## E. Interface (módulos do OTClient que o Strings não tem)

| Módulo | Para que serve | Prioridade |
|---|---|---|
| `game_healthcircle` | Arcos de vida e mana em volta do personagem | P1 (já na matriz, #9) |
| `game_stash` | Depósito de suprimentos sem limite de casas | P2 |
| `game_inspect` | Ver o equipamento de outro jogador (com consentimento) | P2 |
| `game_highscore` | Ranking dentro do jogo (hoje o ranking fica só no site) | P2 |
| `game_textmessage` e `game_notifications` | Faixas animadas de evento (subiu de nível, invasão começou) | P1, junto com C1 |
| `game_creatureinformation` | Ajustes de nome e barra de vida no mundo | L8 |
| `game_shaders` | Efeitos de tela (raiva, veneno) | P2 |

## Recomendação: as cinco primeiras

1. **B1, recompensa por contribuição nos chefes.** É justiça para tanque e curandeiro e muda a
   experiência de grupo nos dois chefes que já existem.
2. **A2 e A3, fuga e falas dos monstros.** É barato e dá muita vida ao mundo; 32% e 100% dos
   monstros do Tibia fazem isso.
3. **A1, área lançada sobre o alvo.** Os combates ficam mais variados sem regra nova: o jogador
   sai da área.
4. **C1, invasões programadas.** O servidor ganha movimento, e o anúncio e o Discord já existem.
5. **A4, troca de alvo.** As caçadas em grupo ganham profundidade (o tanque precisa segurar a
   atenção).

Tudo isso se encaixa na **Update 4.0, a do Hoarfrost Wyrm**. Os monstros novos da região de gelo
já podem nascer com fuga, falas, área sobre o alvo, congelamento e imunidades. O próprio Wyrm pode
usar duas mecânicas do B2, por exemplo cristais de gelo que o protegem e um fragmento que nasce
quando ele morre. E a luta já sai com a recompensa por contribuição.

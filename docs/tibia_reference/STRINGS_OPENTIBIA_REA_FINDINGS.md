# OpenTibia com REA: o que os projetos abertos ensinam ao Strings

Data: 16/10/2026. Complementa `STRINGS_TIBIA_REFERENCE_AUDIT.md`. Aqui o REA **foi usado de
verdade**, porque os alvos são projetos de código aberto que podem ser estudados livremente.

## Alvos

Todos foram baixados para `C:\Projetos\opentibia_ref\`, fora do repositório do Strings, e nada
deles foi executado.

| Alvo | Licença | Versão | Identidade |
|---|---|---|---|
| `opentibiabr/canary`, servidor (C++ e Lua) | GPL-2.0 | `main` @ `09fde48` (código); release v3.6.1 | `canary-windows-cmake-release.zip`, sha256 `7a7a7985…34e8` |
| `opentibiabr/otclient`, cliente (C++, Lua e OTUI; antigo `mehah/otclient`) | MIT | `main` @ `53c3878` (código); release 4.1 | `otclient-windows-solution-opengl.zip` `7a6ae14c…69e`; `otclient-browser.zip` `b1c4f532…ba86e` |

**Regras de uso.** São reimplementações da comunidade, não código da CipSoft. Delas o Strings
aproveita **ideias e padrões de projeto, nunca código**:

- o canary é GPL-2.0, e copiar trechos dele contaminaria a licença do Strings;
- o Strings é GDScript, então tudo é reescrito de qualquer forma;
- nenhuma imagem desses pacotes é usada, porque parte delas pode vir do cliente oficial.

## O que o REA fez (evidências)

1. **`inspect_artifact`** no cliente Windows (`ev_ce733711…`; inventário `ev_08fb34f7…`). O
   pacote tem `otclient_gl_x64.exe` (19 MB) e os símbolos `otclient_gl_x64.pdb` (180 MB).
   - A descompilação nativa **não foi feita**: o Ghidra não está configurado.
   - Ela também não seria útil aqui: a lógica de interface do OTClient está nos módulos Lua,
     não no executável.
2. **`extract_artifact`** da versão web (`ev_9d827f3f…`), um build Emscripten:
   - `otclient.wasm`, 12 MB;
   - `otclient.js`, 582 KB;
   - `otclient.data`, 47 MB.
3. **`analyze_javascript_application`** no build web (`ev_09bce950…`, resumo `ev_1038f6b6…`):
   - 95.130 nós de AST; cobertura parcial.
   - O código de ligação é a infraestrutura do Emscripten, sem lógica de jogo.
4. **`trace_application_feature`** com a semente `modules/game_` (`ev_bae56a3a…`): **sem
   correspondência** no grafo. Pelo próprio REA, isso não prova ausência, porque a lista de
   arquivos fica num literal de `loadPackage` que o grafo não indexa.
5. **Leitura do manifesto do pacote como dado** (Python `-I`, sem executar nada): 2.932
   arquivos.
   - 1.053 em módulos: 375 em Lua e 205 em OTUI.
   - **77 módulos.**
   - `data/things` vazio (só o README): o pacote **não traz sprites do Tibia**.

Limitação: o REA guarda as evidências só na sessão. A exportação depois do fechamento saiu
vazia, então os IDs acima valem como referência e a análise pode ser refeita com os mesmos hashes.

## Os 77 módulos do cliente: mapa dos sistemas

`game_actionbar`, `game_analyser`, `game_battle`, `game_blessing`, `game_containers`,
`game_cooldown`, `game_cyclopedia`, `game_forge`, `game_healthcircle`, `game_highscore`,
`game_imbuing`, `game_inspect`, `game_lootsplitter`, `game_market`, `game_minimap`,
`game_npctrade`, `game_outfit`, `game_playermount`, `game_playertrade`, `game_prey`,
`game_proficiency`, `game_questlog`, `game_quickloot`, `game_rewardwall`, `game_shortcuts`,
`game_spelllist`, `game_stash`, `game_taskboard`, `game_viplist`, `game_wheel`, entre outros (a
lista completa sai do manifesto do pacote). Isso confirma e detalha a matriz do Strings.

## O que muda no roteiro (por lote)

### L4: barra de ações e cooldowns

O `game_actionbar` está dividido em layout, opções, lógica dos botões, hotkeys, multi-ação e
janelas de atribuição. Padrões úteis:

- **Atribuição** por arrastar ou por janela com busca. Pode receber magia, item com tier,
  texto, passiva e ação especial.
- **Multi-ação:** até 3 entradas por botão; se a primeira está em cooldown, usa a seguinte.
- **Trava por barra** contra arrastar sem querer.
- **Teclas modificadas:** Ctrl+F1..F12 e Shift+F1..F12 (atalhos `CF1`, `SF1`).
- **Teclas reservadas:** a lista bloqueia setas, numpad e Alt+F4.
- **Cooldowns:** o `game_cooldown` mostra os **cooldowns de grupo** separados dos de cada magia
  e tem uma opção para ligar ou desligar (`showSpellGroupCooldowns`). O Strings já recebe
  `cooldowns` do servidor; falta a faixa por grupo.

**Para o Strings:** conjuntos (protótipo pronto), segunda linha com Shift, trava, faixa de
cooldowns por grupo e multi-ação de 2 entradas (por exemplo, poção forte e, se em cooldown, a
fraca).

### L6: troca segura (o mais arriscado)

O servidor canary (`src/game/game.cpp`: `playerRequestTrade`, `playerAcceptTrade`,
`internalCloseTrade`) usa um padrão que dá para seguir em GDScript.

**Estados:** nenhum → iniciada → confirmada → aceita → transferindo. A troca só acontece com
**os dois em "aceita"**.

**No pedido:**
- o parceiro está a até 2 SQM e à vista;
- o item existe, é do jogador e pode ser pego;
- itens de loja ou com dono são bloqueados;
- o item **ainda não está em outra troca**;
- no máximo 100 itens.

**Na aceitação:**
1. Confere de novo a linha de visão.
2. **Testa as duas entradas sem efeito** (adicionar com teste nos dois lados).
3. Só então remove dos dois e move.
4. Qualquer falha cancela tudo e devolve uma mensagem de erro.

**Itens em troca ficam bloqueados.** Mexer em um deles cancela a troca.

**Para o Strings:**
- A transação inteira roda num único tick do servidor: conferir com `can_fit_list` dos dois
  lados, depois trocar e **salvar os dois personagens juntos**.
- Cancela ao se afastar, ao desconectar, ao entrar em combate ou ao mudar a oferta.
- Ouro entra como item ou do banco.
- Os testes devem incluir queda de conexão no meio, inventário cheio e oferta alterada.

### L7: analisador

O `game_analyser` tem 9 classes, e os campos de cada uma dão o que vale acrescentar ao Strings:

| Classe | O que mede | O Strings tem? | Para o Strings |
|---|---|---|---|
| Hunting | balanço, loot, dano/h, cura/h, abates | Sim | — |
| Loot | valor por item, ouro/h, **preço do NPC ou média do mercado** | Parcial (valor fixo) | Escolher o preço: NPC ou mercado |
| Supply | custo por item, ouro/h | Sim | — |
| Impact | **DPS/HPS atual, por minuto, máximo e recorde** | Não | Gráfico por minuto e recordes |
| Input | dano recebido por minuto e por criatura | Parcial | Dano recebido por criatura |
| XP | XP/h bruto e com bônus, tempo até o próximo nível | **Sim**: XP/h e "próximo nível em ~X" (`client/scripts/ui/windows.gd:1100`) | Só separar XP com e sem bônus |
| Drop Tracker | itens rastreados, **rastrear acima de um valor** | Não | Rastrear drops acima de X de ouro |
| Boss Cooldown | tempo de cada chefe | No bosstiário | Atalho no analisador |
| Party Hunt | balanço por membro, divisão | Sim (com divisão) | — |

### L8: opções e layout

- **Seções das opções:** `controls`, `graphics`, `interface`, `misc`, `sound`. É o modelo da
  janela única proposta.
- **Escalas separadas:** `hudScale`, `creatureInformationScale` (nomes e barras),
  `staticTextScale` e `animatedTextScale` (números de dano). Hoje o Strings tem só "tamanho do
  texto".
- **Colunas:** `showLeftPanel`, `showLeftExtraPanel`, `showRightExtraPanel`. São 1 a 3 colunas
  ligáveis, a mesma ideia do L8.
- **Transparência de efeitos por origem:** suas magias, outros jogadores, criaturas e área de
  chefe. Isso amplia as opções de "Efeitos cosméticos" do Strings (só os meus, reduzir os dos
  outros) com controles mais finos.
- **Cursor e clique:** `smartLeftClick`, `lootControlMode`, `crosshair`, `showDragIcon`.
- **Validade nos itens:** mostrar o tempo restante nos itens com prazo (no inventário e nos
  contêineres).

### L1 e L2: minimapa e mapa-múndi

O `game_minimap` tem zoom, andar acima e abaixo, rosa dos ventos, "resetar", tela cheia,
**visão estendida** e ligação com o mapa da Cyclopedia. Confirma o protótipo `minimap`. Falta só
a **visão estendida** (minimapa maior na coluna), que fica barata depois do L1.

### Novos itens para a matriz (P1 e P2)

- **Círculo de vida** (`game_healthcircle`): arcos de vida e mana em volta do personagem, com
  opções. Confirma o item #9 da matriz, os arcos.
- **Divisor de loot** (`game_lootsplitter`): o Strings já tem a divisão no analisador de party.
- **Stash** (`game_stash`): depósito de suprimentos sem limite de casas. É uma ideia para o
  Strings depois da economia, P2.
- **Mensagens de evento na tela** (`game_notifications`, `game_textmessage`): faixas animadas.
  O Strings já tem avisos.

## Conclusão

A análise confirmou as prioridades do roteiro e trouxe detalhes de implementação para os lotes
L4, L6, L7 e L8. Não mudou a ordem recomendada:

1. minimapa;
2. mensagens privadas;
3. barra de ações e cooldowns;
4. busca na mochila e quantidade no NPC;
5. troca segura.

O que ela acrescenta é um **padrão comprovado de troca segura** (estados, teste sem efeito e
travas). Para o L7, os ganhos são o gráfico de DPS/HPS por minuto e o rastreio de drops acima de
um valor; o tempo até o próximo nível o Strings já tem.

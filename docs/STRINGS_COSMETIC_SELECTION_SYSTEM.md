# STRINGS — Sistema de seleção de cosméticos (D-092)

**Estado (2026-10-15):** a infraestrutura e a interface estão implementadas e testadas.
**Nenhum cosmético está habilitado em produção**, porque nenhum foi aprovado ainda. Os dez
protótipos dos pacotes de revisão só existem no **modo laboratório isolado**
(`--cosmetics-lab`, em servidores de teste). Não houve deploy, push nem merge.

Os outfits continuam completos, sem addons (D-091). Um cosmético é um efeito visual independente
(aura, asas ou manifestação espiritual): **não** é addon e **não** usa os campos de addon.

---

## 1. Interface implementada

A janela **Menu > Outfit** agora tem duas abas.

**Outfits** é a janela de antes, sem mudança de comportamento: prévia caminhando, setas, addons
antigos (enquanto a migração não for autorizada), cores primária e secundária e "Aplicar".

**Cosméticos** tem, de cima para baixo:
- **Prévia em tempo real** sobre o outfit vestido agora, com as cores dele, animada como no jogo.
  - `<` / `>` giram o personagem pelas quatro direções.
  - **Com/Sem efeito** compara equipado e não equipado.
  - **Tamanho real/Ampliado**: o tamanho real é o 2× do mapa; o ampliado usa o maior zoom
    inteiro que cabe na janela (4× ou 3×), sem escala fracionária.
  - Na prévia, uma manifestação periódica se repete com uma pausa curta. No jogo ela segue a
    regra de 10 s fora de combate.
- **Nome, categoria e comportamento** do cosmético escolhido ("Sempre ativo" ou "A cada 10 s,
  fora de combate").
- **Confirmar/Cancelar.** Escolher na lista só muda a prévia; **nada vai ao servidor antes de
  Confirmar**. Cancelar volta ao que está equipado. Um cosmético bloqueado pode ser visto na
  prévia, mas "Confirmar" fica desabilitado.
- **Filtro de categorias:** Todas, Auras, Asas, Espíritos, Outros.
- **Lista.** **Nenhum** vem sempre primeiro. Depois vêm os cosméticos, cada um com miniatura
  (um quadro da ação), nome, categoria e estado (Equipado, Desbloqueado ou Bloqueado), além de
  como obter, quando existir.
- **Estado vazio:** "Nenhum cosmético disponível ainda. Auras, asas e manifestações espirituais
  aparecerão aqui quando forem lançadas. Seu outfit não é afetado."

Regras gerais da interface:
- É **um cosmético por personagem**. Combinações simultâneas não foram implementadas e aguardam
  aprovação.
- Trocar o outfit não mexe no cosmético, e trocar o cosmético não mexe no outfit.
- Tudo está em pt-BR pelo catálogo de idioma do jogo (`resources/i18n/pt_BR.json`, 34 textos
  novos) e respeita o tamanho de texto escolhido.

**Opções de desempenho** ficam em **Menu > Interface > Efeitos cosméticos** e são salvas em
`ui_prefs.cfg` (`[fx] cosmetics`):
- **Mostrar todos** (padrão);
- **Apenas os meus**;
- **Reduzir os dos outros** (os dos outros a 45%);
- **Ocultar manifestações grandes** (esconde as manifestações periódicas e os espíritos dos
  outros; as auras continuam).

## 2. Estrutura de dados

**`resources/data/cosmetics.json`** (lido pelo `GameData`):

| Campo | Conteúdo |
|---|---|
| `categories` | `aura`, `wings`, `spirit`, `other` (Auras, Asas, Manifestações espirituais, Outros efeitos visuais) |
| `behaviors.continuous` | aura ou asas permanentes: sempre ativos, inclusive em combate |
| `behaviors.periodic_out_of_combat` | `interval_s: 10` e `first_stagger_s: 3` |
| `limits.max_spirits_on_screen` | 3 |
| `cosmetics` | **vazio**: só entram aqui itens com `"approved": true` |

Cada cosmético aprovado terá:
- `id` único (`a-z0-9_`, até 48 caracteres), `name`;
- `category` e `behavior`, **independentes**: as Asas do Abismo, por exemplo, são `wings` +
  `periodic_out_of_combat`;
- `sheet`, `w`, `h`, `anchor` (os pés do personagem), `frames`, `frame_ms`;
- `layers` (`main`, ou `back` e `front`), `facing` (`same`, `mirror` ou `wings`), `phases`;
- `how`/`quest` (como obter), `free`, `hidden`.

A arte fica em `assets/cosmetics/<sheet>[_back|_front|_side].png`.

**`shared/util/cosmetic_catalog.gd`** (`CosmeticCatalog`) é o catálogo único, usado pelo
servidor e pelo cliente:
- normaliza e valida as entradas;
- ignora qualquer entrada sem `approved: true` ou com categoria ou comportamento desconhecido.

**Modo laboratório:** os protótipos de `design/cosmetic_fx_v2/manifest.json` entram com o
prefixo `lab_` e só quando:
1. o servidor é iniciado com `--cosmetics-lab`; **e**
2. a pasta `design/` existe, o que só acontece num checkout de código-fonte. Uma build exportada
   nunca tem laboratório.

## 3. Validação no servidor (`server/scripts/outfits/cosmetic_service.gd`)

- `C_COSMETIC_SET {id}`:
  - `id` precisa ser texto bem formado, senão vai para o registro de anticheat;
  - precisa existir no catálogo (aprovado, ou de laboratório num servidor de laboratório);
  - precisa ser do personagem (desbloqueado em `cosmetics`, ou `free`).
  - Nunca se confia no id enviado pelo cliente.
- `""` significa **Nenhum**, sempre permitido.
- Há um intervalo mínimo de 400 ms entre trocas.
- No **login**, o cosmético salvo é revalidado. Um id malformado, retirado da lista de
  aprovados, de laboratório num servidor normal, ou que o personagem não possui mais, volta para
  **Nenhum**.
- Desbloqueio:
  - `CosmeticService.unlock(p, id)` está pronto para recompensas futuras (missões, eventos);
  - o comando de GM `/cosmetic <id|all>` só funciona com ids conhecidos, então num servidor
    normal não libera protótipos.
- **Nenhum atributo muda:** o serviço não toca em dano, velocidade, defesa, colisão nem hitbox.

## 4. Persistência

- Há campos novos e **separados** no save do personagem:
  - `cosmetics`: `{id: data de desbloqueio}`;
  - `cosmetic`: o equipado.
- **Os campos de addon (`outfits`, `outfit_look.a`) não são lidos nem escritos** pelo sistema de
  cosméticos. Os dados antigos ficam preservados até a migração dos addons.
- **Saves antigos** não têm esses campos: carregam como "nenhum possuído, nenhum equipado".
  Testado.
- Nada é apagado: recompensas, conquistas e saves continuam intactos.

## 5. Protocolo de sincronização (`shared/protocol/proto.gd`)

| Mensagem | Direção | Conteúdo |
|---|---|---|
| `C_COSMETIC_GET` | cliente → servidor | `{}` → `S_COSMETICS` |
| `C_COSMETIC_SET` | cliente → servidor | `{id}` |
| `S_COSMETICS` | servidor → cliente | `{owned: [id], equipped, lab}`, enviado também no login, antes do mundo |
| Snapshot da entidade (`net_state`) | servidor → todos | `cfx` (cosmético equipado, sempre enviado, para que tirar também limpe) e `bt` (em combate) |

- `bt` é o **battle lock real do jogo** (`combat_service.mark_battle`), o mesmo estado de dano
  causado e recebido, usado para logout e portais. Não é a existência de um alvo selecionado e não
  é um sistema paralelo. As entidades passam a ser marcadas como alteradas quando o lock começa,
  quando termina e na morte, para que os outros clientes recebam `bt`.
- A animação é **só visual e local**: o servidor não envia quadros nem fases.

## 6. Regra de ativação (`client/scripts/world/cosmetic_cycle.gd`)

- **`continuous`** (auras, asas permanentes): sempre ativo, também em hunts e combate.
- **`periodic_out_of_combat`** (espíritos e manifestações grandes): **uma manifestação a cada
  10 s, só fora de combate.**
  1. Fora de combate, a contagem corre. Aos 10 s, a manifestação toca a animação inteira uma vez
     e some, e a contagem recomeça do zero.
  2. Ao entrar em combate, a manifestação em andamento é **cortada e escondida na hora**, e a
     contagem para. Nada fica pendente nem acumula.
  3. Ao sair do combate, a contagem de 10 s **recomeça** e não dispara atrasadas.
  4. O personagem pode andar durante a manifestação, que o acompanha.
  5. Cada personagem tem o seu ciclo. O primeiro intervalo ganha um atraso de 0 a 3 s, derivado
     do id, para que jogadores que entram juntos na tela não se manifestem ao mesmo tempo; depois
     o intervalo é exatamente 10 s.
  6. Uma troca de mapa ou uma reconexão recria a visão do personagem e o ciclo começa do zero, sem
     acumular.
  7. Há um limite de **3 manifestações simultâneas na tela**: uma que ia começar com as vagas
     cheias espera (tenta de novo a cada 0,5 s) em vez de cortar outra. A do próprio jogador
     sempre toca.

## 7. Camadas de renderização (`client/scripts/world/cosmetic_fx.gd`)

- Só `Sprite2D`: sem colisão, sem `Area2D`, sem input. **O clique e o alvo passam direto.**
- O corpo continua 16×16; a animação base e a hitbox não são tocadas.
- O sprite de trás (`main`/`back`) fica no **mesmo y-sort das entidades, 1 px atrás dos pés do
  dono**:
  - um prédio ou uma árvore atrás do personagem fica atrás das asas; um à frente as cobre, como
    acontece com o próprio corpo;
  - só a metade `front` de uma aura é filha do personagem, sobre o próprio corpo.
  - **Achado do teste real:** uma camada fixa abaixo de todas as entidades escondia as asas atrás
    dos telhados, por isso o efeito passou a ser ordenado por profundidade.
- **Nunca esconder perigo:**
  - sobre uma casa telegrafada pelo chefe, o efeito cai para **30%**;
  - sobre um monstro, NPC, objeto, corpo ou loot que ele encobriria, cai para **35%**.
  - O preenchimento das telegrafias fica abaixo; as bordas, os nomes, as barras de vida e o HUD
    ficam acima.
- Direção:
  - **asas:** a folha `_side` de lado (espelhada para a esquerda) e na frente do corpo quando
    vistas de costas;
  - **auras de duas camadas:** as metades trocam quando o personagem está de costas;
  - **`mirror`:** espelha quando o personagem vira para a esquerda.

## 8. Testes executados

| Teste | Resultado |
|---|---|
| **Unitários novos** (`tests/unit/test_cosmetics.gd`) | 11 testes, 66 verificações, 0 falhas |
| **Suíte unitária completa** | 598 testes, 38.303 verificações, **0 falhas**. O aviso de JSON inválido vem do teste de segurança, que o envia de propósito; ele já existia antes. |
| **Integração com servidor real e bots** (`tools/run_integration.ps1`) | **70 verificações, 0 falhas** |
| **`tools/check_scripts.gd`** | 237 scripts, 0 falhas |
| **E2E no cliente real** (`tests/e2e/cosmetic_e2e.gd`, servidor de teste) | **42 verificações, 0 falhas** |
| **Benchmark no cliente** (`tools/cosmetic_bench.gd`, `EntityView` + `CosmeticFx` reais, RTX 2060 SUPER) | veja a tabela abaixo |

O que os testes unitários cobrem:
- catálogo de produção vazio e entradas sem aprovação ignoradas;
- categoria e comportamento separados;
- Nenhum por padrão, inclusive na rede;
- servidor recusa ids malformados, desconhecidos, de protótipo fora do laboratório e
  bloqueados, e aceita os possuídos;
- limite de trocas;
- outfit e cosmético independentes, addons intocados, campos de save próprios;
- persistência, saves antigos e ids inválidos ou retirados voltando para Nenhum;
- laboratório só em modo laboratório;
- `bt` acompanhando o battle lock real;
- a regra dos 10 s: duas manifestações em 30 s, corte em combate, nada acumulado em 60 s de
  luta, recomeço de 10 s depois;
- o limite adiando sem duplicar.

O E2E foi rodado em três fases.

- **vazio** (servidor normal, 7 verificações):
  - aba Cosméticos com estado vazio e Nenhum equipado;
  - id de protótipo recusado;
  - aba Outfits intacta.
- **lab_a + lab_b** (dois clientes juntos, 31 verificações):
  - lista do laboratório, item bloqueado com Confirmar desabilitado, pedido forjado recusado;
  - prévia nas 4 direções, sem efeito e ampliada, **sem mudar nada no servidor**;
  - Cancelar e Confirmar;
  - outfit inalterado ao equipar, e cosmético mantido ao trocar o outfit;
  - caminhada;
  - **primeira manifestação aos 10,8 s** (10 s mais o atraso inicial);
  - **combate real** (battle lock), com nenhuma manifestação em 12 s de luta;
  - **depois do combate, a manifestação volta em exatos 10,0 s**, sem acumular;
  - **o outro jogador vê** as asas e o lobo (sincronização);
  - efeito ordenado logo atrás do dono;
  - "Apenas os meus", "Reduzir" e "Mostrar todos" pela janela Interface;
  - "Ocultar manifestações grandes" escondendo o espírito do outro por 12 s.
- **relog** (novo processo do cliente, 4 verificações):
  - o cosmético continua equipado e possuído depois do logout;
  - tirar com Nenhum funciona.

Resultado do benchmark no cliente:

| Jogadores na tela com cosmético | ms por quadro | Manifestações tocando |
|---|---|---|
| 25 | 0,88 | 3 (limite) |
| 50 | 1,32 | 3 |
| 100 | 2,36 | 3 |
| 200 | 5,05 | 3 |

Os dados estão em `design/cosmetic_selection/benchmark_cliente.json`.

Exibição em mapas e arenas:
- **E2E:** cidade e Greenwood em combate real.
- **Laboratório isolado** (`STRINGS_COSMETIC_FX_SECOND_REVIEW.zip`): arena de chefe com
  telegrafias, grupo de 5 e multidão.

## 9. Capturas reais (cliente real, `design/cosmetic_selection/capturas/`)

| Arquivo | O que mostra |
|---|---|
| `01_aba_outfits.png`, `02_aba_cosmeticos_vazia.png` | servidor normal: as duas abas e o estado vazio |
| `10_lista_lab.png`, `11_bloqueado_previa.png` | lista com miniaturas e estados; um bloqueado na prévia |
| `12_previa_dir0/1/3.png`, `13_previa_sem_efeito.png`, `14_previa_ampliada.png` | a prévia: direções, sem efeito, ampliada |
| `15_equipado_janela.png`, `16_mundo_asas.png` | equipado; no mundo, na frente do prédio |
| `20_espirito_3.png`, `21_combate_sem_espirito.png`, `22_espirito_depois_do_combate.png` | o espírito fora de combate, ausente em combate, e de volta 10 s depois |
| `30_outro_jogador_ve_asas.png`, `31_so_os_meus.png`, `32_reduzir_outros.png`, `33_mostrar_todos.png`, `34_outro_espirito.png` | o que o outro jogador vê, e as opções |
| `40_relog_janela.png`, `41_nenhum.png` | depois do relog, e tirando com Nenhum |

As capturas do laboratório mostram protótipos (`(lab)`), que **não são itens de produção**.

## 10. Pendências

1. **Aprovação visual dos cosméticos.** Ao aprovar um, é preciso:
   - copiar as folhas para `assets/cosmetics/`;
   - adicionar a entrada com `"approved": true` em `cosmetics.json`;
   - definir como obter (`quest`/`how`; a recompensa usa `CosmeticService.unlock`).
2. **Escolher A ou B** do Avatar Carmesim e do Guardião das Cordas.
3. **Recompensa de missão `"cosmetic"`** em `quests.json`: o gancho (`unlock`) está pronto; falta
   ligá-lo ao `QuestService` quando houver um cosmético aprovado.
4. **Combinações simultâneas** (por exemplo, aura + asas): não implementadas, aguardam aprovação.
5. **Atlas único e carregamento sob demanda** das folhas, quando houver vários cosméticos aprovados
   (recomendação do relatório de performance).
6. **Celular:** sugerir "Reduzir os dos outros" como padrão no HUD mobile; ainda não aplicado.
7. **Migração dos addons** (D-091): continua aguardando autorização; os dados antigos estão
   preservados.
8. **Deploy, push e merge:** só com a sua autorização.

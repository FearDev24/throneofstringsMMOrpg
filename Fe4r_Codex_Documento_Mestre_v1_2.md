# Fe4r — Documento Mestre de Criação para Codex

**Versão:** 1.2 — Fe4r / Especificação Mestre para Codex  
**Data:** 22/09/2026  
**Engine:** Godot 4.x  
**Linguagem:** GDScript  
**Plataforma principal:** Android  
**Orientação:** Landscape / horizontal 16:9  
**Resolução virtual inicial:** 640×360  
**Tile base:** 16×16 px reais  
**Personagem base:** 16×16 px reais

---

# 1. Identidade e objetivo do projeto

**Nome oficial do jogo:** Fe4r

**Nome recomendado do projeto/repositório:** `fe4r`

Criar o **Fe4r**, um MMORPG mobile medieval top-down de câmera distante, com gráficos extremamente simples e produção de assets barata, mas com profundidade de progressão e hunt inspirada em MMORPGs clássicos, especialmente Tibia.

O Codex deve construir o **jogo completo funcional**, de forma incremental e testável, enquanto os assets finais serão adicionados aos poucos. Falta de arte nunca deve bloquear a implementação de lógica. Quando um asset definitivo ainda não existir, deve ser usado um placeholder simples.

O projeto deve priorizar:

- gameplay funcional antes de arte final;
- servidor autoritativo;
- sistemas data-driven;
- baixo acoplamento;
- boa performance em celulares modestos;
- facilidade para adicionar mapas, monstros, itens e quests sem reescrever sistemas;
- mecânicas de hunt, party e treinamento de skills próximas da sensação de Tibia, mas com nomes, conteúdo, identidade visual e balanceamento próprios.

## Mandato para o Codex

O Codex deve tratar este arquivo como a **especificação mestre do Fe4r**. Ele deve construir o jogo completo de forma incremental, mantendo o projeto executável entre etapas. Não deve parar por falta de arte: deve criar placeholders mínimos e continuar.

Quando houver conflito entre uma implementação existente e este documento, o Codex deve:

1. preservar dados e código úteis já existentes;
2. adaptar a arquitetura ao padrão deste documento;
3. evitar reescritas desnecessárias;
4. registrar decisões relevantes em `docs/DECISIONS.md`;
5. atualizar `docs/IMPLEMENTATION_STATUS.md` a cada fase.


---

# 2. Convenções de nome do projeto

Usar **Fe4r** em toda documentação voltada ao jogador e ao projeto.

Convenções técnicas sugeridas:

- Nome de exibição: `Fe4r`
- Pasta/repositório: `fe4r`
- Identificador interno do projeto: `fe4r`
- Namespace/prefixo de recursos quando necessário: `fe4r_`
- Não usar “Tibia” no nome de classes, arquivos, mapas, itens ou sistemas internos. Tibia é apenas referência de estudo de mecânicas.

---

# 3. Regras visuais imutáveis

## 3.1 Escala

- Tiles: **16×16 px reais**.
- Jogadores: **16×16 px reais**.
- NPCs: **16×16 px reais**.
- Monstros comuns: **16×16 px reais**.
- Monstros grandes: **32×32 px**.
- Bosses: **32×32 ou 48×48 px**.
- Não criar sprites grandes e apenas redimensioná-los para parecer 16×16.
- Pixel filtering: nearest-neighbor.
- Sem bilinear.
- Sem anti-aliasing nos sprites.
- Sem suavização.

## 3.2 Câmera

- Resolução virtual: **640×360**.
- Aproximadamente **40 tiles horizontalmente** visíveis.
- Personagem propositalmente pequeno em relação ao mundo.
- Câmera top-down distante.
- A câmera segue o jogador de forma estável e pixel-perfect.

## 3.3 Orientação gráfica do personagem

O movimento físico é em quatro direções, mas a arte possui apenas **uma direção lateral**.

- RIGHT: sprite base.
- LEFT: `flip_h = true`.
- UP: mantém a última orientação horizontal.
- DOWN: mantém a última orientação horizontal.

Não existem sprites North/South.

### Spritesheet padrão

Cada personagem utiliza inicialmente 3 frames:

1. Idle
2. Walk A
3. Walk B

Cada frame: **16×16**.

Spritesheet: **48×16**.

Layout:

`[ IDLE ][ WALK_A ][ WALK_B ]`

Quando parado: Idle.  
Quando andando em qualquer direção: alternar Walk A / Walk B.

---

# 4. Arquitetura geral

## 4.1 Cliente

Godot 4.x, GDScript, Android landscape.

Responsável por:

- input;
- renderização;
- UI;
- animações;
- efeitos;
- interpolação visual;
- envio de intenções ao servidor;
- apresentação dos resultados autoritativos recebidos.

O cliente **não decide** dano, XP, loot, posição válida definitiva, cooldown, gold ou inventário.

## 4.2 Servidor

Godot Headless inicialmente, em GDScript.

Responsável por:

- autenticação;
- personagens;
- mapas;
- posição autoritativa;
- monstros;
- combate;
- party;
- XP;
- skills;
- loot;
- inventário;
- equipamentos;
- quests;
- persistência;
- regras anti-cheat.

## 4.3 Banco de dados

Criar camada de persistência desacoplada da lógica do jogo.

Entidades mínimas:

- account;
- character;
- character_skills;
- inventory;
- equipment;
- quest_progress;
- map_position;
- bank/storage;
- party session não precisa ser persistida após reboot inicialmente.

---

# 5. Loop principal de gameplay

O ciclo central deve ser:

1. sair da cidade;
2. entrar em uma hunt;
3. selecionar criaturas;
4. atacar automaticamente em rounds;
5. usar skills e consumíveis manualmente;
6. administrar HP, mana, posição e supplies;
7. ganhar XP e progressão de skills;
8. coletar loot;
9. analisar lucro/prejuízo e XP/h;
10. retornar à cidade;
11. vender loot, comprar supplies e preparar nova hunt.

A sensação desejada é de **hunt contínua**, não de combates isolados de arena.

---

# 6. Mecânica de Hunt — padrão obrigatório

## 6.1 Seleção de alvo

O jogador pode selecionar um monstro por:

- tap diretamente no monstro;
- Battle List;
- botão “próximo alvo”;
- botão “alvo anterior”.

Somente **um alvo ofensivo principal** pode estar selecionado por vez.

O alvo recebe marcador visual simples, inicialmente placeholder.

## 6.2 Auto-attack em rounds

Ao selecionar um inimigo válido:

- o personagem inicia ataques em intervalos regulares;
- o ataque básico continua automaticamente enquanto o alvo estiver válido e dentro do alcance;
- o servidor calcula cada round;
- trocar de alvo cancela o alvo anterior;
- morrer, ficar fora de alcance, entrar em área segura ou perder linha/caminho válido interrompe o ataque.

Configurar o intervalo em data, não hardcoded.

Exemplo inicial:

`basic_attack_interval_ms = 2000`

A inspiração é o combate em rounds de Tibia, no qual personagens continuam atacando o alvo selecionado enquanto ele estiver em alcance. O valor final deve permanecer configurável.

## 6.3 Stand / Chase

Implementar dois modos de combate:

### STAND

- personagem não anda automaticamente até o alvo;
- se o alvo sair do alcance, o auto-attack pausa;
- o jogador movimenta o personagem manualmente.

### CHASE

- personagem tenta caminhar automaticamente até a distância adequada do alvo;
- usa pathfinding simples;
- para ao alcançar o range da arma;
- recalcula o caminho quando necessário;
- input manual do jogador tem prioridade e pode interromper o chase temporariamente.

O modo deve ser selecionável na UI.

## 6.4 Alcance

Cada arma/skill possui `range_tiles`.

Exemplos iniciais:

- melee: 1 tile;
- spear/bow: 4–6 tiles;
- spells: configurável individualmente.

## 6.5 Resultado de cada round

O servidor calcula:

- acerto;
- defesa;
- armadura;
- resistência elemental;
- dano final;
- block/miss;
- efeitos adicionais.

Nunca aceitar `damage` enviado pelo cliente.

Fluxo:

`AttackIntent -> Server Validation -> CombatFormula -> DamageEvent -> Replication`

## 6.6 Monstros

Estados básicos:

- IDLE
- ACQUIRE_TARGET
- CHASE
- ATTACK
- RETURN
- DEAD
- RESPAWN_WAIT

Cada monstro tem:

- spawn position;
- spawn zone;
- leash radius;
- aggro radius;
- attack range;
- attack interval;
- movement speed;
- XP;
- loot table;
- resistances;
- skills/spells opcionais.

## 6.7 Spawn e respawn

Monstros pertencem a pontos ou zonas de spawn.

Após a morte:

1. entidade entra em estado DEAD;
2. gera corpse/loot;
3. spawn inicia cooldown;
4. criatura reaparece após `respawn_seconds` se a condição de respawn permitir.

Para manter a sensação clássica e evitar aparição em cima do jogador:

- não respawnar se houver jogador muito próximo do ponto;
- usar `respawn_block_radius_tiles` configurável;
- quando o local estiver livre, concluir respawn.

## 6.8 Corpse e loot

Ao morrer, a criatura cria um corpse temporário.

O corpse pode conter:

- gold;
- consumíveis;
- equipamentos;
- materiais;
- itens de quest.

O servidor realiza os rolls.

No mobile, permitir duas formas de coleta:

1. abrir corpse manualmente;
2. botão de quick-loot configurável.

Quick-loot é apenas conveniência de UI: todas as validações continuam no servidor.

## 6.9 Supplies

A hunt deve ter custo real.

O jogo deve rastrear:

- poções usadas;
- runas/munição usadas;
- comida/consumíveis;
- charges de itens;
- custo estimado dos supplies.

Isso alimenta o Hunt Analyzer.

## 6.10 Hunt Analyzer

Criar um analisador de sessão inspirado no conceito usado pelo Tibia.

Mostrar:

- duração da sessão;
- XP total;
- XP por hora;
- criaturas mortas;
- loot bruto;
- valor estimado do loot;
- supplies consumidos;
- custo de supplies;
- balance = loot - supplies;
- dano causado;
- cura realizada;
- dano recebido;
- para party: dados individuais e total da equipe.

A sessão pode ser reiniciada manualmente.

---

# 7. Stamina de Hunt

Criar um sistema configurável de stamina inspirado em Tibia.

Valores padrão de referência:

- stamina máxima: 42 horas;
- faixa descansada superior: últimas 3 horas da barra;
- abaixo de 14 horas: penalidade de XP;
- zerada: sem XP de hunt;
- regeneração ocorre offline após período mínimo desconectado.

Para este projeto, a stamina **não deve depender de pagamento**. Ela é uma regra de jogo, não um benefício premium.

Configuração inicial:

```gdscript
max_stamina_minutes = 2520        # 42 h
rested_threshold_minutes = 2340   # 39 h
low_threshold_minutes = 840       # 14 h
rested_xp_multiplier = 1.50
normal_xp_multiplier = 1.00
low_xp_multiplier = 0.50
zero_xp_multiplier = 0.00
regen_start_after_offline_minutes = 10
```

Regeneração sugerida, inspirada no comportamento oficial pesquisado:

- até atingir 39h: 1 minuto de stamina para cada 3 minutos offline;
- de 39h a 42h: 1 minuto para cada 6 minutos offline.

Todos esses números devem ficar em `StaminaConfig` para ajuste posterior.

---

# 8. Sistema de Skills — separado do Level

Skills de combate não sobem automaticamente com o level.

Elas evoluem pelo uso.

## 8.1 Skills iniciais

Criar:

- Sword Fighting
- Axe Fighting
- Club Fighting
- Distance Fighting
- Shielding
- Magic Level

Fist/Fishing podem ser adicionados depois.

Cada skill tem:

- `skill_level`;
- `progress_tries`;
- `required_tries`;
- porcentagem até próximo nível;
- rate por vocação/classe.

## 8.2 Progressão por uso

### Sword/Axe/Club

Ganham progresso quando o personagem realiza ataques válidos usando a categoria correspondente.

O servidor registra “training tries” de acordo com regras configuráveis.

Não conceder progresso por spam inválido contra alvo inexistente ou fora de alcance.

### Distance

Ganha progresso quando ataques de distância válidos são executados.

### Shielding

Ganha progresso quando o personagem efetivamente participa de eventos defensivos válidos usando shield/equipamento compatível.

Também deve poder ser treinado em dummy específico por item de treino.

### Magic Level

Ganha progresso principalmente através de mana válida consumida por spells/ações mágicas.

Nunca aceitar mana gasta declarada pelo cliente.

## 8.3 Curva de skill

A curva deve crescer exponencialmente, fazendo níveis altos exigirem progressivamente mais treino.

Não espalhar fórmula em scripts.

Criar:

`SkillProgressionService`

Exemplo conceitual:

`required_tries = base_tries * pow(vocation_rate, target_skill - base_skill)`

Os valores reais ficam em configuração e devem ser facilmente balanceáveis.

## 8.4 Diferença por vocação

Cada classe possui afinidades diferentes.

Exemplo de estrutura:

```text
Warrior:
  sword_rate: fast
  axe_rate: fast
  club_rate: fast
  shielding_rate: fast
  distance_rate: slow
  magic_rate: very_slow

Archer:
  distance_rate: fast
  shielding_rate: medium
  magic_rate: medium

Mage:
  magic_rate: fast
  melee_rate: very_slow
  shielding_rate: slow
```

Não hardcodar no Player.

Criar `VocationDefinition` / `ClassDefinition`.

---

# 9. Treino ativo de Skill

## 9.1 Treinar durante hunt

O jogador deve naturalmente melhorar suas skills enquanto joga.

Exemplo:

- Warrior usando sword em hunt -> Sword Fighting sobe;
- Archer usando bow -> Distance Fighting sobe;
- Mage gastando mana -> Magic Level sobe;
- personagem bloqueando ataques válidos -> Shielding sobe.

Level e skill são progressões paralelas.

## 9.2 Training Dummy

Criar dummies em cidades e áreas de treino.

Ao usar equipamento de treino no dummy:

- personagem entra em estado TRAINING;
- executa um tick de treino em intervalo configurável;
- referência inicial: **2 segundos por uso**;
- cada tick consome 1 charge do item de treino;
- ao acabar as charges, o treino termina;
- mover o personagem, usar spell, iniciar combate ou executar ação incompatível cancela o treino.

Itens iniciais:

- Training Sword
- Training Axe
- Training Club
- Training Bow
- Training Wand
- Training Shield

Cada item possui:

- `training_skill`;
- `charges`;
- `training_power`;
- `tick_interval_ms`.

Criar versões maiores posteriormente apenas alterando dados/charges.

## 9.3 Anti-AFK / segurança

Treino em dummy é legítimo porque usa recurso com charges.

O servidor controla:

- tempo;
- charges;
- progresso;
- estado do personagem.

Cliente apenas mostra a animação e barra de progresso.

---

# 10. Offline Training

Implementar treino offline inspirado no sistema de Tibia.

## 10.1 Ativação

O jogador interage com uma Training Statue ou cama/objeto equivalente e escolhe uma skill permitida.

Então o personagem é desconectado com:

- skill escolhida;
- timestamp de início;
- saldo de offline training disponível.

## 10.2 Regras iniciais

- treinamento só conta se o personagem permanecer offline por mais de **10 minutos**;
- máximo de **12 horas** de treino offline acumulado por sessão/counter;
- o servidor calcula o progresso no próximo login;
- não simular frame a frame enquanto o jogador está offline;
- usar cálculo matemático baseado em tempo decorrido;
- o offline training counter deve recuperar saldo enquanto não está sendo consumido, conforme regra configurável.

## 10.3 Skills permitidas

Inicialmente:

- Sword + pequena parcela de Shielding;
- Axe + pequena parcela de Shielding;
- Club + pequena parcela de Shielding;
- Distance + pequena parcela de Shielding;
- Magic Level;
- Shielding dedicado pode ser adicionado/ajustado.

Os percentuais e eficiência devem ser configuráveis por classe.

## 10.4 Persistência

Salvar:

- `offline_training_skill`;
- `offline_training_started_at`;
- `offline_training_minutes_available`;
- `last_logout_at`.

Cálculo sempre no servidor.

---

# 11. Party — sistema completo

## 11.1 Formação

Ações:

- Invite to Party
- Accept / Join
- Decline
- Leave
- Kick
- Pass Leadership
- Disband

O primeiro jogador que convida torna-se líder.

Se o líder sair, liderança passa segundo uma ordem determinística configurada.

## 11.2 Party Channel

Toda party recebe canal temporário próprio.

Exibir nele:

- mensagens dos membros;
- loot relevante;
- entrada/saída;
- mudança de líder;
- status da Shared Experience.

## 11.3 Friendly fire

Por padrão, ataques e AoE não causam dano aos membros da própria party em PvE.

PvP poderá possuir regras próprias posteriormente.

## 11.4 Party List

UI compacta para mobile com:

- nome;
- classe;
- level;
- HP;
- MP;
- distância aproximada;
- status online;
- indicador de shared XP elegível/não elegível.

Permitir tocar no membro para:

- follow;
- heal/target amigável;
- abrir ações de party.

---

# 12. Shared Experience — modelo inspirado em Tibia

A Shared Experience deve ser ativável pelo líder e validada continuamente pelo servidor.

## 12.1 Regras de elegibilidade

Todos precisam cumprir simultaneamente:

### Faixa de level

O menor level da party deve ser pelo menos **2/3 do maior level**.

Regra:

`lowest_level >= ceil(highest_level * 2 / 3)`

### Distância

Todos os membros participantes devem estar a no máximo **30 tiles** do líder.

Se o jogo possuir andares/floors futuramente:

- permitir no máximo 1 floor acima ou abaixo;
- manter regra configurável.

### Participação ativa

Cada membro precisa ter contribuído recentemente para a hunt através de pelo menos uma ação válida:

- atacar um monstro agressivo;
- causar dano válido;
- curar um membro da party envolvido.

Usar janela inicial de **120 segundos** para `last_party_contribution_at`.

Esse tempo deve ser configurável.

### Estado do líder

Para ativar a Shared Experience, o líder não pode estar em estado de battle/logout block, seguindo a referência do sistema pesquisado.

Depois de ativada, o servidor mantém o estado active/inactive conforme os requisitos.

## 12.2 Estados

Shared Experience possui:

- OFF
- ENABLED_INACTIVE
- ENABLED_ACTIVE

Se alguma condição falhar:

- não desligar permanentemente a preferência;
- mudar para `ENABLED_INACTIVE`;
- exibir qual membro está quebrando a condição;
- reativar automaticamente quando todos voltarem a cumprir as regras.

## 12.3 Bônus por diversidade de vocação

Usar como valores iniciais configuráveis a estrutura atual documentada oficialmente para Tibia pesquisada em 22/09/2026:

- 1 vocação distinta: +20%
- 2 vocações distintas: +30%
- 3 vocações distintas: +60%
- 4 ou mais vocações distintas: +100%

Aplicar o bônus quando a criatura possuir XP mínima elegível; referência inicial: 20 XP.

Config:

```text
shared_xp_min_monster_xp = 20
shared_bonus_1_vocation = 1.20
shared_bonus_2_vocations = 1.30
shared_bonus_3_vocations = 1.60
shared_bonus_4_plus_vocations = 2.00
```

## 12.4 Distribuição

Quando ACTIVE:

`party_xp_pool = monster_base_xp * vocation_bonus`

`xp_each = party_xp_pool / eligible_members`

Distribuição igualitária entre membros elegíveis.

Multiplicadores pessoais como stamina são aplicados à parcela individual sem aumentar a parcela dos demais.

Quando Shared Experience estiver OFF ou INACTIVE:

- distribuir XP pela contribuição/dano conforme sistema normal.

## 12.5 Party Hunt Analyzer

Quando em party, o Hunt Analyzer deve mostrar:

- tempo de hunt;
- XP total da party;
- XP/h;
- loot total;
- supplies totais;
- balance da party;
- dano por membro;
- cura por membro;
- dano recebido por membro;
- mortes;
- kills por criatura.

---

# 13. Follow de jogador

Permitir seguir membro da party/amigo.

`FollowTarget` é diferente de `AttackTarget`.

O personagem tenta manter proximidade do alvo seguido.

Cancelar follow quando:

- jogador cancela manualmente;
- alvo muda de mapa;
- path impossível por tempo configurável;
- distância excede limite máximo definido.

---

# 14. Battle List mobile

Criar Battle List lateral retrátil.

Filtros:

- Monsters
- Players
- NPCs
- Party

Ordenações iniciais:

- distância;
- tempo de aparição;
- HP;
- nome.

Ações:

- tap = target;
- botão próximo alvo;
- botão alvo anterior.

Deve funcionar bem sem depender de precisão de toque em sprite 16×16.

---

# 15. Classes / vocações iniciais

Conteúdo mínimo para validar party diversity e treino:

## Warrior

- melee;
- alta defesa;
- alto HP;
- sword/axe/club excelentes;
- shielding excelente;
- magic lenta.

## Archer

- distância;
- kiting;
- distance excelente;
- defesa média;
- magic média.

## Mage

- spells;
- dano mágico;
- magic level excelente;
- HP baixo;
- melee/shielding fracos.

Uma quarta vocação de suporte pode ser criada cedo para testar bônus máximo de party, por exemplo:

## Cleric

- cura;
- suporte;
- magic level alta;
- dano moderado.

Os nomes finais podem mudar.

---

# 16. Party roles na hunt

Não impor “tank/healer/DPS” rigidamente, mas permitir que o gameplay naturalmente forme papéis:

- Warrior segura criaturas e recebe hits;
- Cleric cura e mantém buffs;
- Archer/Mage causam dano à distância;
- todos continuam relevantes para Shared XP.

Curar party member conta como participação ativa para Shared Experience.

---

# 17. Mapa e navegação de hunt

Criar mapas grandes conectados.

Tipos de área:

- cidade;
- estrada;
- hunt aberta;
- cavernas;
- dungeon;
- boss room;
- protection zone.

Cada hunt deve ser composta por:

- spawn zones;
- densidade de monstros;
- rotas circulares possíveis;
- gargalos;
- pontos seguros limitados;
- acesso/saída claros;
- risco proporcional ao loot e XP.

O objetivo é incentivar o jogador a aprender **rotas de hunt**, puxar grupos de monstros, controlar supplies e medir XP/h.

---

# 18. Protection Zones e battle lock

Criar Protection Zones:

- cidade/depot/templo;
- monstros não entram;
- jogador não inicia ataque hostil;
- treinamento e ações seguras permitidas conforme objeto.

Criar `battle_lock_until` após participação em combate.

Enquanto em battle lock:

- impedir logout instantâneo;
- impedir certas transições sensíveis;
- líder não pode ativar Shared Experience se a regra estiver configurada dessa forma.

Valor inicial configurável, não hardcoded.

---

# 19. Loot ownership

Servidor registra contribuição da luta.

Inicialmente:

- killer/party envolvida recebe janela exclusiva curta de loot;
- depois o corpse pode liberar conforme regra do servidor;
- para party, todos os membros participantes podem visualizar mensagem de loot;
- quick-loot respeita ownership.

Tudo configurável.

---

# 20. Data-driven definitions

Criar definições para:

- `VocationDefinition`
- `CharacterDefinition`
- `MonsterDefinition`
- `SpawnDefinition`
- `ItemDefinition`
- `WeaponDefinition`
- `ArmorDefinition`
- `TrainingItemDefinition`
- `SkillDefinition`
- `SpellDefinition`
- `LootTableDefinition`
- `QuestDefinition`
- `MapDefinition`
- `StaminaConfig`
- `PartyConfig`
- `CombatConfig`

Nenhuma regra de balanceamento importante deve ficar espalhada por scripts.

---

# 21. Assets e placeholders

Criar `AssetRegistry`.

Pastas:

```text
assets/
  characters/
  monsters/
  npcs/
  tiles/
  items/
  equipment/
  skills/
  effects/
  ui/
  placeholders/
```

Se asset específico não existir, retornar placeholder.

Exemplo:

- `characters/warrior.png` -> se ausente -> `placeholders/character.png`
- `monsters/goblin.png` -> se ausente -> `placeholders/monster.png`

Nunca interromper um sistema por falta de arte.

Criar `docs/ASSET_TODO.md` atualizado durante o desenvolvimento.

---

# 22. Interface mobile landscape

## Inferior esquerdo

- joystick virtual.

## Inferior direito

- ataque/target;
- 4–6 skills;
- potion rápida;
- botão contextual.

## Superior esquerdo

- HP;
- MP;
- XP;
- stamina compacta.

## Superior direito

- minimapa;
- menu;
- Battle List retrátil.

## Lateral

- Party List quando em party.

O centro da tela deve ficar o mais limpo possível.

---

# 23. Conteúdo inicial para validar o jogo inteiro

Criar placeholders para:

## Mapas

- 1 cidade;
- 2 hunts externas;
- 1 cave;
- 1 dungeon curta;
- 1 boss room.

## Monstros

- Rat
- Wolf
- Goblin
- Skeleton
- Orc
- Orc Chief

## NPCs

- Merchant
- Blacksmith
- Trainer
- Quest NPC

## Skills

Poucas por vocação, apenas o suficiente para testar:

- dano melee;
- ataque distância;
- spell single target;
- spell AoE;
- cura;
- buff.

## Itens

- armas de cada categoria;
- shield;
- armor;
- poções;
- training weapons;
- loot comum;
- itens de quest.

---

# 24. Rede e anti-cheat

Servidor valida obrigatoriamente:

- movimento;
- range;
- path;
- attack interval;
- skill cooldown;
- mana;
- target;
- skill gain;
- training charges;
- offline training elapsed time;
- Shared XP eligibility;
- loot;
- inventory;
- gold.

Cliente envia intenção, nunca resultado.

Exemplo:

CORRETO:

`UseSkillIntent(skill_id, target_id)`

ERRADO:

`DealDamage(target_id, 500)`

---

# 25. Estrutura sugerida

```text
project/
  client/
    scenes/
    scripts/
      input/
      player/
      combat/
      ui/
      network/
    ui/

  server/
    scripts/
      auth/
      world/
      combat/
      monsters/
      party/
      skills/
      training/
      loot/
      inventory/
      quests/
      persistence/
      network/

  shared/
    definitions/
    constants/
    protocol/

  assets/
  resources/
  tests/
  docs/
```

---

# 26. Serviços principais esperados

Criar componentes claros, por exemplo:

- `CombatService`
- `TargetService`
- `MonsterAIService`
- `SpawnService`
- `LootService`
- `HuntSessionService`
- `StaminaService`
- `SkillProgressionService`
- `TrainingService`
- `OfflineTrainingService`
- `PartyService`
- `SharedExperienceService`
- `InventoryService`
- `EquipmentService`
- `QuestService`
- `MapService`
- `PersistenceService`

Não transformar tudo em um único GameManager.

---

# 27. Testes obrigatórios

## Party

Testar:

- invite/join/leave;
- leader transfer;
- menor level exatamente 2/3 do maior = válido;
- abaixo de 2/3 = inválido;
- membro a 30 tiles = válido;
- a 31 tiles = inválido;
- contribuição nos últimos 120s = válida;
- contribuição expirada = shared inactive;
- retorno às condições = shared reativa;
- bônus por diversidade de vocação;
- divisão igual;
- stamina individual não aumenta XP dos outros.

## Skills

- skill correta recebe progresso;
- arma errada não treina skill errada;
- magic level cresce por mana válida;
- training weapon consome charges;
- treino para ao mover;
- offline training exige >10 min;
- offline training não ultrapassa 12h;
- progresso calculado no servidor.

## Hunt

- selecionar alvo;
- auto-attack por rounds;
- stand não persegue;
- chase persegue;
- range validado no servidor;
- corpse/loot server-side;
- respawn bloqueado com jogador próximo;
- respawn retorna quando área libera;
- Hunt Analyzer calcula XP/h, loot, supply e balance.

---

# 28. Ordem de implementação para Codex

O Codex deve construir o jogo inteiro, mas nesta ordem para reduzir retrabalho:

### Fase 0 — Fundação

- projeto Godot;
- pixel-perfect;
- 640×360 landscape;
- mapa placeholder;
- player 16×16;
- movimento;
- câmera.

### Fase 1 — Mundo

- mapas;
- colisão;
- protection zones;
- entidades;
- spawn system.

### Fase 2 — Rede

- cliente/servidor;
- conexão;
- spawn de jogador;
- sync de movimento;
- persistência mínima.

### Fase 3 — Hunt básica

- monsters;
- target;
- stand/chase;
- auto-attack;
- morte;
- respawn;
- corpse;
- loot.

### Fase 4 — Progressão

- level;
- XP;
- skills por uso;
- magic level;
- shielding;
- stamina.

### Fase 5 — Treino

- training dummy;
- exercise items;
- charges;
- offline training.

### Fase 6 — Party

- invite/join;
- party channel;
- party list;
- follow;
- Shared Experience completa;
- party hunt analyzer.

### Fase 7 — RPG systems

- inventory;
- equipment;
- shops;
- quests;
- classes;
- skills/spells;
- supplies.

### Fase 8 — Mobile UX

- joystick;
- target mobile;
- battle list;
- action buttons;
- quick loot;
- telas de inventário/character.

### Fase 9 — Conteúdo vertical slice

- cidade;
- hunts;
- cave;
- dungeon;
- boss;
- progressão completa testável.

### Fase 10 — Hardening

- testes;
- reconexão;
- edge cases;
- performance;
- segurança;
- logs;
- backups.

**O Codex não deve parar após uma fase apenas porque a próxima depende de arte. Deve usar placeholders e continuar.**

---

# 29. Instrução mestre para execução pelo Codex

Ao receber este documento:

1. leia tudo antes de alterar o projeto;
2. examine o repositório atual;
3. crie `docs/IMPLEMENTATION_STATUS.md`;
4. marque cada sistema como NOT_STARTED / IN_PROGRESS / DONE / BLOCKED;
5. não marque DONE sem teste mínimo;
6. implemente na ordem das fases;
7. após cada fase, execute testes e corrija erros;
8. mantenha o jogo executável durante todo o desenvolvimento;
9. não espere assets finais;
10. crie placeholders 16×16 quando necessário;
11. documente todo novo contrato de asset;
12. não crie quatro direções de sprite para personagens;
13. mantenha movimento físico 4 direções e visual lateral + flip;
14. preserve o servidor como autoridade;
15. mantenha balanceamento em arquivos/configs data-driven;
16. continue até existir um vertical slice multiplayer completo e jogável.

---

# 30. Referências pesquisadas — Tibia

Pesquisa realizada em 22/09/2026. Estas fontes foram usadas apenas para entender mecânicas e reproduzir a **lógica sistêmica**, não conteúdo, nomes, mapas ou assets proprietários.

1. Tibia — Support — Shared Experience  
   https://www.tibia.com/support/?entryid=91&subtopic=gethelp

2. Tibia — Game Guides — Combat / Party Mode / Shared Experience  
   https://www.tibia.com/gameguides/?section=combat&subtopic=manual

3. Tibia — Support — Offline Training  
   https://www.tibia.com/support/?entryid=178&subtopic=gethelp

4. Tibia — Game Guides — Characters / Skills / Stamina  
   https://www.tibia.com/gameguides/?section=characters&subtopic=manual

5. Tibia — News — Exercise Weapons / Training Dummies  
   https://www.tibia.com/news/?id=4577&subtopic=newsarchive

6. Tibia — Support — Stamina  
   https://www.tibia.com/support/?entryid=75&subtopic=gethelp

7. Tibia — Game Guides — Combat Controls / Stand While Fighting / Chase Opponent  
   https://www.tibia.com/gameguides/?section=interface&subtopic=manual

8. Tibia — Game Guides — World / Creature Respawn  
   https://www.tibia.com/gameguides/?section=world&subtopic=manual

9. Tibia — Game Guides — Interface / Party Hunt Analyser  
   https://www.tibia.com/gameguides/?section=interface&subtopic=manual

---

# 31. Regra final de identidade

O **Fe4r** é **inspirado nas mecânicas sistêmicas de Tibia**, especialmente no ritmo de hunt, progressão de skill por uso, party e combate target-based, mas deve possuir:

- mundo próprio;
- nomes próprios;
- classes próprias;
- monstros próprios;
- mapas próprios;
- arte própria;
- UI própria;
- balanceamento próprio;
- lore própria;
- marca e identidade próprias do **Fe4r**.

O objetivo é capturar a sensação de progressão e hunt, não reproduzir conteúdo protegido do jogo original.

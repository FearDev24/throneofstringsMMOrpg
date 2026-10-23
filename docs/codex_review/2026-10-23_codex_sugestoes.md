# Strings — sugestões de melhoria

Data: 23/10/2026. Revisão estática do repositório, como game-advisor. Nenhum servidor, cliente, teste de jogo, comando Git ou conexão de rede foi iniciado. Somente este relatório foi escrito. As referências de linha correspondem aos arquivos encontrados nesta revisão.

## As cinco mudanças que mais ajudariam

1. Fazer o valor dos drops corresponder ao que realmente pode ser vendido aos NPCs.
2. Explicar por que o saque rápido não recolheu nada, sem repetir um erro para cada corpo.
3. Trocar a repetição de avisos de falta de mana/munição por um estado claro de ataque interrompido.
4. Permitir reduzir ou desligar o tremor de câmera dos chefes, mantendo as marcações de perigo.
5. Reconhecer a contribuição de cura de maneira consistente no Bosstiário e nos objetivos de caça.

São melhorias do que já existe. Os itens da revisão de lançamento de 22/10 não foram reapresentados. O backlog e as decisões mais recentes foram usados para evitar sugerir novamente placas, canal de Ajuda, próximos objetivos ou missões de nível 12–19.

## Prioridades

Ordem por ganho em relação ao esforço, com intervenções pequenas primeiro. P = mudança localizada; M = vários caminhos e validação integrada; G = trabalho amplo. As estimativas não são compromissos de prazo.

| # | Área | Problema e evidência | Proposta concreta | Esforço | Impacto |
|---|---|---|---|---|---|
| 1 | Economia | Blightroot Maul vale 1.950 no analisador, mas não consta em nenhuma lista de compra de NPC. Dados: items.json, entrada blightroot_maul; loot_service.gd:155; npc_service.gd:230. | Definir compradores para o equipamento regional e distinguir valor estimado de venda efetiva quando o item só tiver mercado entre jogadores. | P | alto |
| 2 | Saque/UI | O filtro pula itens, mas o corpo ainda entra na contagem e pode produzir “Looted: nothing”; mochila cheia gera aviso dentro de cada corpo. loot_service.gd:139, :169, :224. | Consolidar o resultado da ação: recolhido, ignorado pelo filtro e sem espaço. | P | médio |
| 3 | Combate/áudio | Falta de munição ou mana tenta novamente após 1 s; cada falha renova o aviso por 3 s. combat_service.gd:177, :193, :210; game_hud.gd:1046. | Avisar uma vez ao entrar no estado, indicar a causa junto ao alvo e limpar automaticamente ao recuperar o recurso. | P | médio |
| 4 | Arte em movimento | Golpes e fases dos chefes sacodem a câmera, sem opção encontrada para reduzir a intensidade. boss_fx.gd:138, :145; world_view.gd:1187. | Preferência “Tremor da câmera: normal/reduzido/desligado”, aplicada somente ao deslocamento da câmera. | P | médio |
| 5 | Grupo/progressão | Curar pode dar participação na vitória, mas o Bosstiário incrementa somente os presentes em damage_by_player. boss_service.gd:170, :196, :203. O mesmo recorte limita mortes de missão/tarefa em combat_service.gd:343. | Reutilizar participantes válidos para o Bosstiário e definir crédito de suporte ativo para objetivos de mortes. | M | alto |

Os caminhos abreviados da tabela estão completos nas seções seguintes.

## Mapa do jogo e primeiros 30 minutos

O ciclo atual é sair de Hollowmere, caçar, recolher moedas e materiais, retornar para abastecer/vender, avançar missões e melhorar equipamento. Bestiário, tarefas da Cabana e forja acrescentam objetivos à mesma caçada; grupo e chefes acrescentam coordenação. Isso já oferece bastante conteúdo: o ganho mais imediato está na coerência entre ação, feedback e recompensa.

O começo previsto pelos dados passa pela chegada, Arauto e tutorial de oito passos: movimento, conversa, missão inicial, boneco, saque, equipamento, consumível/magia e Bestiário. Depois seguem Greenwood e as primeiras missões. Isso é um percurso esperado, não uma cronometragem: não foi jogado nesta revisão. Referências: docs/ONBOARDING.md, resources/data/onboarding.json e quests.json; resources/maps/town.json, saída leste para greenwood e spawn town_practice_yard.

O relatório agregado de playtest registra 30 personagens novos, primeira sessão mediana de 8,6 minutos e retorno de 17/30. Apenas 8/30 chegaram ao nível 10 (build/metrics/2026-10-21_0029/report.md:19, :20, :28). São números anteriores às mudanças de 22/10; não provam que um dos problemas abaixo causou abandono. Reforçam apenas a importância de evitar interrupções confusas no ciclo básico.

A progressão recebeu recalibrações explícitas em D-075/D-076 e novas missões em D-097. Não proponho aumentar XP por impressão ou comparar monstros somente por XP/HP: deslocamento, resistência, consumo e risco mudam o rendimento real. As entradas atuais incluem rat com 20 HP/5 XP, wolf com 45/14 e orc_chief com 4.200/6.400, cada um cumprindo um papel diferente.

## 1. Economia: o ouro mostrado precisa ter destino

**Constatação.** A interseção entre itens com value positivo e drops revelou 29 IDs sem comprador em resources/data/npcs.json. Isso não significa 29 itens inúteis: há munição, consumíveis e ingredientes de enigma. A inconsistência é valorizá-los automaticamente como saque monetizável sem esclarecer essa diferença.

Exemplo direto de equipamento: resources/data/items.json:209 define blightroot_maul com value 1950; a tabela blightroot_colossus em resources/data/loot_tables.json:260 o deixa cair com probabilidade 0,008. Nenhum NPC o lista em buys. O serviço recusa vendas fora dessa lista (server/scripts/npc/npc_service.gd:226), enquanto a coleta soma o valor integral (server/scripts/loot/loot_service.gd:155) e o saldo usa loot_value + gold_looted - supply_cost (server/scripts/hunt/hunt_stats.gd:76).

O mesmo ocorre com brackwater_bow, marshlight_wand e abbey_censer_rod, todos de valor 1.950, e drowned_warden_mail, de 1.400. Um drop de maul eleva o saldo estimado em 1.950, mas não rende essa quantia numa visita ao comerciante. Venda a outro jogador continua possível, sem preço ou liquidez garantidos.

**Proposta.** Começar pelos cinco equipamentos do pântano: atribuir compradores coerentes nos NPCs existentes, usando os valores já definidos. Revisar depois a família de Frayed Ruins. Para materiais destinados a enigmas, preservar sua utilidade e explicitar quando o valor é apenas estimativo. Não transformar automaticamente todos os 29 itens em produtos de loja. A distinção entre preço de compra e valor de venda já existe e deve ser mantida (D-063).

**Verificação futura.** Obter um maul, conferir o saldo da caça e vendê-lo pelo valor anunciado. Para um material sem comprador, a interface deve deixar claro que não há venda garantida. Verificar separadamente a entrada de ouro causada pela ampliação das listas de compra.

## 2. Saque: dizer o que ficou e por quê

**Constatação.** Em server/scripts/loot/loot_service.gd:139, itens não desejados são deixados no corpo. Em :229, o contador de corpos aumenta mesmo sem nenhum item recolhido; :233 informa “Looted: nothing”. Já a mochila cheia é anunciada dentro de _take (:169), chamada uma vez por corpo próximo. Não encontrei agregação dos motivos no retorno de quick_loot.

**Proposta.** Preservar o filtro, a coleta manual e a regra de recolher moedas. Ao terminar a ação, mostrar uma única mensagem, por exemplo: “Recolhido: 24 ouro. 3 pilhas ficaram pelo filtro; 2 ficaram por falta de espaço.” Quando tudo for filtrado, dizer isso diretamente. A contagem deve usar pilhas ou unidades com rótulo explícito.

Isso evita que o jogador confunda filtro configurado com comando quebrado, e evita uma sequência de avisos ao saquear uma sala cheia.

**Verificação futura.** Cobrir corpo vazio, tudo filtrado, mochila cheia e recolhimento parcial de vários corpos. Abrir a janela de saque deve continuar mostrando o restante atualizado, comportamento já presente em :225.

## 3. Combate: falta de recurso é um estado, não um novo erro por segundo

**Constatação.** server/scripts/combat/combat_service.gd:160 mantém a tentativa automática. Falhas por falta de munição (:193) ou mana (:210) retornam false e programam nova tentativa após 1.000 ms (:177), desde que alvo, alcance e linha de visão continuem válidos. GameHud.notify renova o mesmo toast por três segundos (client/scripts/ui/game_hud.gd:1046). O áudio reage a todo notice de erro (client/scripts/audio/audio_service.gd:104); o limitador padrão é 60 ms (:186), portanto não elimina avisos separados por um segundo.

**Proposta.** Emitir aviso e som ao mudar para “sem munição” ou “sem mana”. Manter a causa visível junto ao alvo/ataque enquanto durar; retomar automaticamente quando possível, como já ocorre. Nova tentativa manual pode repetir o aviso, mas a repetição automática não precisa ocupar o canal de mensagens.

**Verificação futura.** Ficar dez segundos sem recurso: um aviso inicial, estado persistente, nenhuma repetição sonora automática. Reabastecer deve limpar o estado e retomar os ataques. Trocar de alvo e de arma não pode deixar uma indicação antiga presa na tela.

## 4. Arte e legibilidade: controlar o tremor sem apagar o perigo

**Constatação.** client/scripts/world/boss_fx.gd aplica tremor em várias habilidades e fases. Exemplos: 2,5 px por 0,25 s no golpe frontal (:138) e 3 px por 0,4 s na ruptura (:145). world_view.gd:1187 aplica deslocamento aleatório arredondado à câmera. Não encontrei preferência de intensidade nos scripts de interface, cliente ou utilitários compartilhados pesquisados.

**Proposta.** Acrescentar três intensidades à interface existente: 100%, 35% e 0%. A opção deve afetar apenas camera.offset; marcas, contornos, nomes das habilidades, sons e tempos continuam iguais. É um ajuste visual localizado, sem redesenhar o estilo ou enfraquecer as pistas de combate.

**Leitura das imagens.** Foram abertas docs/launch/img/06_fortaleza.png, docs/art_review/img/33_barra_atalhos_v2.png e docs/art_review/img/26_pantano_grama.png. A Fortaleza já separa caminho, muralha e fontes de luz; a barra usa ícones e teclas claramente delimitados; o pântano apresenta uma revisão com chão mais calmo. Esses acertos merecem ser preservados. As capturas não demonstram desconforto com tremor: a existência e intensidade do efeito vêm do código, e o benefício da opção é uma hipótese de usabilidade a validar.

**Verificação futura.** Comparar a mesma habilidade nos três modos; as áreas perigosas precisam permanecer igualmente legíveis e ter o mesmo tempo de resposta.

## 5. Grupo: curar deve contar de maneira coerente

**Constatação.** Cura de um aliado em combate conta para Shared Experience (server/scripts/combat/combat_service.gd:321). Cura efetiva também alimenta a participação no chefe (:324). BossService.victors reconhece dano, cura e suporte (server/scripts/bosses/boss_service.gd:170), e esse conjunto é usado para vitória e passe (:196).

Entretanto, o Bosstiário percorre somente damage_by_player (:203). Um personagem que apenas curou pode conquistar a vitória e não ganhar a morte no Bosstiário. Em monstros comuns, missões, Bestiário e tarefas também são chamados somente no laço dos atacantes (server/scripts/combat/combat_service.gd:343). QuestService.on_kill (:178) e HuntService.on_kill (:276) não ampliam essa lista.

**Proposta.** Primeiro, usar os vencedores válidos já calculados para incrementar o Bosstiário uma vez por pessoa. Depois, aplicar uma regra explícita de suporte ativo aos objetivos de mortes comuns: mesmo grupo e mapa, proximidade e contribuição efetiva recente. Não basta estar no grupo. Manter os requisitos específicos do passe e não criar dano artificial só para obter crédito.

A mudança preserva o papel de suporte que o combate já reconhece e evita exigir que o curador encoste em todo inimigo apenas para atualizar tarefas. Ela altera progressão, por isso tem esforço M e precisa de mais cuidado que os ajustes de feedback.

**Verificação futura.** Dois participantes: um causa dano, outro somente cura de forma efetiva. Ambos recebem a vitória e o Bosstiário; um terceiro ausente ou inativo não recebe. Em caçadas comuns, validar missões, tarefas e Bestiário separadamente, sem duplicar contagens de quem curou e atacou.

## O que já está bom

- Tutorial com progresso validado no servidor e Recruit Cap garantido na etapa apropriada: a primeira coleta não depende de sorte (docs/ONBOARDING.md; server/scripts/loot/loot_service.gd:59).
- Shared Experience preserva a preferência quando o grupo fica temporariamente inelegível e reativa depois; não exige refazer a configuração (server/scripts/party/shared_experience_service.gd:59).
- Chefes usam marcações com preenchimento, contorno e cantos acima das criaturas; não dependem apenas de cor no chão (client/scripts/world/boss_fx.gd:93, :189).
- Saque manual ignora o filtro por intenção, e a janela aberta é atualizada depois da coleta rápida. Essas duas saídas devem continuar disponíveis.
- A identidade de bronze, pixel art e luz localizada já é consistente nas imagens examinadas. Não há evidência aqui que justifique substituir o estilo inteiro.
- O suporte já tem reconhecimento parcial no servidor. Corrigir os destinos da recompensa é mais coerente que criar outro sistema de participação.

## O que não consegui verificar

- Sensação real dos primeiros 30 minutos, combate, toque, latência ou conforto visual: nenhum cliente ou servidor foi executado, conforme o escopo.
- Estado publicado do beta. Código local e capturas históricas não confirmam o que está instalado nos aparelhos.
- Frequência dos cinco problemas entre jogadores. O relatório agregado de 21/10 é pequeno e anterior ao polimento recente; não atribuo causalidade a ele.
- Equilíbrio completo entre vocações, rentabilidade por hora ou duração das novas missões. Comparações estáticas de dados não substituem combate medido.
- Todas as telas e animações: foram inspecionadas visualmente três PNGs existentes; não foi feita auditoria quadro a quadro nem de todas as resoluções.
- Reprodução dinâmica dos problemas e testes das propostas. As constatações foram cruzadas entre funções, chamadas e dados; os cenários de validação acima são trabalho futuro.

Os arquivos de segredos de história, credenciais, chaves, certificados privados, saves e dados de tickets não foram abertos. A revisão não usou rede nem alterou arquivos do jogo.

Relatório: docs/codex_review/2026-10-23_codex_sugestoes.md

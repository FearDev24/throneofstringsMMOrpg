# Strings × Tibia — auditoria de referência

Data: 16/10/2026. Referência: cliente Tibia **15.32** (pacote `15.32.df7b29`), instalado em
`%LOCALAPPDATA%\Tibia`. Strings: branch `update-01-xp`, cliente 16 (publicado hoje).

Objetivo: usar o Tibia como referência de design, sem copiar nada dele, para decidir o que o
Strings deve evoluir.

## Fontes e marcações

Cada afirmação traz a sua fonte:

| Marca | Fonte | O que vale |
|---|---|---|
| **DOC** | Manual oficial em tibia.com/gameguides, seções Interface, Controls, Trading, Game Play. Lido em 16/10/2026. | Confirmado pela documentação oficial. |
| **OBS** | As 200 capturas automáticas do seu próprio cliente (pasta `screenshots`, fev. a ago. de 2026). | Observado no cliente. Essas capturas mostram só a área do mundo, sem as barras laterais. |
| **COD** | Código e dados do Strings, lidos diretamente nesta auditoria. | Confirmado no código. |
| **REA** | Evidência gerada pelo REA, somente sobre artefatos do Strings. | Investigado com REA. |
| **INF** | Dedução minha. | Inferido. Nada aqui é dado como confirmado. |

## 1. Diagnóstico do REA

- **Instalação:** `rea-agents` **6.5.0**, registrado como servidor MCP desta sessão. A skill
  `reverse-engineer-anything` está carregada.
- **Disponível:**
  - grafo e inventário de artefatos (`inspect_artifact`, `extract_artifact`);
  - análise .NET estática;
  - análise de JavaScript e Electron;
  - observação de páginas no navegador.
- **Indisponível:**
  - descompilação nativa: o Ghidra não está configurado (`GHIDRA_INSTALL_DIR` não definido; o
    Java 21 existe);
  - ferramentas de macOS, porque o computador é Windows.
- **Teste de conexão (real):** `open_binary` e `inspect_artifact` sobre
  `build/downloads/strings-windows.zip`.
  - Arquivo: SHA-256 `9242fd18…1752`.
  - Resultado: 3 arquivos inventariados, cobertura completa.
  - Evidências: `ev_2c4a33a4…` (inspeção) e `ev_67cabc32…` (resumo). A sessão foi fechada
    depois com `close_binary`.
- **Não foi aplicado ao Tibia.** O REA não abriu, não descompilou, não leu strings e não
  observou o `client.exe` nem os arquivos do Tibia. Dois motivos:
  1. O contrato de serviço da CipSoft proíbe descompilar, desmontar ou fazer engenharia reversa
     do cliente. O pedido condicionava o REA a uso "autorizado", e essa autorização não existe.
  2. O cliente traz o anti-cheat **BattlEye** (`bin/BattlEye`). Observar ou instrumentar o
     processo pode levar ao banimento da sua conta.

  Por isso a referência vem de documentação oficial e de observação normal do jogo, como o
  próprio pedido previa para esses casos.
- **O que foi visto do Tibia** (só a listagem de pastas e os metadados públicos de versão, sem
  abrir o conteúdo):
  - um launcher em Qt 6;
  - o cliente em `packages/Tibia/bin/client.exe` (39 MB), feito em Qt 6, QML e WebEngine;
  - as pastas `assets` (6.248 arquivos), `minimap` (2.158), `sounds` e `characterdata`.

  As pastas `conf` e `characterdata` não foram abertas, porque guardam dados da sua conta e dos
  seus personagens.
- **Para habilitar a descompilação nativa no futuro** (só em alvos permitidos, como o próprio
  Strings): instalar o Ghidra 12.1 e definir `GHIDRA_INSTALL_DIR`. Não alterei nenhuma
  configuração.

## 2. Inventário real do Strings (COD)

Conferido no protocolo (`shared/protocol/proto.gd`: todas as intenções `C_*`), nas janelas do
HUD e nos serviços do servidor.

| Área | O que existe |
|---|---|
| Movimento | 8 direções, com a diagonal mais lenta; clique para andar com A*; virar sem andar; seguir. Mapas ligados por escadas e teleportes. |
| Combate | Alvo com moldura animada; próximo alvo (Espaço/Tab); modos perseguir e parado; números de dano; ícones de condição; barra de 12 hotkeys no PC (6 no celular); mira de runas. |
| Caça | Analisador pessoal e de party (XP, dano causado e recebido, cura, loot com valor, suprimentos, divisão de lucro); loot rápido (F); lista de loot; Hunters' Lodge; tarefas semanais; lures e boxes. |
| Progressão | Níveis sem limite; skills pelo uso; treino offline; bestiário com charms; bosstiário; forja de tiers; conquistas; baú diário. |
| Itens | Inventário de 30 a 50 casas, sem peso; mochila separada (15 ou 30); ordenar; descartar; card do item com tiers, conjuntos e comparação. |
| Economia | Loja de NPC (×1 e ×10); mercado no depósito com estatísticas de 30 dias; banco; depósito; loja premium. |
| Social | Party com XP compartilhada; guildas; amigos (30). Chat com 3 canais: local, party, guilda. |
| Interface | Coluna direita e, quando cabe, coluna esquerda; janelas encaixáveis com tamanho salvo; minimapa; lista de batalha com filtros e 4 ordenações; janela Interface (texto e efeitos, também no PC desde a versão 16); atalhos I, K, J, H, P, M, G, B. |

## 3. O que o Tibia tem (DOC), resumido

- **Interface:**
  - colunas laterais em qualquer número;
  - janelas arrastáveis entre colunas, com posições salvas;
  - várias barras de ação de 50 botões, com conjuntos de hotkeys;
  - barra de cooldowns por grupo.
- **Analisadores (9):** Sessão, Loot, Suprimentos, Impacto, Dano recebido, XP, Rastreio de drop,
  Party e Cooldowns de chefes.
- **Minimapa:** zoom, andares, marcas com ícone e texto, névoa e mapa da Cyclopedia. Explorar
  áreas dá recompensas.
- **Lista de batalha:** filtros por grupo, 4 ordenações e listas secundárias. Listas de party e
  VIP.
- **Itens:** loot rápido de até 30 corpos; contêineres por categoria de loot; ordenação com modo
  manual; quantidade escolhida ao mover pilhas.
- **Comércio:**
  - com NPC: quantidade livre e pagamento pelo banco;
  - troca segura entre jogadores: os dois aceitam, até 100 itens;
  - mercado: taxa de 2,5%, 30 dias, anonimato e histórico de 600 ofertas.
- **Social:** mensagens privadas, canais, lista de ignorados e lista branca.
- **Sistemas extras:** casas, imbuing, Roda do Destino, Prey, bênçãos e montarias.

## 4. Comparações por área

As 53 linhas completas estão em `STRINGS_TIBIA_IMPLEMENTATION_ROADMAP.md` e
`STRINGS_TIBIA_MATRIX.csv`. Aqui vai a síntese de cada área.

- **Mecânicas e movimento:**
  - Equivalentes: SQM, diagonais, clique para andar e virar.
  - O Tibia empilha andares no mesmo mapa; o Strings usa mapas ligados. É uma decisão de
    projeto e não vale mudar.
- **Combate:**
  - Equivalente. O Strings tem uma vantagem: tecla de próximo alvo, que o manual do Tibia não
    documenta.
  - Faltam a barra de cooldowns por grupo e os arcos de vida e mana (OBS), que leem a vida sem
    tirar o olho do personagem.
- **Interface e menus:**
  - É a maior distância.
  - O Tibia deixa o jogador montar a tela: colunas, várias barras e conjuntos.
  - O Strings tem um layout bom, mas fixo.
  - Opções espalhadas por janelas diferentes.
- **Inventário:** sem peso por design, e assim fica. Faltam busca, filtro, escolha de quantidade
  ao mover e destino do loot por categoria.
- **Progressão:** praticamente completa. Imbuing e bênçãos ficam para depois, com decisão de
  economia. A Roda do Destino não vale o custo.
- **Hunts:** o Strings tem o equivalente (Lodge, semanais, lures). Falta só a variação aleatória
  do Prey, que é opcional.
- **Economia:** a falta real é a **troca segura entre jogadores**. A loja do NPC precisa de
  quantidade livre.
- **Multiplayer e social:** faltam **mensagens privadas e lista de ignorados**. O protótipo
  dessas duas funcionou. Também faltam canais de Ajuda e Comércio.
- **Arte (OBS):**
  - O Tibia lota os interiores de objetos (estátuas, tapetes, troféus, livros) e varia os pisos.
  - O Strings já tem profundidade em todo asset, mas as casas de Hollowmere são mais vazias.
  - A legibilidade do Tibia vem do contraste: pisos médios, objetos escuros com contorno e
    textos brancos com sombra. O Strings já segue isso com o contorno escuro do padrão de arte.

## 5. O que o Strings já faz bem

- Analisador quase no nível do Tibia, inclusive o de party com divisão de lucro.
- Forja, bestiário com charms e bosstiário.
- Loot rápido e lista de loot.
- Mercado com estatísticas.
- Números de dano com peso visual.
- Tecla de próximo alvo.
- Interface única para PC e celular.
- Servidor autoritativo em tudo.
- Regras próprias e coerentes: sem palavras mágicas, cosméticos sem poder, sem level cap.

## 6. O que precisa melhorar

- **Minimapa:** sem marcas, sem névoa e sem zoom.
- **Barra de ações:** uma linha só, sem conjuntos e sem barra de cooldowns por grupo.
- **Mochila e NPC:** sem busca nem filtros na mochila; compra no NPC só em ×1 e ×10.
- **Layout:** fixo, com opções espalhadas.
- **Analisador:** sem rastreio de drop, sem gráfico e sem histórico de sessões.

## 7. O que falta

- **Prioritário:** mensagens privadas; lista de ignorados; troca segura entre jogadores;
  mapa-múndi.
- **Depois:** canais de Ajuda e Comércio; casas; imbuing.

## 8. O que não vale a pena

- **Andares empilhados:** mudança profunda de mundo, sem ganho para o jogador.
- **Roda do Destino:** complexa e alheia à identidade do Strings.
- **PvP, skulls e guerras de guilda:** fora das regras atuais, só com decisão sua.
- **Palavras mágicas:** contra a regra D-077.
- **Peso por item:** o modelo de casas é mais simples no celular.

## 9. Protótipos de viabilidade (Etapa 9)

Os três estão desligados por padrão (`ProtoFlags`, `shared/util/proto_flags.gd`). Só funcionam
com `--proto=<nome>` no cliente ou no servidor, e o jogo publicado não passa essa flag.

| Protótipo | Área | O que prova | Resultado |
|---|---|---|---|
| `minimap` | Interface | Névoa que se abre ao andar; marcas com clique direito; zoom na roda do mouse. Tudo só no cliente, salvo por personagem e mapa num arquivo local. Não muda save nem servidor. | E2E no cliente real, 11 de 11: área revelada de 475 para 729 tiles, zoom de 2 para 3, 2 marcas, persistência depois de reabrir, remoção da marca. A névoa também esconde entidades. |
| `presets` | Qualidade de vida | Três conjuntos de barra por personagem, alternados com Ctrl+J. O conjunto 1 usa a chave salva de hoje, então nenhuma barra existente muda. | E2E 7 de 7: o conjunto 2 tem slots próprios, o 1 fica intacto e o 2 mantém a alteração. |
| `pm` | Sistema | Mensagem privada `@Nome`, decidida no servidor. Lista de ignorados guardada na conta: o ignorado não chega nem em privado nem no chat local, e o remetente não fica sabendo. | Unidade 3 de 3 (15 verificações). E2E com dois jogadores 7 de 7: chega; depois de ignorar, não chega. |

Os três cumprem os oito critérios pedidos:
1. são possíveis;
2. usam a arquitetura existente: o minimapa, o arquivo da barra, o chat e o serviço de amigos;
3. não duplicam nenhum serviço;
4. não dependem de movimento;
5. respeitam o multiplayer, porque o servidor decide;
6. não mudam saves de forma destrutiva: só arquivos locais e um campo novo e opcional na conta;
7. são pequenos e testados;
8. o ganho é visível.

A suíte completa passou com os protótipos no código: 609 testes, 38.469 verificações, 0 falhas.

## 10. Limitações desta auditoria

- **Fonte do Tibia:** os detalhes vêm do manual, sem execução. Comportamentos não documentados
  (tempos de passo, IA de criaturas, fórmulas) não foram verificados e não estão afirmados.
- **Barras laterais:** as capturas do cliente mostram só o mundo, então a organização das barras
  laterais vem do manual.
- **Pontos a confirmar no Strings:** dois itens da matriz estão marcados "a verificar", o
  histórico do mercado e a quantidade em `C_INV_MOVE`.
- **Cobertura do REA:** não cobre o Tibia, pelos motivos da seção 1.

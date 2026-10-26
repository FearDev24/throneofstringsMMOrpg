# Strings — Throne of Strings MMORPG

**MMORPG 2D com visão de cima, pixel art e foco em exploração, caçadas e evolução de personagens.** Desenvolvido em **Godot e GDScript**, com controles para Android em modo paisagem e suporte a teclado e mouse no desktop.

O jogador começa em Hollowmere, escolhe uma vocação e explora florestas, cavernas, ruínas e masmorras. A progressão combina experiência, habilidades que evoluem pelo uso, equipamentos, missões e atividades em grupo.

> **Em desenvolvimento ativo.** Este README descreve os sistemas presentes no código e nos dados do projeto. Conteúdo, balanceamento e interface continuam em evolução; a existência dos sistemas não representa uma versão final publicada.

## O que o projeto tem

### Combate e vocações

| Vocação | Estilo de jogo |
|---|---|
| **Warrior** | Combate corpo a corpo, armas físicas e defesa com escudo. |
| **Archer** | Ataques à distância, munição e posicionamento. |
| **Mage** | Magias ofensivas e dano elemental. |
| **Cleric** | Cura, suporte e combate mágico. |

- Seleção de alvo, ataques automáticos em rodadas e modos de perseguir ou permanecer parado.
- Magias com alcance, custo de mana, recarga, áreas de efeito, cura e buffs.
- Livro de magias, barra com seis atalhos, runas e poções.
- Monstros com inteligência artificial, perseguição, retorno à área de origem e reaparecimento.
- Chefes, resistências elementais, corpos com loot e coleta rápida.
- Zonas de proteção. O PvP está desativado na configuração atual.

### Evolução do personagem

- Níveis e experiência, com atributos e progressão por vocação.
- Habilidades que aumentam com o uso: Sword, Axe, Club, Distance, Shielding e Magic Level.
- Treinamento com bonecos e itens de treino, além de treinamento offline.
- Stamina com recuperação e modificadores de experiência.
- Bestiário e charms associados às criaturas.
- Conquistas, recompensas diárias, atividades de caça e objetivos semanais.
- Tutorial guiado, dicas iniciais e janela de ajuda integrada.

### Mundo, exploração e missões

O mundo inclui **Hollowmere**, **Greenwood**, **Bramble Hills**, **Mirefen Verge**, **Frostfen Reach** e **Sunscar Wastes**, além de cavernas, esgotos, ruínas e fortalezas.

- Mapas conectados por portais, com colisões, NPCs, objetos interativos e áreas de spawn.
- Missões de combate, coleta e exploração.
- Masmorras com rotas de caça, pistas, puzzles, atalhos e acesso a chefes.
- Diálogos, comerciantes, ferreiro e serviços de treinamento.
- Trilha sonora, sons de ambiente e efeitos sonoros.
- Interface em **português brasileiro e inglês**; nomes próprios do conteúdo permanecem em inglês.

### Inventário e economia

- Inventário, mochilas, equipamentos, consumíveis e depósito pessoal.
- Itens com raridades, conjuntos e bônus.
- Compra e venda com NPCs, moedas e banco.
- Mercado entre jogadores com ofertas de compra e venda, taxas e entregas.
- Trocas diretas entre jogadores.
- **Weaver's Anvil:** forja com tiers e efeitos especiais para equipamentos.
- Sistemas de outfits, cosméticos, pets, loja, Premium Time e passe de batalha. As regras da loja estão descritas em [STORE.md](docs/STORE.md).

### Recursos multiplayer

- Cadastro, login, criação de personagens e persistência de progresso.
- Grupos com convites, liderança, acompanhamento de membros e experiência compartilhada.
- **Hunt Analyzer** individual e de grupo para acompanhar o desempenho das caçadas.
- Guildas com cargos, convites, liderança e canal de conversa.
- Lista de amigos e chat.
- Reconexão e recuperação de estado de sessão.
- Ferramentas administrativas, moderação e tickets de suporte.

## Arquitetura

O jogo utiliza um **servidor autoritativo**: o cliente envia intenções, como mover, atacar ou usar um item, e o servidor valida e executa as ações. Combate, recompensas, inventário e progressão são calculados no servidor.

```text
Cliente Godot                  Servidor Godot headless
Interface, controles    ENet    Validação de ações
Renderização            <-->   Mundo, combate e progressão
Estado recebido                Persistência e replicação
             \                 /
              Dados e protocolo compartilhados
```

| Componente | Implementação |
|---|---|
| Engine e linguagem | Godot 4.7 / GDScript; scripts locais configurados para 4.7.1 |
| Renderização | 2D, GL Compatibility, resolução-base de 640 × 360 |
| Rede | ENet; porta UDP padrão 7878 |
| Simulação | Tick configurado em 50 ms |
| Conteúdo | Arquivos JSON para itens, criaturas, magias, missões, mapas e balanceamento |
| Persistência | Arquivos JSON, gravação atômica, backups e recuperação |
| Replicação | Filtragem por área de interesse e atualizações de estado |
| Ferramentas auxiliares | PowerShell, Python e scripts Godot |

Há validação de ações e limites de mensagens no servidor, tratamento de autenticação e ferramentas de logs e monitoramento. Consulte [Arquitetura](docs/ARCHITECTURE.md), [Protocolo de rede](docs/NETWORK_PROTOCOL.md) e [Segurança](docs/SECURITY.md) para detalhes e limites.

## Como executar localmente

### Requisitos

- Godot compatível com o projeto. Os scripts procuram **Godot 4.7.1**, permitem configurar `FE4R_GODOT` e também procuram `godot` no PATH.
- PowerShell para usar os scripts auxiliares no Windows.
- Para exportar Android: templates de exportação correspondentes à engine, Android SDK e JDK configurados.

Abra `project.godot` no editor para importar os recursos. Se necessário, informe o executável do Godot no terminal:

```powershell
$env:FE4R_GODOT = "C:\caminho\Godot_v4.7.1-stable_win64_console.exe"
```

Na raiz do projeto, inicie o servidor:

```powershell
.\tools\run_server.ps1
```

Em outro terminal, abra o cliente:

```powershell
.\tools\run_client.ps1
```

Para uma sessão de desenvolvimento com servidor e dois clientes:

```powershell
.\tools\run_two_clients.ps1
```

Também é possível iniciar diretamente pelo Godot:

```bash
godot --headless --path . -- --server --port=7878
godot --path . -- --client --host=127.0.0.1 --port=7878
```

O script padrão do servidor facilita testes locais e dispensa a confirmação de e-mail. Para executar sem o modo de desenvolvimento, use `-NoDev` e siga a [documentação de servidor](docs/LOCAL_SERVER.md).

## Controles

| Ação | Desktop | Touch |
|---|---|---|
| Movimentar | WASD ou setas | Joystick virtual |
| Movimento diagonal | Q, E, Z, C ou teclado numérico | Joystick virtual |
| Selecionar alvo | Espaço / Tab | ATK ou toque na criatura |
| Usar magias | 1–6 | Barra de magias |
| Abrir livro de magias | B | Menu → Spellbook |
| Usar poções de vida / mana | F1 / F2 | HP / MP |
| Coletar loot próximo | F | LOOT |
| Interagir | R | USE |
| Alternar perseguição | X | CHASE |
| Parar ataque / acompanhamento | Esc | STOP |
| Ajuda e Codex | G | Menu → Help & Codex |

## Ferramentas de criação

O repositório inclui um **editor de mapas próprio**, com pintura de terrenos, posicionamento de portais, monstros, NPCs, decoração e telhados.

```bash
godot --path . res://editor/map_editor.tscn
```

Também há ferramentas para produção de sprites, geração de conteúdo, balanceamento e geração da wiki. Consulte [Editor de mapas](docs/MAP_EDITOR.md), [Padrão de arte](docs/ART_STANDARD.md) e [Formatos de dados](docs/DATA_FORMATS.md).

## Testes e exportação

```powershell
# Testes unitários
.\tools\run_tests.ps1

# Integração com servidor real e clientes de rede
.\tools\run_integration.ps1

# APK Android de desenvolvimento
.\tools\build_android.ps1
```

O projeto contém testes unitários, de integração e cenários ponta a ponta. As instruções estão em [TESTING.md](docs/TESTING.md). A geração do APK e a configuração do emulador estão em [ANDROID_BUILD.md](docs/ANDROID_BUILD.md).

## Site e infraestrutura

Além do jogo, o repositório contém:

- **`site/`**: site com download, cadastro, status do servidor e links para a wiki.
- **`wiki/`**: documentação de conteúdo para jogadores.
- **`deploy/`**: arquivos de implantação com Caddy e systemd.
- API HTTP do servidor para integração com o site.
- Rotinas e documentação de backups, reinício, métricas e monitoramento.

Esses arquivos compõem a infraestrutura do projeto; sua presença não garante que um servidor público esteja disponível. Veja [WEBSITE.md](docs/WEBSITE.md).

## Estrutura do repositório

```text
client/          Cliente, interface, controles e renderização
server/          Simulação autoritativa, serviços e persistência
shared/          Protocolo, definições e utilitários compartilhados
resources/data/  Conteúdo e configurações em JSON
resources/maps/  Mapas e metadados
resources/i18n/  Tradução da interface
assets/          Recursos visuais e sonoros
art_src/         Fontes de produção de arte
editor/          Editor de mapas
tests/          Testes unitários, integração e ponta a ponta
tools/          Scripts de execução, criação, testes e build
docs/           Documentação técnica e guias
site/           Site do projeto
wiki/           Wiki gerada
deploy/         Configuração de implantação
```

## Documentação para explorar o projeto

- [Arquitetura](docs/ARCHITECTURE.md) e [histórico de decisões](docs/DECISIONS.md).
- [Missões](docs/QUESTS.md), [criaturas](docs/MONSTERS.md), [chefes](docs/BOSSES.md) e [masmorras](docs/DUNGEONS.md).
- [Itens](docs/ITEMS.md), [forja](docs/FORGE.md), [mercado](docs/MARKET.md) e [guildas](docs/GUILDS.md).
- [Tutorial inicial](docs/ONBOARDING.md) e [guias para jogadores](docs/guides/README.md).

Desenvolvido por [FearDev24](https://github.com/FearDev24).

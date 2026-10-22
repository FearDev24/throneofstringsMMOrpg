# Revisão pré-lançamento — Strings (22/10/2026)

Revisão feita pelo conselheiro de lançamento. **Só sugestões:** nenhum código, dado, arte ou mapa
do jogo foi alterado, nada foi enviado ao servidor.

**De onde vem cada afirmação:**

- **Cliente real:**
  - capturas das rodadas de polimento (`%LOCALAPPDATA%\StringsE2E\out\e2e_newbie`, `e2e_newbie_m`, `e2e_round5`, `e2e_round7`);
  - uma captura nova de cenas limpas (`e2e_launch`, `tests/e2e/scene_e2e.gd`, servidor de teste);
  - as imagens usadas aqui estão em `img/`.
- **Métricas:** `build/metrics/2026-10-21_0029/` (relatório, CSVs e os eventos brutos, que reli por personagem).
- **Dados e código:** `resources/data/*.json`, `server/scripts/**`, `client/scripts/**`, `site/`, `wiki/`.
- **Documentos:** `docs/DECISIONS.md` (até a D-094), `docs/POLISH_BACKLOG.md`, `docs/ui_polish/2026-10-21_ui_audit.md`, `docs/tibia_reference/*`, `docs/STORE.md`, `docs/SECURITY.md`, `docs/BACKUPS.md`.
- **Testes:** `tools/run_tests.ps1` rodado hoje: **639 testes, 38.993 verificações, 0 falhas**.
- **Site no ar:** só leitura, com `curl`. O site, a wiki e o `/api/status` respondem, com o build 16 e 0 jogadores online na hora.

---

## Resumo

O Strings já tem cara de jogo, não de protótipo:

- o mundo é bonito e coerente (`img/09_cena_cidade.png`, `img/10_cena_pantano.png`, `img/11_cena_fortaleza.png`);
- a interface passou por 8 rodadas de polimento;
- o servidor é autoritativo, com 639 testes verdes;
- há masmorras com enigmas e chefes com mecânicas de verdade;
- existem os sistemas que um fã de Tibia espera: bestiário, tarefas, forja, mercado, troca, party e guilda.

**O que ainda não está pronto para lançar não é o jogo, é o que fica em volta dele:**

- o login manda a senha sem criptografia;
- não há ban nem mute;
- os backups ficam na mesma máquina;
- não há política de privacidade;
- não existe um plano escrito para o reset do beta (que hoje apagaria as recompensas do passe beta).

Dentro do jogo, o maior problema é o **começo**:

- 30% dos personagens novos não chegam ao nível 2 e 53% não chegam ao 5;
- o Capítulo I termina por volta do nível 3 sem apontar o próximo passo;
- entre os níveis 12 e 20 quase não há missões.

Com cerca de dois meses, dá para resolver tudo isso. O reset ajuda: no lançamento todos começam do
nível 1, então o começo importa mais que o fim do jogo.

| Área | Nota (1–5) | Por quê |
|---|---|---|
| 1. Primeiros 10 minutos | 3 | A chegada, o Arauto e o tutorial de 8 passos são bons. Mas 30% param antes do nível 2, o novato vê 21 botões e o Capítulo I acaba sem dizer para onde ir. |
| 2. Ciclos de retenção | 3 | Há baú diário, tarefas e quadro semanal, bestiário e charms, bosstiário e passe. Mas há só 26 conquistas, o passe só é alcançável perto do nível 45+, e nada disso foi medido ainda (eventos não publicados). |
| 3. Conteúdo e ritmo | 3 | São 22 mapas e duas masmorras completas. Mas faltam missões entre os níveis 12 e 20, a história principal está pausada no nível 14 e 10 lendários vêm só de chefes fechados. |
| 4. Interface e arte | 4 | O estilo de bronze é consistente e o mundo é bonito e iluminado. Faltam: o menu do novato, um diálogo cortado no layout de celular e um teste num celular de verdade. |
| 5. Social | 3 | Há party, guilda, amigos, mensagem privada, troca segura e mercado (parte ainda não publicada). Mas não há canal global nem de ajuda, e com 15 jogadores por dia ninguém se encontra. |
| 6. Loja e monetização | 3 | É justa e diz isso na tela (`img/05_loja.png`). Mas não há compra real, o Premium sai de graça todo dia pela pausa do patrocinador e a arma de treino 25% mais rápida é zona cinzenta. |
| 7. Apresentação | 2 | O site e a wiki em português são bons. Mas o logo tem 110×30 px, o domínio é duckdns, não há loja do Google Play, as notas de atualização param em 14/10 e o vídeo promocional mostra chefes hoje fechados. |
| 8. Técnico | 3 | Há testes verdes, backups por hora, watchdog e teste de restauração. Mas a senha vai em texto puro, os backups não saem da VM, o PBKDF2 tem 20 mil rodadas e não há relatório de erros do cliente. |
| 9. Live-ops e comunidade | 2 | Há anúncios no Discord, tickets e `/bc` e `/kick`. Mas não há ban, mute nem renomear, não há ferramenta de evento e não existe plano de reset nem de lançamento escrito. |

---

## Bloqueadores de lançamento

O que precisa estar resolvido antes de abrir o servidor oficial.

### B1. A senha viaja sem criptografia no login do jogo

- **Evidência:**
  - `client/scripts/game_client.gd` (linhas 849–884) envia `{"account", "password"}` pelo ENet (UDP);
  - não existe DTLS no código (busca por `dtls` em `client/`, `server/` e `shared/`: nada);
  - o próprio `docs/SECURITY.md`, na "Layer 3 (before the server goes public): pending", lista "Transport encryption (DTLS)".
- **Risco:** num Wi-Fi público a senha pode ser lida. Muita gente usa a mesma senha em outros lugares.
- **Caminho mais curto:**
  1. O jogo faz o login pelo `/api` do site, que já é HTTPS pelo Caddy e já tem login e bloqueio (`web_api.gd`), e recebe um token de uso único e curto.
  2. Entra no servidor do jogo só com esse token.
- **Alternativa:** ativar o DTLS do Godot com um certificado.

### B2. Não há como banir, silenciar ou renomear

- **Evidência:**
  - os comandos de GM são `/kick`, `/bc` etc. (`docs/GM.md`);
  - não há nada de ban, mute ou rename em `server/` (busca por `ban`, `mute`, `rename`, `suspend`: nada);
  - os nomes de personagem só barram nomes reservados de staff (`gm_security.gd`); não há filtro de palavrões.
- **Risco:** com mensagens privadas, troca e mercado (D-093), um único jogador mal-intencionado no dia do lançamento não pode ser parado. O `/kick` só o desconecta.
- **Mínimo:**
  - `/ban <conta> <horas> <motivo>` e `/mute <personagem> <minutos>`, gravados na conta e checados no login e no chat;
  - `/rename <personagem> <novo>` para nomes ofensivos;
  - um registro de quem aplicou.

### B3. Não existe plano do reset, e o passe beta promete recompensas que o reset apagaria

- **Evidência:**
  - o passe "beta1" acaba em 21/12/2026 e dá mascote e asas presos ao personagem (`resources/data/battle_pass.json`, D-094);
  - o dono planeja apagar contas e personagens no lançamento;
  - o código não tem nada de reset nem de "levar para o lançamento" (busca por `wipe`, `carry over`, `founder`: nada);
  - o `docs/STORE.md`, decisão 6, ainda pergunta o que fazer com os Carretéis do beta.
- **Risco:** quem jogar o beta para ganhar asas e perder tudo no lançamento se sente enganado, e são exatamente os jogadores mais fiéis.
- **Decidir antes de publicar o passe:**
  1. O que sobrevive ao reset: sugiro manter as **contas** (login, e-mail, Carretéis) e apagar os **personagens**.
  2. As recompensas do passe beta viram um **direito da conta**: uma lista `beta_rewards` na conta, resgatável por qualquer personagem novo depois do lançamento.
  3. Um roteiro escrito do dia do reset: parar o servidor, arquivar `/var/lib/strings`, manter `security/`, rodar o script de reset e conferir.
  4. Escrever "suas recompensas do beta ficam com a sua conta no lançamento" na janela do Passe e no site.

### B4. Os backups não saem da máquina

- **Evidência:**
  - `docs/BACKUPS.md`: as cópias da inicialização e as de hora em hora vão para `/var/lib/strings_backups/`, na mesma VM;
  - não há nenhuma cópia externa no `deploy/` (busca por `rclone`, `s3`, `offsite`: nada).
- **Risco:** se o disco ou a conta da nuvem tiverem problema, todas as contas se perdem de uma vez.
- **Mínimo:** uma cópia diária, criptografada, para fora da VM (armazenamento de objetos da própria nuvem ou um drive). Em seguida, repetir o teste de restauração a partir dessa cópia.

### B5. Não há política de privacidade, termos de uso nem exclusão de conta

- **Evidência:** nenhuma página de privacidade ou termos em `site/` ou `wiki/`. O site pede e-mail no cadastro (`site/index.html`), e o `web_api.gd` não tem rota de exclusão de conta.
- **Risco:**
  - a LGPD exige dizer o que se guarda e permitir apagar;
  - o Google Play exige um link de política de privacidade e, para apps com conta, um caminho para excluir a conta;
  - qualquer compra com dinheiro real vai exigir termos.
- **Mínimo:**
  - duas páginas curtas em português no site (Privacidade e Termos);
  - um botão "Excluir minha conta" em Minha conta.

---

## Top 10 sugestões

Ordenadas por impacto no lançamento dividido pelo esforço. **Esforço:** P = horas, M = um dia, G = vários dias.

### 1. Publicar a build local no beta agora (D-093, D-094, rodadas 4–8)

- **O quê:** levar ao servidor beta o que já está pronto e testado: troca, mensagens privadas, mapa-múndi, passe, mascotes, métricas novas e polimento.
- **Por quê:**
  - Sem isso, não há dados para decidir o lançamento: o `dashboard/systems.csv` está todo em zero (nenhum evento de baú, tarefa, chefe ou passe).
  - O `dashboard/deaths.csv` mostra todas as 14 mortes como "town", por causa do erro de registro corrigido na D-094 e ainda não publicado.
  - O passe termina em 21/12. Cada semana sem publicar tira uma semana de quem tenta as 30 vitórias.
- **Como:**
  1. Decidir antes o B3 (o texto do passe sobre o reset).
  2. Aprovar visualmente as asas do passe (decisão pendente). Elas aparecem na janela do Passe (`img/04_passe.png`).
  3. Publicar pelo procedimento normal, quando o dono mandar.
- **Esforço:** P · **Impacto:** alto.

### 2. Fazer a ponte do fim do Capítulo I para o próximo objetivo

- **O quê:** quando *The First Threads* termina, o jogador recebe um próximo passo claro.
- **Por quê:**
  - A última fala do Arauto é "Rest. When you are ready, we will follow this thread further." e não aponta ninguém (`quests.json`, `first_threads`).
  - O rastreador só segue missões do tipo `story` (D-083); a cadeia principal (`loose_threads_1..6`) começa com a Warden Elsa e nada leva o jogador até ela.
  - No funil, os personagens caem de 16 para 9 entre os níveis 5 e 10 (`funnel.csv`).
- **Como:**
  1. Acrescentar à fala final do Arauto: "Warden Elsa, near the fountain, has seen tracks like these…".
  2. Fazer o rastreador seguir também a cadeia `main` enquanto o personagem estiver abaixo do nível 15.
  3. Quando o rastreador ficar vazio, mostrar uma linha "Próximo objetivo", com a missão disponível mais baixa ou a área de caça do nível.
- **Esforço:** P a M · **Impacto:** alto.

### 3. Placas de nível nas saídas da cidade e um caminho seguro para o nível 1

- **O quê:** dizer na saída de Hollowmere para onde cada estrada leva e para qual nível.
- **Por quê:**
  - Nos eventos brutos, 8 dos 30 personagens novos foram primeiro às Bramble Hills (saída sul), e não ao Greenwood (leste), para onde a história manda.
  - Um guerreiro novo morreu 3 vezes para Goblins nos níveis 1 e 2 e não voltou.
  - Seis dos que pararam no nível 4 ou abaixo estiveram nas Bramble Hills.
- **Como:**
  1. Uma placa (o decor `signpost` já existe) em cada portão: "Greenwood — níveis 1–8" e "Bramble Hills — níveis 8+".
  2. A Guide Wren menciona o portão leste na fala do fim do tutorial (onde já diz "Greenwood lies east").
  3. Se preciso, afastar o primeiro grupo de goblins da entrada sul.
- **Esforço:** P · **Impacto:** alto.

### 4. Um canal global de Ajuda e um aviso de "procurando grupo"

- **O quê:** um canal que todos online leem, para perguntas e para formar grupos.
- **Por quê:**
  - O chat só tem local, party e guilda (`server/scripts/chat/chat_service.gd`, linha 3).
  - Com no máximo 15 jogadores por dia (`daily.csv`), espalhados em 22 mapas, quem está sozinho não vê ninguém.
  - As masmorras e chefes pedem grupo (a Matriarca é calculada para 4 jogadores de nível 48, D-089).
  - A matriz Tibia já marca o canal de Ajuda como P1 (linha 39).
- **Como:**
  - canal "Ajuda" com limite de frequência (1 mensagem a cada 30 s) e respeito à lista de ignorados;
  - comando "/lfg Orc Chief" que publica "Bram (nível 25, Warrior) procura grupo para Orc Chief" no canal;
  - os GMs podem silenciar (depende do B2).
- **Esforço:** M · **Impacto:** alto.

### 5. Menu do novato mais simples

- **O quê:** no PC, um personagem de nível 1 vê 21 botões (Equipar, Bolsa, Ficha, Magias, Missões, Caça, Grupo, Batalha, Feras, Teclas, Menu, Ajuda, Chefes, Diário, Passe, Mascotes, Prêmios, Guilda, Amigos, Ideias, Loja).
- **Por quê:** é a primeira tela depois da chegada (`img/01_novato_pc_11s.png`). Dez desses botões não servem para nada nos primeiros 30 minutos e competem com o cartão do tutorial.
- **Como:**
  - até o fim do tutorial, mostrar só Equipar, Bolsa, Magias, Missões, Ajuda e Menu;
  - os outros botões aparecem com um brilho curto quando ficam úteis: Chefes no nível 20, Passe e Mascotes ao entrar na primeira masmorra, Guilda no nível 10;
  - Ideias e Loja ficam sempre.
- **Esforço:** M · **Impacto:** médio a alto.

### 6. Fechar o buraco de missões entre os níveis 12 e 20

- **O quê:** de 3 a 5 missões para essa faixa.
- **Por quê:** pelo `level_req` em `quests.json`:
  - depois de *The Stone in the Sand* (nível 11), a próxima missão nova é *Smoke Over the Brambles* (nível 20);
  - *The Thread in the Ice* (nível 14) está pausada com o Hoarfrost Wyrm (D-085);
  - *The Weaver's Robe* depende dela e hoje não pode ser feita;
  - as mortes dessa faixa são para o Hollow Wraith, nos níveis 11 a 13 (4 das 14 mortes);
  - a história principal termina hoje sem conclusão.
- **Como:**
  1. Usar áreas que já existem: Frostfen Reach, Sunscar Wastes e Mossy Cave.
  2. Um fecho provisório para a cadeia principal no nível 14: o eremita aponta a Fortaleza Orc, em vez do Wyrm, até a masmorra do Wyrm existir.
  3. Abrir *Whispers in the Fen* no nível 18, que é onde o Mirefen Verge começa (D-089).
- **Esforço:** M · **Impacto:** alto.

### 7. Uma vitrine de lançamento: domínio, logo, ícone, loja e vídeo

- **O quê:** o que um desconhecido vê antes de baixar.
- **Por quê:**
  - O endereço é `stringsmmo.duckdns.org` (DNS grátis), o que passa pouca confiança e depende de um serviço de terceiros.
  - O logo tem 110×30 px (`assets/ui/logo.png`).
  - O ícone tem 192×192 px; o Google Play pede 512×512 e uma arte de 1024×500.
  - O Android é instalado por APK de fora da loja ("permita a instalação de apps desta fonte", `site/index.html`), e o Windows é um ZIP sem assinatura.
  - O vídeo promocional (`build/promo/*.mp4`, de 08/10) mostra o Hoarfrost Wyrm e o Unspooler, chefes hoje fechados, e é anterior à Fortaleza, ao Pântano e ao Art Pass 3.1.
  - Os links de YouTube e Instagram estão vazios (`site/config.js`).
- **Como:**
  1. Registrar um domínio próprio (.com ou .com.br) e apontá-lo para o mesmo Caddy.
  2. Desenhar um logo grande em pixel art com o motivo do fio.
  3. Gerar o ícone de 512 px.
  4. Abrir uma ficha no Google Play (teste fechado primeiro) com a chave de upload.
  5. Gravar de novo o vídeo pelo `docs/PROMO.md` com a Fortaleza, o Santuário e o Orc Chief com as marcas.
  6. Pôr o vídeo e quatro capturas na página inicial; as cenas limpas em `img/09–11` servem de base.
- **Esforço:** G (em partes pequenas) · **Impacto:** alto.

### 8. Notas de atualização em dia, no site e no jogo

- **O quê:** publicar o que mudou desde 14/10.
- **Por quê:**
  - A página Atualizações da wiki, no ar, tem como entrada mais nova "14 OUT 2026" (Orc Chief).
  - O Update 3.0 (Pântano e Santuário, publicado em 16/10) não aparece lá.
  - O "O que há de novo" do jogo (`whats_new.json`) termina no Update 2.0.
  - Quem volta não fica sabendo que existe uma masmorra nova.
- **Como:**
  - escrever as entradas 3.0, 3.1 e a da próxima publicação (troca, mensagens, passe, mascotes);
  - a partir de agora, uma nota por publicação, sempre junto do deploy.
- **Esforço:** P · **Impacto:** médio.

### 9. Ferramenta de evento e um calendário para as primeiras 4 semanas

- **O quê:** um comando de GM que liga por X horas um bônus de experiência ou de saque, anunciado no jogo e no Discord.
- **Por quê:**
  - Não existe nenhum multiplicador de evento no servidor (busca por `event`, `double_xp`, `xp_rate`: nada).
  - Os anúncios do Discord já funcionam (`docs/DISCORD.md`).
  - A sessão típica caiu de cerca de 44 para cerca de 7 minutos depois da primeira semana (`daily.csv`). Eventos são o jeito barato de trazer gente de volta num dia marcado.
- **Como:**
  1. `/event xp 1.5 48h` e `/event loot 1.25 24h`, gravados no servidor e anunciados pelo `announce_service`.
  2. Um calendário simples: semana 1 com XP em dobro no fim de semana, semana 2 com o Orc Chief em destaque, semana 3 com um torneio de tarefas da Cabana.
- **Esforço:** M · **Impacto:** médio a alto.

### 10. Medir antes de lançar: celular real, teste de carga e erros do cliente

- **O quê:** três verificações que hoje não existem.
- **Por quê:**
  - O Art Pass 3.1 e as rodadas 4–8 não foram vistos num celular (D-090 e item 50 do backlog: "needs a real phone").
  - O teste de carga é da D-043, antes da Fortaleza, do Pântano e dos chefes com mecânicas.
  - O cliente não envia erros ao servidor (busca por `crash`/`client_error`: nada). Um erro na casa do jogador nunca chega até nós.
- **Como:**
  1. Uma sessão de 30 minutos num Android médio, com capturas.
  2. Rodar o `tools/load_test.gd` com 100 bots no Mirefen Verge e na Fortaleza.
  3. Mandar o primeiro `SCRIPT ERROR` de cada sessão como evento de métrica, para o watchdog avisar.
- **Esforço:** M · **Impacto:** médio.

---

## Ganhos rápidos

Cada um leva menos de um dia.

1. **Diálogo cortado no layout de celular.** No HUD de celular, o texto do diálogo "HUD" começa fora da caixa: aparece "arece que você está jogando…" e "terface de PC?" (`img/02_novato_celular_11s.png`). Ajustar a margem esquerda do texto.
2. **Nome do servidor.** O `/api/status` público diz `"name":"Strings Dev Server"` e a mensagem do dia está em inglês (`resources/data/server_config.json`). Trocar para "Strings" e pôr a mensagem em português.
3. **Bosstiário.** Na linha da Matriarca aparece "Uma alavanca em Mire Matriarch's Sanctum leva até ele" (`img/08_bosstiario.png`). Usar uma forma neutra: "Uma alavanca no Santuário leva até o chefe".
4. **Wiki com plurais "(s)".** Na página de mapas aparece "1 criatura(s) · 11 NPC(s)" (`wiki/mapas/index.html`). Corrigir com o mesmo cuidado dado aos plurais do jogo na rodada 4.
5. **Fala final do Arauto** apontando a Warden Elsa (a primeira parte da sugestão 2; só dados).
6. **Placas de nível** nos portões de Hollowmere (a primeira parte da sugestão 3; só mapa).
7. **Senhas mais fortes no servidor.** Subir `password_iterations` de 20.000 para pelo menos 200.000 (`server_config.json`; o próprio `SECURITY.md` pede cerca de 200 mil). O hash é refeito no próximo login de cada um.
8. **Backup da chave Android.** Confirmar que existe uma cópia fora deste PC da pasta `%USERPROFILE%\.strings` (`docs/ANDROID_BUILD.md`: sem ela, nenhum celular atualiza mais o jogo). Só conferir; não abri a pasta.
9. **Notas de atualização 3.0 e 3.1** na wiki e no "O que há de novo" (a primeira parte da sugestão 8).
10. **Decisões da loja, por escrito:**
    - Vender ou não a arma de treino 25% mais rápida (treino é poder, mesmo que pequeno). Sugiro deixá-la só como recompensa grátis.
    - O que o Premium dá, já que hoje 30 horas saem de graça todo dia pela pausa do patrocinador. As métricas têm 93 eventos `ad_reward` em 12 dias: os jogadores usam muito.

---

## Depois do lançamento

Pode esperar sem prejudicar o lançamento.

- **Update 4.0 (masmorra do Hoarfrost Wyrm) e depois o Unspooler.**
  - Hoje 10 lendários (níveis 75–100) só caem desses dois chefes fechados, e não há chefe aberto para quem passa do nível 60.
  - Com o reset, ninguém chega lá nas primeiras semanas.
  - Sugiro anunciar a 4.0 como o "primeiro conteúdo pós-lançamento", 4 a 6 semanas depois da abertura. Dá um motivo para voltar e um marco para o Discord.
- **L8 (layout configurável A/B/C):** é melhoria para quem já joga; o layout atual está bom (`img/06_fortaleza.png`).
- **Mais conquistas:** hoje são 26 (`achievements.json`). É um ciclo barato de "mês 1"; dá para dobrar com o que já existe (masmorras, enigmas, bestiário completo, passe).
- **Compra com dinheiro real** (Pix pelo Mercado Pago, Google Play Billing) e anúncios reais (AdMob): só depois das páginas legais (B5) e da decisão sobre o Premium.
- **Itens P2 da matriz Tibia:** segunda lista de batalha, inspecionar jogador, casas, montarias só cosméticas, bênçãos e imbuing.
- **Autenticação em dois passos e aviso de login em lugar novo** (Layer 3 do `SECURITY.md`, depois do B1).
- **Capítulo II da história**, escrito pelo dono.

---

## O que já está bom (para não mexer à toa)

- **A chegada e o Arauto:** a cena de abertura (`img/03_chegada.png`), o portal e o Arauto no santuário dão identidade ao jogo desde o primeiro minuto.
- **O mundo:** as cenas limpas da cidade, do pântano e da fortaleza (`img/09–11`) estão no nível de um jogo comercial em pixel art. A iluminação das masmorras é um diferencial.
- **A justiça da loja:** "nada aqui deixa você mais forte que outros jogadores" aparece na própria tela, e não há XP nem poder à venda.
- **A base técnica:**
  - servidor autoritativo;
  - 639 testes verdes;
  - limites de cadastro (D-082);
  - backups por hora com teste de restauração;
  - watchdog com alerta;
  - aviso de versão nova no cliente;
  - anúncios automáticos no Discord.
- **A wiki:** em português, gerada dos dados do jogo, com guias das masmorras.

## O que não consegui verificar, e por quê

- **Os primeiros 10 minutos jogados de ponta a ponta no cliente:** as capturas existentes vão até o 11º segundo e a janela de Missões. Não escrevi um roteiro novo de E2E, porque roteiros novos ficam no repositório e eu só escrevo em `docs/launch/`. A ponte do fim do Capítulo I foi verificada nos dados (`quests.json`, `npcs.json`), não jogada.
- **A primeira morte e a primeira recompensa no cliente:** pelo mesmo motivo. As mortes vêm das métricas.
- **Celular de verdade:** não há aparelho aqui. O layout de celular foi visto no PC (1600×720).
- **O site no navegador:** li o HTML e testei as respostas (200 no site, na wiki e no download de 43,8 MB), mas não vi o visual renderizado.
- **Tickets:** não coletei de novo; segundo o contexto da sessão, não havia tickets abertos em 21/10.
- **Métricas novas:** não coletei de novo. As de 21/10 já respondem às perguntas, e os eventos novos (D-094) ainda não estão no servidor.
- **Os backups na VM:** não entrei na VM. O estado dos backups vem do `docs/BACKUPS.md` (teste de 09/10). A nota de 08/10 dizia que os backups de inicialização falhavam por permissão; vale conferir com `sudo strings-restore --list`.

## Imagens

| Arquivo | O que mostra |
|---|---|
| `img/01_novato_pc_11s.png` | O novato no PC, 11 s depois de entrar: o cartão do tutorial e os 21 botões |
| `img/02_novato_celular_11s.png` | O novato no layout de celular: o rastreador grande e o diálogo com o texto cortado |
| `img/03_chegada.png` | A cena de chegada |
| `img/04_passe.png` | O Passe Beta: missões e recompensas (asas ainda sem aprovação visual) |
| `img/05_loja.png` | A loja: a frase de justiça e os preços |
| `img/06_fortaleza.png` | O HUD na Fortaleza Orc |
| `img/07_novato_missoes.png` | As Missões e o acompanhamento de um novato |
| `img/08_bosstiario.png` | O Bosstiário com os chefes fechados "Em breve" e o "leva até ele" |
| `img/09_cena_cidade.png`, `img/10_cena_pantano.png`, `img/11_cena_fortaleza.png` | Cenas limpas (sem HUD) capturadas hoje no cliente real, para a vitrine |

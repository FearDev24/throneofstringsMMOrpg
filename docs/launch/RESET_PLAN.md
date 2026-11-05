# Plano do reset de lançamento (B2)

Escrito em 05/11/2026. Regras do dono no mesmo dia; implementado como **D-116**.
Nada é apagado sem a ordem do dono, e a data do reset é ele quem marca.

## 1. Retrato do beta hoje

Contado no servidor em 05/11/2026 (só nomes de campos e totais; nenhum dado pessoal aberto):

| O quê | Quantidade | Onde fica |
|---|---|---|
| Contas | 38 (37 com e-mail confirmado) | `accounts/` |
| Personagens | 53 | `characters/` |
| Contas com Carretéis | 12 | campo `spools` da conta |
| Contas com Premium já usado | 11 | campo `premium_until` da conta |
| Contas com cosmético da Loja | 1 | campo `cosmetics` da conta (D-103) |
| Personagens com mascote | 15 | campo `pets` do personagem |
| Personagens com cosmético | 24 | campo `cosmetics` do personagem |
| Livro de compras do beta | 1 | `purchases/` (D-109) |

## 2. As regras (do dono, 05/11/2026)

| # | Regra | Como foi feito |
|---|---|---|
| 1 | **Carretéis comprados com dinheiro ficam** com a conta. | O novo saldo é o saldo atual, mas nunca acima do total comprado e mantido (pago, sem reembolso, sem teste). Quem comprou 1.000 e gastou 900 na Loja fica com 100. Dívida (saldo negativo de estorno) continua. |
| 2 | **Carretéis grátis do beta saem** (presentes, patrocínio, GM). | É o que passa do total comprado. |
| 3 | **Cosméticos do Passe beta ficam**, vinculados à conta de quem conquistou. | Toda recompensa do passe `beta1` que um personagem conquistou vira uma mensagem no **Correio** da conta: a escolhida no beta vem como foi; a com missões cumpridas mas não resgatada deixa o jogador escolher. Personagens apagados há menos de 30 dias (D-112, ainda restauráveis) contam. |
| 4 | **Correio no jogo** para resgatar. | Janela "Correio" (ícone de caixa de correio no menu, aparece quando a conta tem mensagem); aviso no login. |
| 5 | **Só contas do beta** recebem; contas novas não. | Cada mensagem guarda a data de criação da conta; uma conta apagada e refeita com o mesmo nome não recebe. O passe `beta1` fecha de vez no reset: personagens novos não conquistam essas recompensas de novo. |
| 6 | **Sem duplicação nem exploração.** | O resgate não dá item: grava a escolha na mensagem (uma escrita decide) e todos os personagens da conta passam a ter o mascote ou as asas (vinculados; nada para trocar ou vender). Segundo resgate, outra escolha, reconexão ou mensagem forjada não dão nada. |
| 7 | **Registro antes do reset** e **teste de integridade**. | O reset grava a lista de tudo que foi conquistado (`beta_reset/beta1`), escreve o Correio, relê cada mensagem e confere com a lista; **só então** apaga. Se algo falha, para sem apagar nada. |

Também: Premium em andamento e cosméticos da Loja ficam (são da conta). Personagens, mercado,
guildas, tickets, personagens apagados, nomes reservados, amigos e métricas do beta saem (ficam
no arquivo). Nunca tocados: `security/` (GM dono), `purchases/` (livro de compras e bônus de
+50%), as chaves em `/etc/strings` e os backups.

## 3. Como foi testado

- `test_beta_reset` (10 testes, 72 verificações): simulação sem mudança; recompensas no Correio;
  Carretéis pagos ficam e grátis saem; reembolso e teste não contam; rodar duas vezes não
  duplica; falha ao gravar o Correio não apaga nada; resgate uma vez para todos os personagens;
  conta homônima e conta alheia não recebem; o passe beta fechado depois do reset.
- `tools/test_reset.sh` (11 verificações): o script do dia inteiro numa pasta descartável
  (simulação, arquivo, confirmação RESET, reset, conferência, segunda execução).
- Cliente de verdade (`tests/e2e/mail_e2e.gd`, 17/0) numa cópia dos dados de teste resetada
  com o servidor de verdade: lista vazia, 300 Carretéis pagos de 900, Correio no login, resgate
  do mascote e das asas, nenhum token na mochila, segundo resgate negado, passe encerrado, o
  segundo personagem da conta com tudo.

## 4. Linha do tempo

| Quando | O quê |
|---|---|
| D-14 | Anunciar a data no site, no Discord e no MOTD: o que fica (conta, Carretéis comprados, cosméticos da Loja, Premium, recompensas do passe no Correio, +50% das compras) e o que sai (personagens, itens, Carretéis grátis). Os Termos prometem esse aviso. |
| D-7 | Lembrete. Quem tem recompensa do passe pronta não precisa resgatar antes: ela vai para o Correio. |
| D-1 | Último aviso; `/restart` agendado com contagem no jogo. |
| Dia D | O roteiro abaixo. |
| D+1 a D+7 | `/launchbonus grant` de novo para quem só entrou depois. |

O passe `beta1` termina em 21/12/2026; o reset o fecha antes se for antes.

## 5. Roteiro do dia (servidor)

1. `https://stringsmmo.duckdns.org/api/status`: online 0 (ou `/restart 5` antes).
2. `sudo systemctl stop strings-server`.
3. `sudo strings-offsite` (cópia fora do servidor) e baixar no PC.
4. `sudo strings-reset --dry-run`: ler quantas recompensas vão para o Correio e quantos
   Carretéis grátis saem.
5. `sudo strings-reset --apply`: mostra a simulação, arquiva tudo em
   `/var/lib/strings_archive/beta-<data>.tar.gz`, pede para digitar **RESET**, roda, limpa as
   métricas e confere `security/` e `purchases/`.
6. Deploy do cliente de lançamento (novo `CLIENT_BUILD`, MOTD).
7. `sudo systemctl start strings-server` e conferir `/api/status`.
8. No jogo, com o GM: `/purchases`, depois `/launchbonus grant`.
9. Numa conta de teste com recompensa: criar personagem, abrir o Correio, resgatar.
10. Avisar no Discord que o servidor abriu.

**Desfazer** (servidor parado):
`sudo mv /var/lib/strings /var/lib/strings.after-reset && sudo tar -C /var/lib -xzf /var/lib/strings_archive/beta-<data>.tar.gz`

## 6. Pendências do dono

- Marcar a data do lançamento (e portanto do reset).
- Os Termos precisam de uma linha sobre o reset (versão 4), junto da revisão jurídica pendente.

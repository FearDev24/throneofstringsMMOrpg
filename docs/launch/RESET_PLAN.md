# Plano do reset de lançamento (B2)

Escrito em 05/11/2026. Fecha o item **B2** de `docs/launch/2026-11-04_launch_review.md`.
Nada é apagado sem a ordem do dono, e a data do reset é ele quem marca.

## 1. Retrato do beta hoje

Contado no servidor em 05/11/2026 (só nomes de campos e totais; nenhum dado pessoal foi aberto):

| O quê | Quantidade | Onde fica |
|---|---|---|
| Contas | 38 (37 com e-mail confirmado) | `accounts/` |
| Personagens | 53 | `characters/` |
| Contas com Carretéis | 12 | campo `spools` da conta |
| Contas com Premium já usado | 11 | campo `premium_until` da conta |
| Contas com cosmético da Loja | 1 | campo `cosmetics` da conta (D-103) |
| Personagens com mascote | 15 | campo `pets` do personagem |
| Personagens com cosmético (asas do passe etc.) | 24 | campo `cosmetics` do personagem |
| Livro de compras do beta | 1 | `purchases/` (D-109) |
| Ofertas no mercado | 2 | `market/` |
| Tickets | 4 | `tickets/` |
| Pareamento do GM dono | — | `security/` (nunca abrir) |

## 2. As decisões (recomendação em **negrito**)

| # | Pergunta | Recomendação | Por quê |
|---|---|---|---|
| 1 | Apagar só personagens ou tudo? | **Só personagens. As contas ficam.** | O jogador não precisa criar conta de novo nem confirmar o e-mail outra vez; senha, e-mail e o GM continuam. O bônus de lançamento (`/launchbonus grant`) encontra a conta sozinho. |
| 2 | Carretéis comprados no beta | **Ficam com a conta, mais o bônus de +50%.** | Foi dinheiro de verdade. Os Termos (versão 3) já prometem o bônus; zerar soaria como calote. |
| 3 | Carretéis ganhos de graça (presentes de GM, testes) | **Ficam.** São poucos e separar custa mais que vale. | Só 12 contas têm saldo. |
| 4 | Cosméticos da Loja | **Ficam (são da conta).** | Foram comprados com Carretéis pagos. |
| 5 | Premium em andamento | **Fica (o prazo continua correndo).** | Também é compra. |
| 6 | Mascote e asas do passe `beta1` | **Viram um "direito de fundador" da conta**, resgatado no primeiro personagem do lançamento. | Hoje ficam presos ao personagem e sumiriam no reset. São a recompensa de quem testou. |
| 7 | Um selo de "fundador" | **Sim: título "Fundador" para toda conta que jogou o beta.** | Custo baixo, valoriza quem veio cedo. |
| 8 | Nomes de personagem | **Liberados.** Quem tinha o nome no beta tem 7 dias de prioridade para pegá-lo de volta. | Evita que alguém "roube" o nome de um testador na hora da abertura. |
| 9 | Mercado, guildas, correio, amigos, tickets, métricas | **Zerados (arquivados).** | Dependem dos personagens apagados. Métricas do beta não devem misturar com as do lançamento. |
| 10 | Personagens apagados (D-112) e nomes trocados (D-113) | **Zerados (arquivados).** | Não fazem sentido sem os personagens. |
| 11 | Erros de cliente (`client_errors.jsonl`) | **Arquivado e zerado.** | Começar o lançamento com a lista limpa. |

O que **nunca** é tocado: `security/` (pareamento do GM dono), `purchases/` (livro de compras),
`/etc/strings/*` (chaves de DTLS, Mercado Pago, backup e bucket) e as cópias de backup.

## 3. O que falta construir antes do reset

| O quê | Esforço | Detalhe |
|---|---|---|
| `sudo strings-reset` | M | Script do dia: arquivar, apagar o que a tabela manda, limpar campos de jogo da conta (`characters`, `ads`), gravar os direitos de fundador, conferir. Tem `--dry-run`, que mostra o que faria sem mudar nada. |
| Direitos de fundador | M | Antes de apagar, o script lê cada personagem e anota na conta: mascote e asas do passe `beta1` resgatados, e o título Fundador. No primeiro login do lançamento o jogo entrega os tokens (uma vez só). |
| Prioridade de nome | P | Como a reserva da troca de nome (D-113): os nomes do beta ficam reservados à conta dona por 7 dias. |
| Aviso no jogo e no site | P | Faixa no site, MOTD e uma notícia em "Novidades" dizendo a data e o que fica. |
| Teste completo | P | Rodar o reset numa cópia dos dados num servidor de teste, entrar com uma conta de teste e conferir Carretéis, Premium, cosméticos, bônus e direitos. |

## 4. Linha do tempo

| Quando | O quê |
|---|---|
| D-14 | Anunciar a data no site, no Discord e no MOTD: o que fica (conta, Carretéis, cosméticos, Premium, +50%, fundador) e o que sai (personagens e itens). Os Termos prometem esse aviso. |
| D-7 | Lembrete, com a lista do que fica. As compras continuam abertas (tudo comprado fica com a conta). |
| D-1 | Último aviso; `/restart` agendado com contagem no jogo. |
| Dia D | O roteiro abaixo. |
| D+1 a D+7 | Rodar `/launchbonus grant` de novo para quem só entrou depois; prioridade de nome expira em D+7. |

O passe `beta1` termina em 21/12/2026. Se o reset for antes, a data de fim muda para o dia do
reset e isso entra no aviso.

## 5. Roteiro do dia (servidor)

1. Conferir `https://stringsmmo.duckdns.org/api/status`: online 0 (ou `/restart 5` antes).
2. `sudo systemctl stop strings-server`.
3. Backup manual extra: `sudo strings-offsite` e conferir que subiu para o bucket; baixar no PC.
4. `sudo strings-reset --dry-run`: ler o resumo (quantas contas ficam, quantos personagens saem,
   quantos direitos de fundador, total de Carretéis antes).
5. `sudo strings-reset`: arquiva tudo em `/var/lib/strings_archive/beta-<data>.tar.gz` (nunca
   apaga sem arquivar) e aplica a tabela.
6. Conferir: o total de Carretéis antes = depois; `security/` e `purchases/` intactos;
   `characters/` vazio.
7. Deploy do cliente de lançamento (novo `CLIENT_BUILD`, temporada nova do passe, MOTD).
8. `sudo systemctl start strings-server` e conferir `/api/status`.
9. Entrar com o GM e rodar `/purchases`, depois `/launchbonus grant`.
10. Criar um personagem de teste numa conta de teste e conferir o resgate de fundador.
11. Avisar no Discord que o servidor abriu.

**Se algo der errado:** parar o servidor e rodar `sudo strings-restore` com o arquivo do passo 5.
O reset inteiro volta atrás em minutos.

## 6. Pendências do dono

- Aprovar ou mudar as decisões da seção 2.
- Marcar a data do lançamento (e portanto do reset).
- Os Termos precisam de uma linha sobre o reset (versão 4) — junto da revisão jurídica que já
  está pendente.

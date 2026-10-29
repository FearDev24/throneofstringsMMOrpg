# Proposta: pacotes de Spools, preços e cobrança (2026-10-29)

**Status: proposta, nada implementado.** O dono decidiu, em 2026-10-29:

- os 6 cosméticos liberados são vendidos na Loja;
- o anúncio paga só 1 Spool por dia (commit 6693b7c5);
- quem quiser cosmético paga.

Este documento propõe quanto custa e como cobrar. Depois que o dono aprovar, a decisão vira uma D-entry e a implementação segue `docs/STORE.md`.

## Decisão do dono (2026-10-29, depois da proposta)

- **A Loja é só no PC, e a compra de Spools é só pela página do jogo.** Não há compra dentro do app Android, então a Google Play Billing sai do plano.
- **Sem MEI:** a conta do Mercado Pago é de pessoa física (CPF).

Como fica:

1. **Comprar Spools: no site.**
   - O jogador entra na página da conta (o login do site já existe), escolhe o pacote e paga com Pix ou cartão no Mercado Pago (Checkout Pro).
   - O servidor da VM cria o pedido com o access token, que fica só na VM.
   - Quando o Mercado Pago avisa, o servidor busca o pagamento na API dele, credita os Spools uma vez só e registra.
2. **Gastar Spools: no cliente de PC.**
   - A Loja do jogo (Premium, arma de treino, os 6 cosméticos e a Coleção) só aparece no PC.
   - No PC, o botão "Comprar Spools" abre a página da conta no navegador.
3. **Android:**
   - não mostra a Loja, nem botão ou link para comprar;
   - os cosméticos já comprados aparecem e podem ser usados normalmente;
   - os anúncios continuam (1 Spool por dia).

   Isso respeita a regra do Google: o app não leva o jogador a comprar fora da Play Store.
4. **Pessoa física:** o que você receber precisa ser declarado no seu Imposto de Renda; vale perguntar a um contador como fazer. O Mercado Pago de pessoa física aceita Pix e cartão com conta comum.

Os itens 1 e 3 da seção 6 mudam: sem MEI e sem o programa da Play Store. Ficam os termos de uso e a política de reembolso na página.

## 1. Valor de referência

**1 Spool vale cerca de R$ 0,05**, ou seja, 100 Spools por R$ 4,90.

Os preços que já existem na Loja continuam fazendo sentido nessa escala:

| Produto | Spools | Equivale a |
|---|---|---|
| Premium 7 dias | 70 | R$ 3,50 |
| Premium 30 dias | 250 | R$ 12,50 |
| Arma de treino | 25 | R$ 1,25 |

## 2. Pacotes de Spools

Os pacotes maiores dão bônus. Os preços terminam em ,90, como é comum nas lojas brasileiras e na Play Store.

| Pacote | Preço | Spools | Bônus | R$ por 100 Spools |
|---|---|---|---|---|
| Punhado | R$ 4,90 | 100 | nenhum | 4,90 |
| Carretel | R$ 9,90 | 210 | +5% | 4,71 |
| Novelo | R$ 19,90 | 440 | +10% | 4,52 |
| Fuso | R$ 49,90 | 1.150 | +15% | 4,34 |
| Tear | R$ 99,90 | 2.400 | +20% | 4,16 |

Os nomes dos pacotes seguem o tema do fio, como o próprio nome "Carretéis".

## 3. Preço dos 6 cosméticos

| Cosmético | Spools | Equivale a cerca de |
|---|---|---|
| Lobo Ancestral | 300 | R$ 15 |
| Espírito da Floresta | 300 | R$ 15 |
| Sentinela Fantasma | 350 | R$ 17 |
| Asas do Arauto | 450 | R$ 22 |
| Avatar Carmesim B | 500 | R$ 25 |
| Guardião das Cordas B | 600 | R$ 30 |
| **Coleção completa (os 6)** | **2.200** | R$ 105 (a soma avulsa daria 2.500) |

- O pacote Novelo (R$ 19,90) compra qualquer cosmético avulso.
- O pacote Tear (R$ 99,90) compra a coleção completa e ainda sobram 200 Spools.
- Cada cosmético é comprado uma vez por conta e vale para todos os personagens da conta.

## 4. Como cobrar

**Android: Google Play Billing (obrigatório).**

- O Google exige o sistema de pagamento da Play Store para itens digitais vendidos dentro do app.
- A taxa é de 15% sobre o primeiro US$ 1 milhão por ano, mas só para quem se inscreve no programa de taxa reduzida no Play Console. Acima disso, ou sem a inscrição, a taxa é de 30%.
- O servidor confere cada compra direto com o Google (Google Play Developer API) antes de creditar os Spools. Depois disso, a compra é "consumida", para o pacote poder ser comprado de novo.

**PC: Mercado Pago (recomendado).**

- Aceita Pix e cartão.
- Taxas a confirmar no painel da conta, porque as fontes divergem:
  - Pix: de 0% a 0,99%, conforme o tipo de conta, com o dinheiro disponível na hora;
  - cartão: cerca de 4% a 5%.
- Funcionamento: o jogo abre a página de pagamento do Mercado Pago no navegador. Quando o pagamento é aprovado, o Mercado Pago avisa o servidor da VM, e o servidor credita os Spools na conta.
- A chave do Mercado Pago fica só na VM, como os webhooks de hoje.
- O Stripe fica como segunda opção: no Brasil o Pix dele é só por convite, e o cartão sai por cerca de 3,99% + R$ 0,39.

**O mesmo preço nas duas plataformas.** No PC a taxa é menor, e a margem fica com você. Cobrar mais caro no celular confunde o jogador e gera reclamação.

Quanto sobra para você, antes de impostos:

| Pacote | Play Store (15%) | Pix no Mercado Pago (~0,99%) |
|---|---|---|
| R$ 9,90 | R$ 8,41 | R$ 9,80 |
| R$ 49,90 | R$ 42,41 | R$ 49,40 |

## 5. Regras de segurança

- **O servidor é a única fonte da verdade.** Os Spools só entram depois da confirmação do Google ou do Mercado Pago, nunca porque o cliente disse que pagou.
- **Cada pagamento credita uma vez só.** O servidor guarda a identificação de cada pagamento, então um aviso repetido não paga duas vezes.
- **Tudo fica registrado** num log da conta: o pacote, o valor, o provedor e a identificação do pagamento. Isso serve para suporte e para contabilidade.
- **Estornos e chargebacks:** os Spools ainda não gastos são retirados. Se já foram gastos, a conta fica com saldo negativo até ser acertada.
- **Reset do beta:** os Spools comprados com dinheiro, e os cosméticos comprados com eles, **sobrevivem ao reset**. Ficam na conta, que é guardada junto com `security/`.

## 6. Antes de ligar a cobrança (com você)

1. **CNPJ ou MEI** para receber pelo Mercado Pago e pela conta de comerciante da Play Store, e a orientação de um contador sobre a emissão de notas e os impostos.
2. **Termos de uso e política de reembolso** na página do jogo. O Código de Defesa do Consumidor dá 7 dias de arrependimento em compras online, e convém confirmar com um advogado ou contador como isso se aplica a moeda virtual já gasta.
3. **Inscrição no programa de 15%** no Play Console.
4. **Conta do Mercado Pago com credenciais de produção.** As credenciais você mesmo coloca na VM; eu não toco nelas.

## 7. O que eu implementaria depois da aprovação

Nesta ordem, com commits locais e deploy só quando você mandar:

1. Os 6 cosméticos e a Coleção na Loja, comprados com Spools: entrega na conta, uso pela janela de cosméticos e teste no cliente real.
2. A janela "Comprar Spools" com os 5 pacotes.
3. Os pagamentos de verdade:
   - **PC:** Mercado Pago, testado primeiro no modo sandbox com dados de teste;
   - **Android:** Play Billing, testado na faixa de teste interno da Play Store.

Fontes consultadas: as taxas do Google estão na [página oficial da Play Store](https://support.google.com/googleplay/android-developer/answer/112622?hl=en). As do Mercado Pago e do Stripe vêm de páginas de terceiros e precisam ser confirmadas nos painéis oficiais.

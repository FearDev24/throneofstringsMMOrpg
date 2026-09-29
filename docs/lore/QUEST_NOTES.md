# Notas das quests para revisão do dono (D-043, branch `cloud/quests`)

As quests e os NPCs novos foram construídos sobre `01_origem_do_universo.md`. A história interna do
mundo ainda não foi escrita, então as quests **só dão pistas**, como o README pede: ruínas
impossíveis, criaturas que não pertencem ao lugar, registros que se contradizem, um objeto de origem
desconhecida. Nenhum NPC fala de Tecelões, do Deus das Cordas, do Trono, da Escuridão ou do Caos.

Tudo o que está abaixo **não é canon**: são detalhes de ligação inventados para as quests
funcionarem. Confirme, mude ou apague. Os textos em jogo estão em inglês (lista completa em
`docs/QUESTS.md`).

## Como a história de origem aparece (só como pista)
| Pista do lore | Onde aparece no jogo |
|---|---|
| Mundo feito de fragmentos roubados | As **Pedras Tecidas** (*Woven Stones*): a mesma pedra entalhada, com um padrão de fios cruzados e um fio dourado, em três regiões que não têm nada em comum (Mossy Cave, Sunscar Wastes, Frostfen Reach). |
| Registros antigos contraditórios | Duas crônicas da fundação de Hollowmere: uma diz que povos do rio ergueram as muralhas (não existe rio ao sul); a outra, que as muralhas foram encontradas de pé e vazias. |
| Criaturas que não pertencem ao mesmo mundo | Os *thornlings* surgiram "na primavera passada", de uma clareira onde nada cresce; nenhuma lenda fala deles. |
| Povos de outras realidades | Os mortos da Ashen Dungeon usam armaduras de nenhuma forja conhecida e um brasão que nenhum arauto reconhece. |
| Fragmentos de histórias de outros lugares | Pell, o mascate, anda por estradas que "não existiam no ano anterior" e vende moedas de reis desconhecidos. |
| Objetos de origem desconhecida | O **Gilded Strand**: um fio de luz dourada no tesouro do Hoarfrost Wyrm, que "não termina onde deveria". É a única pista direta das Cordas, e fica sem explicação. |

## Detalhes inventados (para confirmar)
1. **Nomes dos NPCs novos:** Chronicler Maelis (guarda as crônicas no templo de Hollowmere), Captain
   Brannoc (capitão da guarda), Pell the Peddler (mascate viajante), Ranger Tamsin (guarda-florestal
   da Greenwood), Old Hesk (eremita de Frostfen Reach, "trinta invernos" esperando uma prova).
2. **Idade de Hollowmere:** "trezentos anos de registros", e um inverno que "aconteceu duas vezes".
3. **As Pedras Tecidas:** existem pelo menos três; o Wyrm dorme ao lado da terceira "desde antes do pântano".
   Não é dito quem as fez.
4. **O céu de Frostfen:** Hesk diz que as estrelas de lá não são as mesmas de Hollowmere (pista de fragmento).
5. **Fogo azul:** a lama seca do pântano queima azul, coisa que "não acontece em Hollowmere".
6. **O Gilded Strand** é uma relíquia do tesouro do Wyrm, não um pedaço confirmado das Cordas da Criação.
   Se o dono preferir outra coisa, basta trocar o nome e a descrição do item (`gilded_strand` em `items.json`).
7. **Geografia citada nas falas** (já existia nos mapas): Greenwood a leste da cidade, Mossy Cave depois
   dela; Bramble Hills ao sul; Frostfen Reach a oeste das Bramble Hills; Sunscar Wastes a leste.

## O que ainda depende do dono
- A história interna (povos, reinos, religiões, o conflito principal) vai decidir **quem** fez as Pedras e
  **por que** o Wyrm guardava o fio. A cadeia principal termina de propósito numa pergunta, para a
  próxima cadeia continuar a partir daí.

# Asas do Arauto — revisão de silhueta

Seguem duas propostas de **silhueta** realmente diferentes, comparadas com a alternativa A atual.
**Nenhuma foi escolhida nem integrada.** As duas estão só no laboratório:

- `asas_do_arauto_p1`
- `asas_do_arauto_p2`

A produção não mudou.

## Por que a A parecia braços abertos

O corpo de 16×16 é praticamente um bloco cheio:

- **a cabeça** ocupa a largura toda nas linhas 0 a 8;
- **o tronco** também, nas linhas 9 a 12.

De frente, a única parte visível da asa é a que **sai do contorno do corpo**. A asa A saía do contorno na linha 10, **ao lado do tronco**, e seguia quase na horizontal. É exatamente ali que ficariam braços abertos. Por isso as articulações pareciam baixas no tronco.

Nas duas propostas, a asa **sai do alto das costas (linha 9, abaixo da nuca) e sobe por trás dos ombros** antes de abrir. A primeira parte visível aparece ao lado da metade de baixo da cabeça, não do tronco.

## Uma asa, quatro perspectivas

As duas propostas usam a mesma base nova:

- A asa é desenhada **uma vez, no próprio plano** (envergadura e altura).
- Em cada direção ela é **projetada em 3/4 vista de cima**, varrida e inclinada para trás.
- **De frente**, a parte que vai para trás se afasta da câmera, e as pontas sobem.
- **De costas**, a mesma parte vem na direção da câmera, e as pontas descem.
- **De lado**, a asa próxima vem na direção da câmera e a distante se afasta. É escorço de verdade, não duas cópias achatadas.

Por isso frente, costas e lado têm perspectivas próprias e continuam coerentes entre si, inclusive em movimento.

## As duas propostas

| | Proposta 1 — compactas e anatômicas | Proposta 2 — angelicais majestosas |
|---|---|---|
| Envergadura máxima (medida) | 41 px | 49 px |
| Forma aberta, de frente | Em pé: as asas sobem atrás dos ombros e as pontas apontam para cima e para trás, acima da cabeça. Forma de U. | Em M: o ombro da asa (punho) fica alto, ao lado da cabeça, e as primárias descem em diagonal para fora. |
| Cotovelo | Bem visível na saída, logo acima do ombro. | Visível; o ombro da asa é o ponto mais alto. |
| Penas | Leque das secundárias para fora e primárias para cima: volume concentrado perto do corpo. | Secundárias caindo atrás do corpo; primárias longas em cascata diagonal. |
| De costas | Dois leques em pé saindo dos tufos de escápula. | As asas caem em diagonal na direção da câmera, e o ponto mais alto é o ombro da asa. |
| De lado | Uma asa erguida para trás e para cima, em diagonal. | Duas asas atrás das costas: a distante mais alta, a próxima caindo em escorço. |
| Recolhidas | Ficam junto às costas; os punhos aparecem atrás dos ombros. | Ficam ao longo do dorso; os punhos aparecem acima dos ombros. |
| Animação característica | **Flexão:** os cotovelos dobram, a asa fecha pela metade e reabre. | **Batida majestosa:** sobe devagar e desce rápido, com as penas curvando contra o movimento. |
| Leitura da cabeça e do outfit | Total; as pontas sobem fora da cabeça. | Total; o M deixa a cabeça livre. |
| Risco | Pode parecer "chifres" ou orelhas, porque as pontas sobem acima da cabeça. | De costas fica mais baixa: é a perspectiva real, com as pontas vindo na direção da câmera. |

## Comum às duas

- **Animação a partir da raiz.** Na abertura, ombro e varredura vêm primeiro, depois cotovelo, punho e, por último, as penas, com um pequeno passe do ponto. A respiração tem o ombro subindo 1 px e uma onda nas penas. No fechamento, as penas se recolhem antes do braço.
- **Raiz.** De costas, o tufo de escápula da A fica nas omoplatas (linha 9). A ligação já estava aprovada tecnicamente.
- **Camadas sem mudança.** Classe `behind_body`. Na frente, só a articulação; nunca a cabeça. O teste de camadas cobre as duas propostas.
- **Sem colisão** e sem efeito no gameplay.
- **Sem mudanças** no combate, nos saves ou na infraestrutura de cosméticos.

## O que comparar

Use o pacote assim:

- **Comparação direta:** os GIFs lado a lado A · P1 · P2 mostram as mesmas situações no cliente real (abertura, 4 direções, 4 caminhadas, troca rápida, recolhimento, zoom 1×).
- **Silhuetas sobrepostas:** os contornos das três asas abertas, uns sobre os outros.
- **Outfits:** cada proposta sobre cinco outfits no cliente real (huntsman, warrior, mage, cleric e herald) e sobre oito nas folhas.

A escolha é sua.

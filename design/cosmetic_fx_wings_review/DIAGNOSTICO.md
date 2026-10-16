# Diagnóstico: por que as asas pareciam nascer da cabeça

Investiguei separadamente o desenho, a ancoragem, a folha lateral, o renderizador, o
espelhamento, a direção, as camadas e a caminhada. **Não era um único deslocamento.**

## Medição da anatomia dos outfits

Medi largura e posição de cada linha em todas as vistas de 7 outfits (Arauto, Cavaleiro de
Retalhos, Guerreiro, Mago, Caçador, Portador da Agulha, Saqueador). O resultado é o mesmo nas três
vistas:
- a cabeça chibi ocupa as **linhas 0–8** dos 16 px;
- os ombros e as costas começam na **linha 9**;
- tronco nas linhas 9–12, pernas nas linhas 13–15.

## Causas encontradas

1. **Desenho (causa principal).** O gerador punha a raiz das asas em `ay - 11`. Como os pés estão
   em `ay`, isso é a **linha 4 do corpo, no meio da cabeça**. Valia para as três vistas. As asas
   literalmente nasciam do crânio.
2. **Vista lateral.**
   - A folha lateral tinha as duas asas **atrás** do corpo, com as raízes nas colunas 5 e 7,
     linhas 3 e 4 (de novo dentro da cabeça).
   - Não havia a asa próxima sobreposta ao dorso, então o resultado parecia uma asa só, presa ao
     capuz.
3. **Vista de costas.**
   - Não existia folha própria: o renderizador desenhava a folha **frontal** na frente do corpo.
   - Com a raiz na cabeça, as asas ficavam por cima da cabeça, como um adorno.
4. **Renderizador, na caminhada.**
   - A âncora pelos pés está correta: conferi a conta do `CosmeticFx`, em que o corpo começa em
     `posição + (-8, -16 - lift)` e a linha 15 do corpo coincide com `ay`.
   - Mas alguns outfits sobem o **tronco 1 px** nos quadros de caminhada (Guerreiro e Mago: medido
     quadro a quadro), e o efeito não acompanhava isso. A raiz escorregaria 1 px no passo.
5. **Desequipar.** O efeito era destruído na hora: o recolhimento nunca aparecia no jogo.
6. **Espelhamento e direção** estavam corretos: o espelho é em torno do centro do quadro e a âncora
   é simétrica. Mas, com a fixação lateral assimétrica nova, o espelhamento passou a ser verificado
   (E2E: "esquerda = direita espelhada").
7. **Ordem das camadas** estava correta: atrás do dono, na ordem de profundidade, desde a entrega
   anterior.

## Correções

- **Pontos de fixação anatômicos por direção**, gravados no manifesto (`attach`), todos nas
  **escápulas (linha 9)**:

  | Vista | Pontos | Onde ficam |
  |---|---|---|
  | Frente | (4, 9) e (11, 9) | atrás dos ombros, escondidos pelo tronco |
  | Costas | (6, 9) e (9, 9) | visíveis, dos dois lados da coluna |
  | Lado, asa próxima | (4, 9) | sobre o dorso |
  | Lado, asa distante | (6, 8) | atrás do corpo |

- **Uma folha por direção** (`views`):
  - frente (`main`, atrás do corpo);
  - costas (`n`, na frente do corpo, com as articulações visíveis);
  - lado distante (`side`, atrás);
  - lado próximo (`side_front`, na frente, em escorço).
  - O renderizador do jogo, a prévia da janela e o laboratório usam o mesmo mapeamento.
- **Anatomia das articulações:**
  - raiz, úmero (o osso mais longo, para os cotovelos ficarem **longe do rosto**), antebraço,
    mão, primárias, secundárias e terciárias;
  - o úmero sobe em diagonal para fora e quem dá a altura é o antebraço;
  - repouso **dobrado** (corcova atrás dos ombros, penas recolhidas atrás do corpo);
  - abertura da raiz para fora, com as penas abrindo no fim;
  - recolhimento recolhe as penas primeiro.
- **Asas do Abismo:**
  - mesma fixação;
  - a membrana fecha **ao longo das costas**, da escápula à lombar;
  - ossos com tom uniforme, porque a luz deixava as duas asas assimétricas;
  - a abertura vai para fora, sem parecer chifre.
- **Caminhada:** o `CosmeticFx` mede a oscilação do tronco de cada folha de corpo (uma vez por
  folha) e a raiz acompanha o tronco quadro a quadro.
- **Desequipar:** as asas contínuas tocam o recolhimento antes de sumir.

Não mudou nada nas regras: as Asas do Arauto continuam **contínuas**; as Asas do Abismo, **a cada
10 s, só fora de combate**.

# Asas do Arauto — acabamento final (candidatas)

Esta é uma rodada de **arte e animação**. Não mudaram:

- a infraestrutura;
- as camadas (`behind_body`, com a frente nunca cobrindo a cabeça);
- o combate, as colisões, os saves e a seleção de cosméticos.

A envergadura continua compacta, sem voltar às asas gigantes.

## Os quatro problemas e o que mudou

### 1. Costas: a junção parecia uma faixa branca horizontal

A causa estava nas duas raízes, nas duas elipses de articulação e no úmero claro e nivelado. Os três se juntavam numa barra contínua de ombro a ombro.

O que mudou:

- O **braço da asa ficou fino na raiz**: a espessura na escápula caiu de 1,9 para 1,2. Ele só engrossa (1,7) no cotovelo, fora da borda do corpo.
- O úmero ganhou uma **leve subida**.
- Entre as duas raízes, a **coluna fica visível**, de modo que as asas são duas peças, não uma barra.
- Cada raiz ganhou um **desenho próprio**: são as três alternativas abaixo.
- A área de articulação aceita na frente do corpo agora tem posição vertical própria (`joint: [rx, ry, dy]`). Ela é medida por variante, e os testes conferem o limite.

### 2. Lado: rígido, sem profundidade

- A **asa próxima** ficou **6 % maior** e mais cheia.
- A **asa distante** ficou **20 % menor**, com tons azul-claros recuados em vez do azul-escuro que lia como uma crista. Ela está deslocada para cima e para trás.
- A asa distante **atrasa um quadro** em relação à próxima. As duas não se movem mais como uma peça só, e isso dá volume no movimento.
- Dobrada de lado, a asa fica **deitada ao longo do dorso** em escorço, sem cair ao lado do corpo.

### 3. Penas finas demais na escala real

- **Primárias (5):** espessura de 1,45 para 1,6.
- **Secundárias:** de 4 penas com espessura 1,6 para **5 penas com 2,0**. É aqui que está o volume.
- **Terciárias (2):** de 1,5 para 1,6, junto ao corpo.
- **Coberteiras maiores:** uma fileira no tom de escápula sobre a base das secundárias. É ela que separa visualmente o braço das penas.
- **A envergadura não aumentou:** continua em cerca de 54 px.

### 4. Transição escápula → articulações → penas

- **Escápula:** a raiz de cada variante, colada ao dorso.
- **Braço:** fino na raiz e engrossando até o cotovelo.
- **Coberteiras:** fazem a ponte entre o braço e as penas.
- **Secundárias e terciárias:** saem das coberteiras.
- **Primárias:** saem da mão.

Cada camada usa uma rampa de cor própria. Por isso a passagem é gradual, sem degrau.

## Movimento secundário das penas (discreto)

| Fase | Quadros | O que as penas fazem |
|---|---|---|
| Abertura | 10 | As penas **arrastam** atrás do braço (até 14°) e assentam depois dele. |
| Respiração | 16 | O ombro sobe 1 px. Uma **onda leve** corre da raiz às pontas, com arrasto de 3°. |
| Batida suave | 8 | Sobe devagar e desce rápido. |
| Fechamento | 9 | As penas **se recolhem antes** do braço (−10°). Depois a asa encurta em escorço e se dissolve. |

## As três alternativas para a ligação às costas

| | Nome | Como liga | Ponto forte | Ponto fraco |
|---|---|---|---|---|
| **A** | Tufos de escápula | Um tufo inclinado em gota e duas penas escapulares pequenas sobre cada omoplata. A coluna aparece entre eles. | Lê como **asa presa ao corpo** em 1× e em 2×. A raiz tem forma de pena, não de bloco. | Mostra um pouco mais de asa sobre as costas (dentro do limite medido). |
| **B** | Manto de escapulares | Três penas escapulares em leque para baixo e para fora, como um pequeno manto. | É a mais **orgânica** de perto. | Em 1× o leque se mistura ao outfit e a ligação some. |
| **C** | Raiz na borda | Um pequeno ombro elíptico na borda do corpo. O braço nasce ali. | É a mais **limpa**. Quase nada da asa aparece sobre as costas. | De costas, a asa parece **encostada** atrás do personagem, não presa a ele. |

**Escolhida tecnicamente: A.** É a única das três em que a ligação continua legível no zoom 1×. A cabeça segue livre e não volta a faixa horizontal. As três ficam no catálogo de laboratório (`asas_do_arauto_raiz_a/b/c`) para a sua avaliação. A produção (`asas_do_arauto`) usa a A.

## Preservado

- Pixel art 2D vista de cima, DawnBringer-32, corpo 16×16.
- Classes de camada e o plano de camadas único.
- Comportamento contínuo.
- Sem colisão e sem efeito no gameplay.
- O cosmético **não foi liberado**: continua só no modo laboratório.

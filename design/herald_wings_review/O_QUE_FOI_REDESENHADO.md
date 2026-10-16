# Asas do Arauto — o que foi redesenhado

Esta é uma revisão de **arte e animação**. As camadas, o comportamento contínuo e o resto do
sistema não mudaram.

## 1. Proporção

| | Envergadura | Em corpos de 16 px | Ossos (úmero, antebraço, mão) | Primárias | Secundárias |
|---|---|---|---|---|---|
| Antes | 80 px | 5 | 10, 10, 9 px | 7 | 6 |
| Depois | 54 px | cerca de 3,4 | 5, 5,5, 4,5 px | 5 longas e separadas | 4 |

Tamanho de chibi: a asa continua maior que o personagem, mas não o engole. O outfit volta a ser
lido.

## 2. Conexão com as costas: a causa geométrica

A cabeça chibi ocupa **toda a largura** do sprite até a linha 8. Um braço de asa que sobe direto
da escápula passa atrás da cabeça e reaparece ao lado dela, e é isso que dava a impressão de
"asa saindo da cabeça" ou de "painel atrás do personagem".

Agora o **úmero sai nivelado** da escápula (linha 10) até passar da borda do corpo, e só então o
antebraço e a mão sobem. O V das asas se forma **fora** da silhueta da cabeça, preso aos ombros.

## 3. Vista de costas (refeita)

- A raiz aparece como um **tufo de penas da escápula** na parte de cima das costas: é a única parte
  sobre o corpo.
- Desse tufo, o braço da asa sai para fora e para cima.
- As penas ficam atrás do corpo.
- A leitura é de asa presa ao dorso.

## 4. Vista lateral (redesenhada, não é mais o desenho de frente achatado)

- As duas asas saem do dorso para trás e sobem.
- A **asa próxima** é mais cheia, fica na frente e tem leque e articulação.
- A **asa distante** é mais alta, menor e mais escura, e fica atrás do corpo: é isso que dá
  profundidade.
- Dobrada, a asa fica deitada ao longo das costas, do ombro ao quadril.

## 5. Animação (parte da raiz)

| Fase | Quadros | Movimento |
|---|---|---|
| **Abertura** | 10 | Em cascata, da raiz para fora: o ombro primeiro, o cotovelo um pouco depois, o pulso depois e as penas por último, com uma pequena passagem do ponto antes de assentar. |
| **Respiração** | 16 | O **ombro sobe 1 px** e volta; cotovelo e pulso acompanham; uma **onda corre pelas penas** da raiz às pontas (movimento secundário). |
| **Batida suave** | 8 | Sobe devagar e desce rápido. |
| **Fechamento** | 9 | As penas se recolhem primeiro, depois pulso e cotovelo, e o ombro assenta por último. A asa **encurta em escorço** para trás dos ombros, em vez de cair ao lado do corpo. Por fim, vira partículas. |

## 6. Preservado

- Pixel art 2D vista de cima, DawnBringer-32, corpo 16×16.
- As classes de camada já corrigidas (`behind_body`: penas atrás; na frente, só o braço e o tufo
  da escápula, nunca a cabeça).
- Comportamento contínuo.
- Sem colisão e sem efeito no gameplay.

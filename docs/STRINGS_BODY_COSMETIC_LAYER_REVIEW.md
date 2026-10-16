# STRINGS — Revisão estrutural das camadas dos cosméticos corporais (D-092)

**Estado (2026-10-15):** a correção estrutural está pronta e validada no cliente real. **Nenhum
cosmético foi aprovado nem liberado em produção**: são protótipos de laboratório
(`--cosmetics-lab`), aguardando a sua avaliação visual. Não houve deploy, push nem merge.

## 1. Problema encontrado

No cliente real, alguns cosméticos corporais eram desenhados por cima do personagem:
- cobriam a cabeça, o rosto ou o tronco;
- pareciam sobreposições coladas na frente do sprite;
- perdiam a coerência ao virar.

O pior caso era de costas:
- as asas inteiras ficavam na frente do corpo;
- as labaredas altas das Chamas da Alma passavam para a frente e cobriam a cabeça.

## 2. Causa real

Investiguei separadamente desenho, pivô, camada, profundidade, seleção da folha, lógica de direção
e espelhamento. A causa é uma **combinação**, não um deslocamento em Y. Medi pixel a pixel quanto
da camada frontal cai sobre a cabeça e o tronco (`01_diagnostico/auditoria_de_camadas.md`):

1. **Camada e lógica de direção (renderizador).**
   - A escolha de qual folha vai atrás ou na frente era **implícita**, decidida por `if`s espalhados.
   - Para auras de duas metades havia a regra "de costas, troca a metade de trás com a da frente".
   - Isso é **geometricamente errado** numa projeção de cima: a metade próxima é sempre a mais
     baixa na tela, de frente ou de costas.
   - Resultado: de costas, as labaredas de trás das Chamas da Alma iam para a frente
     (**615 pixels sobre a cabeça**), e o mesmo ocorria na Tecelagem Arcana (137).
2. **Desenho e camada (asas).**
   - De costas, a asa **inteira** (penas, membrana e braço) estava na folha da frente: 2.134 pixels
     sobre a cabeça no Arauto e 1.737 no Abismo.
   - De lado, a asa próxima inteira ia na frente e subia pela nuca: 967 e 689 pixels.
3. **Regra duplicada em três lugares.** O jogo (`CosmeticFx`), a prévia da janela e o laboratório
   tinham cada um a sua cópia da regra, então o que aparecia no laboratório podia não ser o que
   aparecia no jogo.
4. **Nenhuma proteção estrutural.** Nada impedia uma camada frontal de cobrir a cabeça, nem uma
   aura de esconder o corpo.
5. **Espíritos e outros jogadores.** Os espíritos sempre estiveram atrás do dono (0 pixels sobre
   ele), mas o esmaecimento de proteção ignorava outros jogadores, então um espírito grande podia
   cobrir um jogador vizinho.
6. **O que estava certo:** o pivô e a âncora pelos pés (conferidos com a ferramenta de diagnóstico
   no cliente real), o espelhamento, a ordem de profundidade atrás do dono e a compensação do
   tronco na caminhada (feita na revisão das asas).

## 3. Cosméticos afetados

| Cosmético | Estava errado? | Onde |
|---|---|---|
| Asas do Arauto | sim | de costas e de lado |
| Asas do Abismo | sim | de costas e de lado |
| Chamas da Alma | sim | de costas, pelo bug do renderizador |
| Tecelagem Arcana | sim | de costas, pelo mesmo bug |
| Coroa Espectral | não | (0 pixels sobre a cabeça, mas recebeu a mesma proteção) |
| Avatar Carmesim A/B, Guardião das Cordas A/B, Lobo Ancestral, Espírito da Floresta, Sentinela Fantasma | não, sobre o dono | só o esmaecimento sobre outros jogadores |

## 4. Correções feitas

- **Asas:**
  - divididas em parte de trás (penas e membrana) e parte da frente (braço, ossos e articulações);
  - de costas: `n_back` atrás e `n` na frente;
  - de lado: `side` (asa distante mais as penas da próxima) atrás e `side_front` (só o braço da
    próxima) na frente;
  - dentro do corpo, só os **discos das articulações** da raiz ficam na frente.
- **Auras e halo:** a mesma folha de trás e da frente em todas as direções, **sem troca de
  metades**.
- **Espíritos:** nunca têm folha frontal; passam a esmaecer (35%) também sobre outros jogadores
  que encobririam.
- **Asas:** esmaecem a 60% sobre um jogador que esteja atrás do dono. Visto no cliente real: as
  asas abertas cobriam as pernas de Lyra.
- **Regra da cabeça aplicada à arte** (`tools/art/cosmetic_fx_v2.py`, `apply_layer_rules`): pixels
  frontais sobre a cabeça vão para a folha de trás, ou seja, ficam atrás da cabeça em vez de por
  cima.

## 5. Solução estrutural adotada

**Classe de camada explícita** em cada cosmético (`layer_class` no manifesto e no catálogo):

| Classe | Para | Atrás do dono | Na frente do dono | Proteção |
|---|---|---|---|---|
| `behind_body` | asas | penas, membrana, asa distante | só as articulações da raiz (costas, lado) | nunca a cabeça |
| `above_head` | halos, coroas, runas | metade distante | metade próxima, só acima da linha da cabeça | nunca a cabeça; acompanha a cabeça |
| `around_body` | auras corporais | metade de trás | metade próxima (pés e cintura) | nunca a cabeça; sobre o corpo, no máximo 55% |
| `manifest_behind` | espíritos e manifestações | tudo | nada | esmaece sobre qualquer personagem que cobriria |

Como a classe é aplicada:
- **Uma única função decide as camadas:** `CosmeticFx.layer_plan(def, direção)`. Ela é usada pelo
  jogo, pela prévia da janela de Outfit e pelo laboratório; a prancha em Python a espelha.
- **A proteção existe em dois níveis:**
  - a arte gerada já respeita a regra;
  - o shader `client/shaders/cosmetic_front_mask.gdshader` na camada frontal garante, no próprio
    cliente, que **nada da frente cubra a cabeça** e que auras cruzem o corpo a no máximo 55%,
    mesmo que uma arte futura venha errada.
- **Ferramenta de diagnóstico** `CosmeticDebug`: só existe em build de depuração (`--cosmetic-debug`)
  e nunca aparece no jogo exportado. Desenha caixa 16×16, pés, cabeça, tronco, âncora, limites do
  efeito, raízes das asas e a classe e as folhas aplicadas.

**Não mudou:** colisão, hitbox, dano, velocidade, alcance, combate, movimentação, seleção de alvos,
clique, a regra dos espíritos (a cada 10 s, só fora de combate), o limite de 3 manifestações e as
auras ativas em combate.

## 6. Testes executados

| Teste | Resultado |
|---|---|
| Suíte unitária completa (tools/run_tests.ps1) | 603 testes, 38.382 verificações, 0 falhas |
| Testes de cosméticos, com 3 novos de camada | 16 testes, 159 verificações, 0 falhas: classe explícita e plano de camadas por cosmético; nenhuma folha frontal sobre a cabeça (lendo as folhas); asas sobre o corpo só com as articulações |
| Integração com servidor real e bots (tools/run_integration.ps1) | 70 verificações, 0 falhas |
| Compilação de todos os scripts (tools/check_scripts.gd) | 241 scripts, 0 falhas |
| E2E de camadas no cliente real, rodada principal (body_e2e b_a, Bram) | 47 verificações aprovadas, 8 linhas de falha: as 4 caminhadas para a esquerda; o toque caiu em Lyra, parada na diagonal, e abriu o menu dela (não é problema do cosmético). As 4 foram refeitas na fase b_left. |
| E2E de camadas: caminhada para a esquerda (body_e2e b_left) | 8 verificações, 0 falhas |
| E2E de camadas: Lyra vendo Bram (body_e2e b_b, multiplayer) | 9 verificações, 0 falhas: Lyra gravou cada um dos 8 cosméticos de Bram |
| E2E: asas sobre um jogador atrás do dono (body_e2e b_pair) | 3 verificações, 0 falhas (as asas esmaecem a 0,60) |
| E2E de seleção repetido com o código final (cosmetic_e2e: janela, prévia nas 4 direções, sincronização, opções, 10 s fora de combate, relog) | 35 verificações, 0 falhas. Uma expectativa do teste foi ajustada: em 'mostrar todos', as asas podem estar a 60% pelo novo esmaecimento sobre jogador atrás. |
| Auditoria de pixels das camadas frontais (antes e depois) | antes: até 2.134 pixels sobre a cabeça (asas de costas), 615 (Chamas de costas); depois: 0 em todos os cosméticos e direções |

Situações gravadas no cliente real para cada cosmético, em 1366×768 com zoom 2×, com e sem a
ferramenta de diagnóstico:
- parado nas 4 direções;
- andando nas 4 direções;
- troca rápida de direção;
- perto da parede (a prefeitura);
- perto de NPC (o capitão);
- perto de outro jogador (Lyra);
- cena clara (cidade) e cena escura (esgoto).

Os contínuos foram gravados também sobre 8 outfits (Warrior, Archer, Mage, Cleric, Huntsman,
Warden, Thread Weaver e Herald). Os espíritos tiveram a sequência completa de frente, olhando à
esquerda, perto de NPC e no escuro, e foram checados em combate real: nenhum apareceu em 12 s de
luta.

## 7. Limitações ainda existentes

- **A regra da cabeça usa a caixa padrão** (linhas 0–8, uma linha a mais para o tronco que sobe).
  Funciona nos oito outfits testados (Warrior, Archer, Mage, Cleric, Huntsman, Warden, Thread
  Weaver e Herald). Um outfit futuro de cabeça muito mais baixa ou mais alta pode precisar de uma
  caixa própria (o campo `head_box` já existe).
- **De costas, as articulações das asas cobrem um pouco das costas** (dois discos pequenos). É a
  sobreposição controlada que mostra a ligação; se preferir, posso deixá-las só no contorno.
- **O laboratório (`tools/cosmetic_fx_lab`) é uma ferramenta isolada.** A prova de verdade são as
  capturas do cliente real, que estão no pacote.
- **O texto da ferramenta de diagnóstico é pequeno** em zoom 1×.

## 8. Prontos para a sua avaliação visual

Todos os doze cosméticos estão com camada e ancoragem coerentes:
- Asas do Arauto e Asas do Abismo;
- Coroa Espectral;
- Chamas da Alma e Tecelagem Arcana;
- Avatar Carmesim A e B;
- Guardião das Cordas A e B;
- Lobo Ancestral, Espírito da Floresta e Sentinela Fantasma.

Isto **não é aprovação**: só você aprova.

## 9. Ainda precisam de redesenho

Do ponto de vista de camada, nenhum: a correção foi estrutural e não exigiu redesenho. Ressalvas
artísticas que dependem da sua opinião:
- **Coroa Espectral:** de costas, o halo é idêntico ao de frente (é simétrico). Pode ganhar uma
  versão de costas com os glifos invertidos.
- **Tecelagem Arcana:** de lado, a órbita continua a mesma elipse. Uma órbita em escorço, mais
  estreita, ficaria mais crível.
- **Lobo Ancestral:** quando o dono olha para cima ou para baixo, o lobo continua de perfil, porque
  só existe a folha de lado. Uma vista própria de frente e de costas seria um redesenho.

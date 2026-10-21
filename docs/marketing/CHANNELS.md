# Canais oficiais do Throne of Strings

| Rede | Endereço | Uso |
|---|---|---|
| YouTube | https://www.youtube.com/@StringMMORPG | Shorts de gameplay, devlogs, vídeos longos e trailers |
| Instagram | https://www.instagram.com/stringsmmo/ | Reels (os mesmos clipes verticais), carrosséis do bestiário e dos itens, stories |

Toda sessão que trabalhar com divulgação parte daqui. O plano está em
[`PLANO_CANAL.md`](PLANO_CANAL.md).

## Regras para qualquer conteúdo publicado
- **Só material real do jogo:** capturas e vídeos gravados do cliente de verdade, com
  `tools/marketing/record_clips.py`. Nada de arte, música ou trechos de outros jogos, e nada de
  prometer o que ainda não existe no jogo.
- **A história é do dono do projeto:** posts sobre o mundo usam apenas o que está em `docs/lore/`.
  Os segredos (o Tecelão Corrompido, o Caos, o Trono das Cordas) são revelados aos poucos, como no
  próprio jogo.
- **Nomes do jogo em inglês, como aparecem na tela:** Hollowmere, Frostfen Reach, Hoarfrost Wyrm…
  O texto ao redor fica em português.
- **Publicação:** só o dono do projeto publica, ou autoriza cada publicação. Uma sessão do Claude
  prepara os arquivos, os textos e o calendário.

## Vídeos gravados do jogo
`python3 tools/marketing/record_clips.py [cena ...]` grava cenas reais (servidor local mais um
cliente gravado pelo Movie Maker do Godot, a 24 fps em tempo real) e gera, para cada cena:
- `<cena>_9x16.mp4`: 1080x1920, com uma legenda no topo, para Shorts, Reels e TikTok;
- `<cena>_16x9.mp4`: 1920x1080, a tela inteira com o HUD, para os vídeos do YouTube;
- `<cena>_thumb.png`: um quadro em 1920x1080, como base para a miniatura.

Os vídeos vão para `docs/marketing/clips/`, que fica fora do git porque os arquivos são grandes.
As cenas atuais são `tour`, `mage`, `boss`, `runes` e `warrior`. Para criar uma cena nova, basta
adicionar uma entrada em `SCENES` no script: uma linha do tempo de comandos de admin, palavras
de magia e ações de dev, as mesmas de `docs/TESTING.md`.

Requisitos: Linux com `xvfb-run`, Godot 4.7.1 e `pip install pillow imageio-ffmpeg`.

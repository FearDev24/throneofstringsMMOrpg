"""Herald's Wings art review package (2026-10-16): old vs new sheets, before/after in the real
client and in the preview, GIFs, root close-ups, what was redrawn.

    python tools/art/herald_wings_review.py <before_sheets_dir> <lab_before> <lab_after> <e2e_before_b_a> <e2e_after> <e2e_preview_lab_a> <tests_json> <out>"""
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cosmetic_fx_review as R                       # noqa: E402
import body_layer_board as LB                        # noqa: E402
import wings_anatomy_review as WR                    # noqa: E402

ROOT = R.ROOT
FONT = R.FONT
FX = os.path.join(ROOT, "design", "cosmetic_fx_v2")
FID = "asas_do_arauto"
CENTRE = [532, 336]                                  # where the camera keeps the own character


def frames_of_burst(d, name):
    p = os.path.join(d, name + ".json")
    if os.path.exists(p):
        return WR.burst_frames(d, name)
    png = os.path.join(d, name + ".png")
    return [(png, {"t": 0, "at": CENTRE})] if os.path.exists(png) else []


def crop(p, at, sc=2):
    x, y = int(at[0]), int(at[1])
    im = Image.open(p).convert("RGB").crop((x - 115, y - 100, x + 115, y + 32))
    return im.resize((im.width * sc, im.height * sc), Image.NEAREST)


def pair_gif(before, after, out, labels=("ANTES", "DEPOIS")):
    n = max(len(before), len(after))
    ims, durs = [], []
    for k in range(n):
        a = crop(before[min(k, len(before) - 1)][0], before[min(k, len(before) - 1)][1]["at"])
        b = crop(after[min(k, len(after) - 1)][0], after[min(k, len(after) - 1)][1]["at"])
        c = Image.new("RGB", (a.width + b.width + 12, a.height + 24), (20, 19, 27))
        c.paste(a, (0, 24))
        c.paste(b, (a.width + 12, 24))
        d = ImageDraw.Draw(c)
        d.text((6, 5), labels[0], fill=(235, 235, 240), font=FONT)
        d.text((a.width + 18, 5), labels[1], fill=(235, 235, 240), font=FONT)
        ims.append(c.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
        durs.append(70)
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=durs, loop=0, optimize=True, disposal=1)


def main(before_sheets, lab_before, lab_after, e2e_before, e2e_after, e2e_prev, tests_json, out):
    if os.path.exists(out):
        shutil.rmtree(out)
    D = {k: os.path.join(out, k) for k in ("01_spritesheets", "02_antes_depois", "03_cliente_real", "04_previa", "05_close_da_raiz", "06_testes")}
    for d in D.values():
        os.makedirs(d)
    os.makedirs(os.path.join(D["01_spritesheets"], "antigo"))
    os.makedirs(os.path.join(D["01_spritesheets"], "novo"))
    for f in os.listdir(os.path.join(before_sheets, "sheets")):
        if f.startswith(FID):
            shutil.copy(os.path.join(before_sheets, "sheets", f), os.path.join(D["01_spritesheets"], "antigo", f))
    for f in os.listdir(os.path.join(FX, "sheets")):
        if f.startswith(FID):
            shutil.copy(os.path.join(FX, "sheets", f), os.path.join(D["01_spritesheets"], "novo", f))
    man_old = json.load(open(os.path.join(before_sheets, "manifest.json"), encoding="utf-8"))
    man_new = json.load(open(os.path.join(FX, "manifest.json"), encoding="utf-8"))
    LB.board_dirs(before_sheets, man_old, FID, "herald", os.path.join(D["01_spritesheets"], "antigo", "prancha_4_direcoes.png"))
    LB.board_dirs(FX, man_new, FID, "herald", os.path.join(D["01_spritesheets"], "novo", "prancha_4_direcoes.png"))
    for v in ("s", "n", "e", "w"):
        WB_strip(FX, man_new, os.path.join(D["01_spritesheets"], "novo", "todos_os_quadros_%s.png" % {"s": "frente", "n": "costas", "e": "direita", "w": "esquerda"}[v]), v)
    # before / after: real client (the same situations) and lab
    A = os.path.join(e2e_after, "w_a")
    pairs = [("frente", "asas_arauto_parado_frente_anim", "z2_arauto_parado_frente"), ("costas", "asas_arauto_parado_costas_anim", "z2_arauto_parado_costas"),
             ("direita", "asas_arauto_parado_direita_anim", "z2_arauto_parado_direita"), ("esquerda", "asas_arauto_parado_esquerda_anim", "z2_arauto_parado_esquerda"),
             ("andando_direita", "asas_arauto_andando_direita", "z2_arauto_andando_direita"), ("andando_esquerda", "asas_arauto_andando_esquerda", "z2_arauto_andando_esquerda"),
             ("andando_baixo", "asas_arauto_andando_baixo", "z2_arauto_andando_baixo"), ("andando_cima", "asas_arauto_andando_cima", "z2_arauto_andando_cima"),
             ("troca_rapida", "asas_arauto_troca_rapida", "z2_arauto_virando")]
    done = []
    for lb, b, a in pairs:
        fb, fa = frames_of_burst(e2e_before, b), frames_of_burst(A, a)
        if fb and fa:
            pair_gif(fb, fa, os.path.join(D["02_antes_depois"], "cliente_real_%s.gif" % lb))
            done.append(lb)
    for key, sub, name in (("4_direcoes", "views", FID + "_x2"), ("ampliado", "views", FID + "_x4"), ("andando", "walk", FID)):
        p1, _ = R.frames_of(os.path.join(lab_before, sub), name)
        p2, _ = R.frames_of(os.path.join(lab_after, sub), name)
        WR.side_by_side([p1, p2], ["ANTES", "DEPOIS"], os.path.join(D["02_antes_depois"], "previa_%s.gif" % key))
    # real client, after: every situation asked for
    real = [("z2_arauto_parado_frente", "Frente"), ("z2_arauto_parado_costas", "Costas"), ("z2_arauto_parado_esquerda", "Lado esquerdo"),
            ("z2_arauto_parado_direita", "Lado direito"), ("z2_arauto_andando_direita", "Andando: direita"), ("z2_arauto_andando_esquerda", "Andando: esquerda"),
            ("z2_arauto_andando_baixo", "Andando: baixo"), ("z2_arauto_andando_cima", "Andando: cima"), ("z2_arauto_virando", "Troca rápida de direção"),
            ("z2_arauto_abertura", "Abertura (ao equipar)"), ("z2_arauto_recolhendo", "Fechamento (ao desequipar)"),
            ("z1_arauto_parado_frente", "Zoom 1×: frente"), ("z1_arauto_parado_direita", "Zoom 1×: lado"), ("z1_arauto_andando", "Zoom 1×: andando")]
    for name, _ in real:
        z = 1 if name.startswith("z1") else 2
        WR.real_gif(A, name, z, os.path.join(D["03_cliente_real"], name + ".gif"), 2 if z == 2 else 4)
    B = os.path.join(e2e_after, "w_b")
    for name in ("z2_dois_personagens", "z2_dois_personagens_lado"):
        WR.real_gif(B, name, 2, os.path.join(D["03_cliente_real"], name + ".gif"), 2)
    real += [("z2_dois_personagens", "Dois personagens lado a lado (Guerreiro e Arauto, a mesma asa)"), ("z2_dois_personagens_lado", "Os dois de lado")]
    # preview (the Outfit window) + lab GIFs
    for f in ("12_previa_dir0", "12_previa_dir1", "12_previa_dir2", "12_previa_dir3", "13_previa_sem_efeito", "14_previa_ampliada"):
        p = os.path.join(e2e_prev, f + ".png")
        if os.path.exists(p):
            Image.open(p).crop((290, 40, 780, 300)).save(os.path.join(D["04_previa"], "janela_" + f + ".png"))
    for key, sub, name in (("4_direcoes", "views", FID + "_x2"), ("ampliado", "views", FID + "_x4"), ("andando", "walk", FID), ("intensidades", "compare", FID)):
        WR.lab_gif(lab_after, sub, name, os.path.join(D["04_previa"], "laboratorio_%s.gif" % key))
    # root close-ups: real frames enlarged with the anatomy marked, and the boards
    shots = [("z2_arauto_parado_frente", 6, "s", "Frente: os braços saem nivelados de trás dos ombros (linha 10) e sobem fora da cabeça"),
             ("z2_arauto_parado_costas", 6, "n", "Costas: o tufo da escápula no alto das costas; o braço sai dele para fora e para cima"),
             ("z2_arauto_parado_direita", 6, "e", "Direita: a raiz no dorso; a asa próxima na frente, a distante atrás e mais alta"),
             ("z2_arauto_parado_esquerda", 6, "w", "Esquerda: o mesmo, espelhado"),
             ("z2_arauto_abertura", 1, "s", "Repouso: dobradas para trás dos ombros"),
             ("z2_arauto_abertura", 16, "s", "Abertura completa")]
    closeups = []
    for name, k, view, lb in shots:
        o = os.path.join(D["05_close_da_raiz"], "raiz_%s_%02d.png" % (name, k))
        WR.annotated_real(A, name, k, view, 2, o, lb, half=(34, 34, 8), sc=6)      # a real close-up of the root
        closeups.append((os.path.basename(o), lb))
    B_ = os.path.join(D["05_close_da_raiz"], "prancha_4_direcoes.png")
    LB.board_dirs(FX, man_new, FID, "herald", B_)
    LB.board_outfits(FX, man_new, FID, os.path.join(D["05_close_da_raiz"], "prancha_8_outfits.png"))
    WR_legend = WR.B.legend(900)
    WR_legend.save(os.path.join(D["05_close_da_raiz"], "_legenda.png"))
    tests = json.load(open(tests_json, encoding="utf-8"))
    open(os.path.join(D["06_testes"], "RESULTADOS.md"), "w", encoding="utf-8").write(
        "# Testes\n\n| Teste | Resultado |\n|---|---|\n" + "\n".join("| %s | %s |" % (a, b) for a, b in tests["rows"]) + "\n")
    shutil.copy(os.path.join(ROOT, "design", "herald_wings_review", "O_QUE_FOI_REDESENHADO.md"), os.path.join(out, "O_QUE_FOI_REDESENHADO.md"))
    catalogue(out, done, real, closeups, tests)
    print("package:", out)


def WB_strip(fx, man, out, view, sc=3):
    m = man[FID]
    W, H, n = m["w"], m["h"], m["frames"]
    cols = 11
    img = Image.new("RGBA", (cols * (W * sc + 3), ((n + cols - 1) // cols) * (H * sc + 3)), (20, 19, 27, 255))
    for i in range(n):
        c, _, _, _ = LB.compose(fx, m, FID, view, i, "herald")
        img.paste(c.resize((W * sc, H * sc), Image.NEAREST), ((i % cols) * (W * sc + 3), (i // cols) * (H * sc + 3)))
    img.save(out)


CSS = """:root{--bg:#14131b;--card:#1d1c27;--ink:#ebebf0;--dim:#a9a8b8;--acc:#fbf236}
body{background:var(--bg);color:var(--ink);font:15px/1.5 system-ui,sans-serif;margin:0;padding:16px}
main{max-width:1240px;margin:auto} img{image-rendering:pixelated;max-width:100%;height:auto}
.card{background:var(--card);border-radius:10px;padding:14px 18px;margin:18px 0} .row{display:flex;flex-wrap:wrap;gap:10px;align-items:flex-start}
figure{margin:6px 0;max-width:100%} figcaption{color:var(--dim);font-size:.85em} nav a{color:var(--acc);margin-right:10px}
.warn{border-left:4px solid var(--acc);padding:6px 12px;background:#24232f} td,th{padding:4px 10px;border-bottom:1px solid #333;text-align:left} table{border-collapse:collapse}"""


def catalogue(out, done, real, closeups, tests):
    txt = open(os.path.join(ROOT, "design", "herald_wings_review", "O_QUE_FOI_REDESENHADO.md"), encoding="utf-8").read()
    body = "".join("<p>%s</p>" % p.replace("**", "").replace("\n", "<br>") for p in txt.split("\n\n") if not p.startswith("#"))
    ba = "".join('<figure><img src="02_antes_depois/cliente_real_%s.gif"><figcaption>Cliente real: %s</figcaption></figure>' % (d, d.replace("_", " ")) for d in done)
    pv = "".join('<figure><img src="02_antes_depois/previa_%s.gif"><figcaption>Prévia (laboratório): %s</figcaption></figure>' % (k, k.replace("_", " ")) for k in ("4_direcoes", "andando", "ampliado"))
    rg = "".join('<figure><img src="03_cliente_real/%s.gif"><figcaption>%s</figcaption></figure>' % (n, l) for n, l in real)
    cu = "".join('<figure><img src="05_close_da_raiz/%s"><figcaption>%s</figcaption></figure>' % (f, l) for f, l in closeups)
    jw = "".join('<figure><img src="04_previa/janela_%s.png"><figcaption>%s</figcaption></figure>' % (f, c) for f, c in
                 (("12_previa_dir0", "Janela: frente"), ("12_previa_dir1", "Janela: direita"), ("12_previa_dir2", "Janela: esquerda"), ("12_previa_dir3", "Janela: costas")))
    trows = "".join("<tr><td>%s</td><td>%s</td></tr>" % (a, b) for a, b in tests["rows"])
    html = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Strings — Asas do Arauto</title><style>%s</style></head><body><main>
<h1>Strings — Asas do Arauto: revisão de arte e animação</h1>
<p class="warn"><b>Para sua avaliação visual.</b> Nada aprovado nem liberado em produção (protótipo de laboratório).</p>
<nav><a href="#o-que">O que mudou</a><a href="#ba">Antes × depois</a><a href="#real">Cliente real</a><a href="#raiz">Close da raiz</a><a href="#previa">Prévia</a><a href="#testes">Testes</a></nav>
<section class="card" id="o-que"><h2>O que foi redesenhado</h2>%s</section>
<section class="card" id="ba"><h2>Antes × depois</h2><div class="row">%s</div><div class="row">%s</div>
<figure><img src="01_spritesheets/antigo/prancha_4_direcoes.png"><figcaption>Antes: prancha nas 4 direções</figcaption></figure>
<figure><img src="01_spritesheets/novo/prancha_4_direcoes.png"><figcaption>Depois: prancha nas 4 direções</figcaption></figure></section>
<section class="card" id="real"><h2>Cliente real (1366×768, zoom 2× e 1×, ampliado para ver)</h2><div class="row">%s</div></section>
<section class="card" id="raiz"><h2>Close da raiz da asa</h2><img src="05_close_da_raiz/_legenda.png"><div class="row">%s</div>
<figure><img src="05_close_da_raiz/prancha_8_outfits.png"><figcaption>Sobre oito outfits</figcaption></figure></section>
<section class="card" id="previa"><h2>Prévia da janela de Outfit</h2><div class="row">%s</div>
<figure><img src="04_previa/laboratorio_ampliado.gif"><figcaption>Laboratório, ampliado</figcaption></figure></section>
<section class="card" id="testes"><h2>Testes</h2><table>%s</table></section>
</main></body></html>""" % (CSS, body, ba, pv, rg, cu, jw, trows)
    open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(html)


if __name__ == "__main__":
    main(*sys.argv[1:9])

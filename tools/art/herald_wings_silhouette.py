"""Herald's Wings silhouette review package (2026-10-16): two silhouette proposals (p1 compact and
anatomical, p2 majestic angel) against the current candidate A, in the four facings, in motion and
on four outfits in the real client, sheets, sheet GIFs, comparison boards, tests. No winner chosen.

    python tools/art/herald_wings_silhouette.py <e2e_w_sil> <tests_json> <out>"""
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import body_layer_board as LB                        # noqa: E402
import herald_wings_final as HF                      # noqa: E402
import herald_wings_review as HR                     # noqa: E402
import wings_anatomy_review as WR                    # noqa: E402

ROOT = HF.ROOT
FX = HF.FX
DOC = os.path.join(ROOT, "design", "herald_wings_silhouette", "REVISAO_DE_SILHUETA.md")
DESIGNS = [("a", "asas_do_arauto_raiz_a", "Atual: alternativa A"), ("p1", "asas_do_arauto_p1", "Proposta 1: compactas e anatômicas"),
           ("p2", "asas_do_arauto_p2", "Proposta 2: angelicais majestosas")]
SHOTS = [("abertura", "Abertura", 2), ("parado_frente", "Frente", 2), ("parado_costas", "Costas", 2), ("parado_direita", "Direita", 2),
         ("parado_esquerda", "Esquerda", 2), ("andando_direita", "Andando: direita", 2), ("andando_esquerda", "Andando: esquerda", 2),
         ("andando_cima", "Andando: cima", 2), ("andando_baixo", "Andando: baixo", 2), ("virando", "Troca rápida de direção", 2),
         ("recolhendo_costas", "Recolhimento (de costas)", 2), ("z1_frente", "Zoom 1×: frente", 1), ("z1_costas", "Zoom 1×: costas", 1),
         ("z1_direita", "Zoom 1×: direita", 1)]
OUTFITS = ["huntsman", "warrior", "mage", "cleric", "herald"]
DIRS = [("frente", "Frente"), ("costas", "Costas"), ("direita", "Direita")]


def burst_name(k, shot):
    return "sil_%s_%s" % (k, shot)


def trio_gif(d, shot, z, out):
    """A, P1 and P2 side by side, the same real-client situation, frame by frame."""
    seqs = [WR.burst_frames(d, burst_name(k, shot)) for k, _, _ in DESIGNS]
    n = max(len(s) for s in seqs)
    sc = 2 if z == 2 else 4
    ims, durs = [], []
    for i in range(n):
        row = []
        for s, (_, _, lb) in zip(seqs, DESIGNS):
            p, m = s[min(i, len(s) - 1)]
            row.append(HF.labelled(HF.real_crop(p, m["at"], z, sc), lb))
        ims.append(HF.hstack(row).quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
        s0 = seqs[0]
        durs.append(max(30, (s0[i + 1][1]["t"] - s0[i][1]["t"]) if i + 1 < len(s0) else 90))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=durs, loop=0, optimize=True, disposal=1)


def still(d, name, k, z, sc):
    fr = WR.burst_frames(d, name)
    p, m = fr[min(k, len(fr) - 1)]
    return HF.real_crop(p, m["at"], z, sc)


def board_real(d, out):
    """Rows A / P1 / P2; columns front, back, side at 2x and back at 1x (real client)."""
    rows = []
    for k, _, lb in DESIGNS:
        cells = [HF.labelled(still(d, burst_name(k, "parado_" + s), 8, 2, 3), c + " 2×") for s, c in DIRS]
        cells.append(HF.labelled(still(d, burst_name(k, "z1_costas"), 6, 1, 6), "Costas 1×"))
        cells.append(HF.labelled(still(d, burst_name(k, "z1_direita"), 6, 1, 6), "Direita 1×"))
        rows.append(HF.labelled(HF.hstack(cells), lb, 26))
    HF.vstack(rows, 16).save(out)


def board_outfits_real(d, k, lb, out):
    """One design on five outfits (rows) in three facings (columns), the real client."""
    rows = []
    for o in OUTFITS:
        cells = []
        for s, c in DIRS:
            name = burst_name(k, "parado_" + s) if o == "huntsman" else burst_name(k, "%s_%s" % (o, s))
            cells.append(HF.labelled(still(d, name, 3, 2, 2), "%s · %s" % (o, c)))
        rows.append(HF.hstack(cells))
    HF.labelled(HF.vstack(rows), lb + " sobre cinco outfits (cliente real, zoom 2×)", 26).save(out)


def silhouette_overlay(man, out, sc=6):
    """The three open silhouettes, outlined over each other, front and back (from the sheets)."""
    cols = [(255, 210, 90), (110, 220, 255), (255, 110, 200)]
    panels = []
    for view, vn in (("s", "Frente"), ("n", "Costas"), ("e", "Direita")):
        base = None
        for (k, fid, _), col in zip(DESIGNS, cols):
            m = man[fid]
            comp, _, _, _ = LB.compose(FX, m, fid, view, m["phases"]["loop"][0] + 4, "herald")
            bare = Image.new("RGBA", (m["w"], m["h"]), LB.WB.BG)
            bare.alpha_composite(LB.WB.body("herald", view), (m["anchor"][0] - 8, m["anchor"][1] - 15))
            if base is None:
                base = bare.convert("RGB").resize((m["w"] * sc, m["h"] * sc), Image.NEAREST)
                dr = ImageDraw.Draw(base)
            # the wing's own pixels: what differs from the bare body
            a, b = comp.load(), bare.load()
            for y in range(m["h"]):
                for x in range(m["w"]):
                    if a[x, y] != b[x, y]:
                        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                            if not (0 <= nx < m["w"] and 0 <= ny < m["h"]) or a[nx, ny] == b[nx, ny]:
                                X0, Y0 = x * sc, y * sc
                                if nx > x:
                                    dr.line((X0 + sc - 1, Y0, X0 + sc - 1, Y0 + sc - 1), fill=col, width=2)
                                elif nx < x:
                                    dr.line((X0, Y0, X0, Y0 + sc - 1), fill=col, width=2)
                                elif ny > y:
                                    dr.line((X0, Y0 + sc - 1, X0 + sc - 1, Y0 + sc - 1), fill=col, width=2)
                                else:
                                    dr.line((X0, Y0, X0 + sc - 1, Y0), fill=col, width=2)
        panels.append(HF.labelled(base, vn))
    key = Image.new("RGB", (900, 24), (20, 19, 27))
    kd = ImageDraw.Draw(key)
    for i, ((_, _, lb), col) in enumerate(zip(DESIGNS, cols)):
        kd.rectangle((8 + i * 300, 7, 22 + i * 300, 17), fill=col)
        kd.text((28 + i * 300, 5), lb, fill=(235, 235, 240), font=HF.FONT)
    HF.vstack([key, HF.hstack(panels)], 6).save(out)


def main(e2e, tests_json, out):
    if os.path.exists(out):
        shutil.rmtree(out)
    man = json.load(open(os.path.join(FX, "manifest.json"), encoding="utf-8"))
    D = {k: os.path.join(out, k) for k in ("01_proposta_1", "02_proposta_2", "03_comparacao_com_A", "04_testes")}
    for d in D.values():
        os.makedirs(d)
    for (k, fid, lb), dk in ((DESIGNS[1], "01_proposta_1"), (DESIGNS[2], "02_proposta_2")):
        P = D[dk]
        os.makedirs(os.path.join(P, "folhas"))
        for f in os.listdir(os.path.join(FX, "sheets")):
            if f.startswith(fid):
                shutil.copy(os.path.join(FX, "sheets", f), os.path.join(P, "folhas", f))
        LB.board_dirs(FX, man, fid, "herald", os.path.join(P, "prancha_4_direcoes.png"))
        LB.board_outfits(FX, man, fid, os.path.join(P, "prancha_8_outfits.png"))
        for v, vn in (("s", "frente"), ("n", "costas"), ("e", "direita"), ("w", "esquerda")):
            HF.sheet_gif(man, fid, v, "herald", os.path.join(P, "folha_animada_%s.gif" % vn))
        for shot, _, z in SHOTS:
            WR.real_gif(e2e, burst_name(k, shot), z, os.path.join(P, "cliente_%s.gif" % shot), 2 if z == 2 else 4)
        board_outfits_real(e2e, k, lb, os.path.join(P, "cliente_outfits.png"))
    C = D["03_comparacao_com_A"]
    board_real(e2e, os.path.join(C, "prancha_A_P1_P2_cliente_real.png"))
    silhouette_overlay(man, os.path.join(C, "silhuetas_sobrepostas.png"))
    board_outfits_real(e2e, "a", DESIGNS[0][2], os.path.join(C, "A_cliente_outfits.png"))
    for shot, _, z in SHOTS:
        trio_gif(e2e, shot, z, os.path.join(C, "A_P1_P2_%s.gif" % shot))
    tests = json.load(open(tests_json, encoding="utf-8"))
    tests["rows"].append(["Envergadura máxima medida nas folhas", "A: %d px · P1: %d px · P2: %d px" % tuple(HF.span(fid) for _, fid, _ in DESIGNS)])
    open(os.path.join(D["04_testes"], "RESULTADOS.md"), "w", encoding="utf-8").write(
        "# Testes\n\n| Teste | Resultado |\n|---|---|\n" + "\n".join("| %s | %s |" % (a, b) for a, b in tests["rows"]) + "\n")
    shutil.copy(DOC, os.path.join(out, "REVISAO_DE_SILHUETA.md"))
    catalogue(out, tests)
    print("package:", out)


def catalogue(out, tests):
    fig = lambda src, cap: '<figure><img src="%s" loading="lazy"><figcaption>%s</figcaption></figure>' % (src, cap)
    trio = "".join(fig("03_comparacao_com_A/A_P1_P2_%s.gif" % s, "A · P1 · P2 — " + c) for s, c, _ in SHOTS)
    props = ""
    for (k, fid, lb), dk in ((DESIGNS[1], "01_proposta_1"), (DESIGNS[2], "02_proposta_2")):
        props += "<section class='card' id='%s'><h2>%s</h2><div class='row'>%s</div>%s%s%s</section>" % (
            k, lb, "".join([fig("%s/cliente_%s.gif" % (dk, s), c) for s, c, _ in SHOTS] +
                           [fig("%s/folha_animada_%s.gif" % (dk, v), "Folha animada: " + v) for v in ("frente", "costas", "direita", "esquerda")]),
            fig("%s/cliente_outfits.png" % dk, "Cinco outfits no cliente real"),
            fig("%s/prancha_4_direcoes.png" % dk, "Prancha nas 4 direções (anatomia marcada)"),
            fig("%s/prancha_8_outfits.png" % dk, "Oito outfits (folhas)"))
    trows = "".join("<tr><td>%s</td><td>%s</td></tr>" % (a, b) for a, b in tests["rows"])
    html = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Asas do Arauto — silhueta</title><style>%s</style></head><body><main>
<h1>Strings — Asas do Arauto: revisão de silhueta</h1>
<p class="warn"><b>Duas propostas para você comparar e escolher.</b> Nenhuma vencedora escolhida, nada integrado nem liberado (só laboratório). Sem push, deploy ou merge.</p>
<nav><a href="#cmp">A × P1 × P2</a><a href="#p1">Proposta 1</a><a href="#p2">Proposta 2</a><a href="#testes">Testes</a><a href="#doc">Diferenças</a></nav>
<section class="card" id="cmp"><h2>Comparação direta com a alternativa A</h2>
%s%s%s<div class="row">%s</div></section>
%s
<section class="card" id="testes"><h2>Testes</h2><table>%s</table></section>
<section class="card" id="doc">%s</section>
</main></body></html>""" % (HR.CSS, fig("03_comparacao_com_A/prancha_A_P1_P2_cliente_real.png", "Cliente real: frente, costas e lado em 2×; costas e lado em 1×"),
                             fig("03_comparacao_com_A/silhuetas_sobrepostas.png", "As três silhuetas abertas sobrepostas (contornos)"),
                             fig("03_comparacao_com_A/A_cliente_outfits.png", "A atual sobre cinco outfits"), trio, props, trows,
                             HF.md_html(open(DOC, encoding="utf-8").read()))
    open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(html)


if __name__ == "__main__":
    main(*sys.argv[1:4])

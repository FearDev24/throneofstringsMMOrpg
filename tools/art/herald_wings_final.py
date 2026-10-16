"""Herald's Wings final-candidates package (2026-10-16): the three back-root alternatives (A/B/C)
in the four facings and in motion in the real client, the comparison board, the chosen one (A)
before/after pass 4, two players, the Outfit-window preview, root close-ups, tests.

    python tools/art/herald_wings_final.py <before_sheets_dir> <e2e_alt_w_alt> <e2e_before_w_a> <e2e_after_dir> <e2e_preview_lab_a> <tests_json> <out>"""
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import body_layer_board as LB                        # noqa: E402
import herald_wings_review as HR                     # noqa: E402
import wings_anatomy_review as WR                    # noqa: E402

ROOT = HR.ROOT
FONT = HR.FONT
FX = HR.FX
FID = HR.FID
DOC = os.path.join(ROOT, "design", "herald_wings_final", "ACABAMENTO_FINAL.md")
ALTS = [("a", "A — Tufos de escápula (escolhida)"), ("b", "B — Manto de escapulares"), ("c", "C — Raiz na borda")]
ALT_SHOTS = [("abertura", "Abertura", 2), ("parado_frente", "Frente", 2), ("parado_costas", "Costas", 2),
             ("parado_direita", "Direita", 2), ("parado_esquerda", "Esquerda", 2), ("andando_direita", "Andando: direita", 2),
             ("andando_cima", "Andando: cima", 2), ("recolhendo_costas", "Fechamento (de costas)", 2),
             ("z1_frente", "Zoom 1×: frente", 1), ("z1_costas", "Zoom 1×: costas", 1), ("z1_direita", "Zoom 1×: direita", 1)]
BG = (20, 19, 27)


def labelled(im, text, h=22):
    o = Image.new("RGB", (im.width, im.height + h), BG)
    o.paste(im, (0, h))
    ImageDraw.Draw(o).text((6, 4), text, fill=(235, 235, 240), font=FONT)
    return o


def hstack(ims, gap=10):
    c = Image.new("RGB", (sum(i.width for i in ims) + gap * (len(ims) - 1), max(i.height for i in ims)), BG)
    x = 0
    for i in ims:
        c.paste(i, (x, 0))
        x += i.width + gap
    return c


def vstack(ims, gap=10):
    c = Image.new("RGB", (max(i.width for i in ims), sum(i.height for i in ims) + gap * (len(ims) - 1)), BG)
    y = 0
    for i in ims:
        c.paste(i, (0, y))
        y += i.height + gap
    return c


def real_crop(p, at, z, sc):
    im = Image.open(p).convert("RGB").crop(WR.crop_box(at, z, (60, 52, 16)))
    return im.resize((im.width * sc, im.height * sc), Image.NEAREST)


def alts_gif(d, shot, z, out):
    """The three alternatives side by side, the same real-client situation, frame by frame."""
    seqs = [WR.burst_frames(d, "alt_%s_%s" % (k, shot)) for k, _ in ALTS]
    n = max(len(s) for s in seqs)
    sc = 2 if z == 2 else 4
    ims, durs = [], []
    for i in range(n):
        row = [labelled(real_crop(*s[min(i, len(s) - 1)][0:1], s[min(i, len(s) - 1)][1]["at"], z, sc), lb) for s, (_, lb) in zip(seqs, ALTS)]
        ims.append(hstack(row).quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
        s0 = seqs[0]
        durs.append(max(30, (s0[i + 1][1]["t"] - s0[i][1]["t"]) if i + 1 < len(s0) else 90))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=durs, loop=0, optimize=True, disposal=1)


def comparison_board(d, man, out):
    """Rows A/B/C; columns: real client back 2x, side 2x, back 1x, and the sheet's root close-up."""
    rows = []
    for k, lb in ALTS:
        fid = FID + "_raiz_" + k
        cells = []
        for shot, cap, z, f in (("parado_costas", "Costas 2×", 2, 6), ("parado_direita", "Direita 2×", 2, 6), ("z1_costas", "Costas 1×", 1, 5)):
            fr = WR.burst_frames(d, "alt_%s_%s" % (k, shot))
            p, m = fr[min(f, len(fr) - 1)]
            cells.append(labelled(real_crop(p, m["at"], z, 2 if z == 2 else 4), cap))
        m = man[fid]
        f = m["phases"]["loop"][0]
        for v, cap in (("n", "Folha: raiz de costas 6×"), ("e", "Folha: lado 6×")):
            comp, bx, by, _ = LB.compose(FX, m, fid, v, f, "huntsman")
            box = (max(0, bx - 14), max(0, by - 10), min(m["w"], bx + 30), min(m["h"], by + 18))
            cells.append(labelled(comp.crop(box).convert("RGB").resize(((box[2] - box[0]) * 6, (box[3] - box[1]) * 6), Image.NEAREST), cap))
        row = hstack(cells)
        rows.append(labelled(row, lb, 26))
    vstack(rows, 16).save(out)


def sheet_gif(man, fid, view, outfit, out, sc=5):
    m = man[fid]
    ims = []
    for i in range(m["frames"]):
        comp, _, _, _ = LB.compose(FX, m, fid, view, i, outfit)
        ims.append(comp.convert("RGB").resize((m["w"] * sc, m["h"] * sc), Image.NEAREST)
                   .quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=m.get("frame_ms", 95), loop=0, optimize=True, disposal=1)


def span(fid):
    """The widest opaque extent over every frame of the main sheet, in pixels."""
    im = Image.open(os.path.join(FX, "sheets", fid + ".png")).convert("RGBA")
    m = json.load(open(os.path.join(FX, "manifest.json"), encoding="utf-8"))[fid]
    best = 0
    for i in range(m["frames"]):
        bb = im.crop((i * m["w"], 0, i * m["w"] + m["w"], m["h"])).getchannel("A").getbbox()
        if bb:
            best = max(best, bb[2] - bb[0])
    return best


def main(before_sheets, e2e_alt, e2e_before, e2e_after, e2e_prev, tests_json, out):
    if os.path.exists(out):
        shutil.rmtree(out)
    names = ("01_alternativas", "02_comparacao", "03_antes_depois", "04_cliente_real_A", "05_previa", "06_close_da_raiz", "07_testes")
    D = {k: os.path.join(out, k) for k in names}
    for d in D.values():
        os.makedirs(d)
    man = json.load(open(os.path.join(FX, "manifest.json"), encoding="utf-8"))
    man_old = json.load(open(os.path.join(before_sheets, "manifest.json"), encoding="utf-8"))
    # 1. each alternative: its sheets, the 4-facing board, sheet GIFs, real-client GIFs
    for k, lb in ALTS:
        fid = FID + "_raiz_" + k
        A = os.path.join(D["01_alternativas"], k)
        os.makedirs(os.path.join(A, "folhas"))
        for f in os.listdir(os.path.join(FX, "sheets")):
            if f.startswith(fid):
                shutil.copy(os.path.join(FX, "sheets", f), os.path.join(A, "folhas", f))
        LB.board_dirs(FX, man, fid, "huntsman", os.path.join(A, "prancha_4_direcoes.png"))
        for v, vn in (("s", "frente"), ("n", "costas"), ("e", "direita"), ("w", "esquerda")):
            sheet_gif(man, fid, v, "huntsman", os.path.join(A, "folha_animada_%s.gif" % vn))
        for shot, _, z in ALT_SHOTS:
            WR.real_gif(e2e_alt, "alt_%s_%s" % (k, shot), z, os.path.join(A, "cliente_%s.gif" % shot), 2 if z == 2 else 4)
    # 2. comparison: the board and the three side by side in motion
    comparison_board(e2e_alt, man, os.path.join(D["02_comparacao"], "prancha_comparativa_ABC.png"))
    for shot, _, z in ALT_SHOTS:
        alts_gif(e2e_alt, shot, z, os.path.join(D["02_comparacao"], "ABC_%s.gif" % shot))
    # 3. before (pass 4) / after (final, A) in the real client and on the sheets
    pairs = [("frente", "z2_arauto_parado_frente"), ("costas", "z2_arauto_parado_costas"), ("direita", "z2_arauto_parado_direita"),
             ("esquerda", "z2_arauto_parado_esquerda"), ("andando_direita", "z2_arauto_andando_direita"), ("andando_cima", "z2_arauto_andando_cima"),
             ("abertura", "z2_arauto_abertura"), ("fechamento", "z2_arauto_recolhendo")]
    done = []
    A_ = os.path.join(e2e_after, "w_a")
    for lb, nm in pairs:
        fb, fa = HR.frames_of_burst(e2e_before, nm), HR.frames_of_burst(A_, nm)
        if fb and fa:
            HR.pair_gif(fb, fa, os.path.join(D["03_antes_depois"], "cliente_real_%s.gif" % lb), ("PASSE 4", "FINAL (A)"))
            done.append(lb)
    LB.board_dirs(before_sheets, man_old, FID, "herald", os.path.join(D["03_antes_depois"], "prancha_passe4.png"))
    LB.board_dirs(FX, man, FID, "herald", os.path.join(D["03_antes_depois"], "prancha_final_A.png"))
    # 4. the chosen one in the real client, every situation, plus two players
    real = [("z2_arauto_parado_frente", "Frente"), ("z2_arauto_parado_costas", "Costas"), ("z2_arauto_parado_esquerda", "Lado esquerdo"),
            ("z2_arauto_parado_direita", "Lado direito"), ("z2_arauto_andando_direita", "Andando: direita"), ("z2_arauto_andando_esquerda", "Andando: esquerda"),
            ("z2_arauto_andando_baixo", "Andando: baixo"), ("z2_arauto_andando_cima", "Andando: cima"), ("z2_arauto_virando", "Troca rápida de direção"),
            ("z2_arauto_abertura", "Abertura (ao equipar)"), ("z2_arauto_recolhendo", "Fechamento (ao desequipar)"),
            ("z1_arauto_parado_frente", "Zoom 1×: frente"), ("z1_arauto_parado_costas", "Zoom 1×: costas"),
            ("z1_arauto_parado_direita", "Zoom 1×: lado"), ("z1_arauto_andando", "Zoom 1×: andando")]
    for name, _ in real:
        z = 1 if name.startswith("z1") else 2
        WR.real_gif(A_, name, z, os.path.join(D["04_cliente_real_A"], name + ".gif"), 2 if z == 2 else 4)
    B = os.path.join(e2e_after, "w_b")
    for name in ("z2_dois_personagens", "z2_dois_personagens_lado"):
        WR.real_gif(B, name, 2, os.path.join(D["04_cliente_real_A"], name + ".gif"), 2)
    real += [("z2_dois_personagens", "Dois personagens (Guerreiro e Arauto), a mesma asa"), ("z2_dois_personagens_lado", "Os dois de lado")]
    # 5. the Outfit window preview
    for f in ("12_previa_dir0", "12_previa_dir1", "12_previa_dir2", "12_previa_dir3", "13_previa_sem_efeito", "14_previa_ampliada"):
        p = os.path.join(e2e_prev, f + ".png")
        if os.path.exists(p):
            Image.open(p).crop((290, 40, 780, 300)).save(os.path.join(D["05_previa"], "janela_" + f + ".png"))
    # 6. root close-ups of A in the real client, with the anatomy marked
    shots = [("z2_arauto_parado_costas", 6, "n", "Costas: tufos de escápula sobre as omoplatas, coluna livre entre eles, braço fino saindo para fora"),
             ("z2_arauto_parado_direita", 6, "e", "Direita: a asa próxima cheia na frente; a distante menor e mais clara, atrás e mais alta"),
             ("z2_arauto_parado_esquerda", 6, "w", "Esquerda: o mesmo, espelhado"),
             ("z2_arauto_parado_frente", 6, "s", "Frente: braços nivelados atrás dos ombros, cabeça livre"),
             ("z2_arauto_abertura", 4, "s", "Abertura: as penas arrastam atrás do braço")]
    closeups = []
    for name, k, view, lb in shots:
        o = os.path.join(D["06_close_da_raiz"], "raiz_%s_%02d.png" % (name, k))
        WR.annotated_real(A_, name, k, view, 2, o, lb, half=(34, 34, 8), sc=6)
        closeups.append((os.path.basename(o), lb))
    LB.board_outfits(FX, man, FID, os.path.join(D["06_close_da_raiz"], "prancha_8_outfits.png"))
    WR.B.legend(900).save(os.path.join(D["06_close_da_raiz"], "_legenda.png"))
    # 7. tests
    tests = json.load(open(tests_json, encoding="utf-8"))
    sp_old = span_of(before_sheets)
    tests["rows"].append(["Envergadura medida nas folhas (maior quadro)", "passe 4: %d px · final A: %d px · B: %d px · C: %d px" %
                          (sp_old, span(FID + "_raiz_a"), span(FID + "_raiz_b"), span(FID + "_raiz_c"))])
    open(os.path.join(D["07_testes"], "RESULTADOS.md"), "w", encoding="utf-8").write(
        "# Testes\n\n| Teste | Resultado |\n|---|---|\n" + "\n".join("| %s | %s |" % (a, b) for a, b in tests["rows"]) + "\n")
    shutil.copy(DOC, os.path.join(out, "ACABAMENTO_FINAL.md"))
    catalogue(out, done, real, closeups, tests)
    print("package:", out)


def span_of(sheets_dir):
    im = Image.open(os.path.join(sheets_dir, "sheets", FID + ".png")).convert("RGBA")
    m = json.load(open(os.path.join(sheets_dir, "manifest.json"), encoding="utf-8"))[FID]
    best = 0
    for i in range(m["frames"]):
        bb = im.crop((i * m["w"], 0, i * m["w"] + m["w"], m["h"])).getchannel("A").getbbox()
        if bb:
            best = max(best, bb[2] - bb[0])
    return best


def md_html(txt):
    """The doc's paragraphs, lists and tables, plainly."""
    out = []
    for block in txt.split("\n\n"):
        b = block.strip().replace("**", "")
        if not b or b.startswith("# "):
            continue
        if b.startswith("### "):
            out.append("<h3>%s</h3>" % b[4:])
        elif b.startswith("## "):
            out.append("<h2>%s</h2>" % b[3:])
        elif b.startswith("|"):
            rows = [r for r in b.split("\n") if not set(r) <= set("|-: ")]
            out.append("<table>" + "".join("<tr>%s</tr>" % "".join("<td>%s</td>" % c.strip() for c in r.strip("|").split("|")) for r in rows) + "</table>")
        elif b.startswith("- "):
            out.append("<ul>" + "".join("<li>%s</li>" % li[2:] for li in b.split("\n") if li.startswith("- ")) + "</ul>")
        else:
            out.append("<p>%s</p>" % b.replace("\n", " "))
    return "".join(out)


def catalogue(out, done, real, closeups, tests):
    doc = md_html(open(DOC, encoding="utf-8").read())
    fig = lambda src, cap: '<figure><img src="%s" loading="lazy"><figcaption>%s</figcaption></figure>' % (src, cap)
    cmp_ = "".join(fig("02_comparacao/ABC_%s.gif" % s, "A · B · C — " + c) for s, c, _ in ALT_SHOTS)
    alts = ""
    for k, lb in ALTS:
        alts += "<h3>%s</h3><div class='row'>%s</div>" % (lb, "".join(
            [fig("01_alternativas/%s/cliente_%s.gif" % (k, s), c) for s, c, _ in ALT_SHOTS] +
            [fig("01_alternativas/%s/folha_animada_%s.gif" % (k, v), "Folha animada: " + v) for v in ("frente", "costas", "direita", "esquerda")] +
            [fig("01_alternativas/%s/prancha_4_direcoes.png" % k, "Prancha nas 4 direções")]))
    ba = "".join(fig("03_antes_depois/cliente_real_%s.gif" % d, "Cliente real: " + d.replace("_", " ")) for d in done)
    rg = "".join(fig("04_cliente_real_A/%s.gif" % n, l) for n, l in real)
    cu = "".join(fig("06_close_da_raiz/" + f, l) for f, l in closeups)
    jw = "".join(fig("05_previa/janela_%s.png" % f, c) for f, c in
                 (("12_previa_dir0", "Janela: frente"), ("12_previa_dir1", "Janela: direita"), ("12_previa_dir2", "Janela: esquerda"),
                  ("12_previa_dir3", "Janela: costas"), ("14_previa_ampliada", "Janela: ampliada")))
    trows = "".join("<tr><td>%s</td><td>%s</td></tr>" % (a, b) for a, b in tests["rows"])
    html = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Asas do Arauto — candidatas</title><style>%s</style></head><body><main>
<h1>Strings — Asas do Arauto: acabamento final (candidatas)</h1>
<p class="warn"><b>Para a sua aprovação visual.</b> Nada foi liberado: as asas continuam só no laboratório. Sem deploy, push ou merge.
A escolhida tecnicamente é a <b>A</b>; as três estão preservadas.</p>
<nav><a href="#cmp">A × B × C</a><a href="#alts">Cada alternativa</a><a href="#ba">Passe 4 × final</a><a href="#real">Cliente real (A)</a><a href="#raiz">Close da raiz</a><a href="#previa">Prévia</a><a href="#testes">Testes</a><a href="#doc">O que mudou</a></nav>
<section class="card" id="cmp"><h2>As três ligações às costas, lado a lado</h2>
<figure><img src="02_comparacao/prancha_comparativa_ABC.png"><figcaption>Cliente real (costas e lado em 2×, costas em 1×) e a raiz na folha, ampliada</figcaption></figure>
<div class="row">%s</div></section>
<section class="card" id="alts"><h2>Cada alternativa nas 4 direções e em movimento (cliente real)</h2>%s</section>
<section class="card" id="ba"><h2>Passe 4 × acabamento final (A)</h2><div class="row">%s</div>
<figure><img src="03_antes_depois/prancha_passe4.png"><figcaption>Passe 4</figcaption></figure>
<figure><img src="03_antes_depois/prancha_final_A.png"><figcaption>Final (A)</figcaption></figure></section>
<section class="card" id="real"><h2>A escolhida (A) no cliente real (zoom 2× e 1×)</h2><div class="row">%s</div></section>
<section class="card" id="raiz"><h2>Close da raiz (A)</h2><img src="06_close_da_raiz/_legenda.png"><div class="row">%s</div>
<figure><img src="06_close_da_raiz/prancha_8_outfits.png"><figcaption>Sobre oito outfits</figcaption></figure></section>
<section class="card" id="previa"><h2>Prévia da janela de Outfit</h2><div class="row">%s</div></section>
<section class="card" id="testes"><h2>Testes</h2><table>%s</table></section>
<section class="card" id="doc">%s</section>
</main></body></html>""" % (HR.CSS, cmp_, alts, ba, rg, cu, jw, trows, doc)
    open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(html)


if __name__ == "__main__":
    main(*sys.argv[1:8])

"""Wings anatomy review package (D-092): original vs corrected wings, root-cause diagnosis,
sheets, four-facing GIFs, real-client recordings, anchoring boards, walking, tests, files.

    python tools/art/wings_anatomy_review.py <lab_orig> <lab_new> <e2e_wings> <tests_json> <out_dir>

<lab_orig>/<lab_new>: tools/cosmetic_fx_lab captures of design/cosmetic_fx_wings_v2_original and
design/cosmetic_fx_v2; <e2e_wings>: tests/e2e/wings_e2e.gd output (w_a, w_b)."""
import json
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cosmetic_fx_review as R                       # noqa: E402
import wings_anatomy_board as B                      # noqa: E402

ROOT = R.ROOT
FONT = R.FONT
ORIG = os.path.join(ROOT, "design", "cosmetic_fx_wings_v2_original")
NEW = os.path.join(ROOT, "design", "cosmetic_fx_v2")
WINGS = [("asas_do_arauto", "herald", "Asas do Arauto"), ("asas_do_abismo", "patchwork_knight", "Asas do Abismo")]
LIFT = 3

# the ten recordings asked for (real client, tests/e2e/wings_e2e.gd)
REAL = [
    ("w_a", "z2_arauto_parado_frente", "1. Parado de frente (zoom 2×)", "s", 2),
    ("w_a", "z2_arauto_parado_costas", "2. Parado de costas (zoom 2×)", "n", 2),
    ("w_a", "z2_arauto_parado_direita", "3. Parado olhando à direita (zoom 2×)", "e", 2),
    ("w_a", "z2_arauto_parado_esquerda", "4. Parado olhando à esquerda (zoom 2×)", "w", 2),
    ("w_a", "z2_arauto_andando_direita", "5. Andando para a direita (o tronco do Guerreiro sobe 1 px nos passos: a raiz acompanha)", "e", 2),
    ("w_a", "z2_arauto_andando_esquerda", "5. Andando para a esquerda", "w", 2),
    ("w_a", "z2_arauto_andando_baixo", "5. Andando para baixo", "s", 2),
    ("w_a", "z2_arauto_andando_cima", "5. Andando para cima", "n", 2),
    ("w_a", "z2_arauto_virando", "6. Mudando de direção durante a animação", "", 2),
    ("w_a", "z2_arauto_abertura", "7. Abertura completa (ao equipar)", "s", 2),
    ("w_a", "z2_arauto_recolhendo", "8. Recolhimento (ao desequipar)", "s", 2),
    ("w_b", "z2_dois_personagens", "9 e 10. Dois personagens, outfits diferentes (Guerreiro e Arauto), a mesma asa", "", 2),
    ("w_b", "z2_dois_personagens_lado", "9 e 10. Os dois de lado", "", 2),
    ("w_a", "z2_abismo_frente", "Asas do Abismo: manifestação de frente (10 s fora de combate)", "s", 2),
    ("w_a", "z2_abismo_costas", "Asas do Abismo: de costas", "n", 2),
    ("w_a", "z2_abismo_direita", "Asas do Abismo: de lado", "e", 2),
    ("w_b", "z2_abismo_visto_por_lyra", "Asas do Abismo de Bram vistas pelo cliente de Lyra", "", 2),
    ("w_a", "z1_arauto_parado_frente", "Zoom 1×: de frente", "s", 1),
    ("w_a", "z1_arauto_parado_direita", "Zoom 1×: de lado", "e", 1),
    ("w_a", "z1_arauto_parado_costas", "Zoom 1×: de costas", "n", 1),
    ("w_a", "z1_arauto_andando", "Zoom 1×: andando", "e", 1),
]


def burst_frames(d, name):
    meta = json.load(open(os.path.join(d, name + ".json")))
    fr = []
    for i, f in enumerate(meta["frames"]):
        if f["at"] in ([0, 0], [0.0, 0.0]):
            break
        fr.append((os.path.join(d, "%s_%02d.png" % (name, i)), f))
    return fr


def crop_box(at, z, half=(75, 62, 22)):
    x, y = int(at[0]), int(at[1])
    return (x - half[0] * z, y - half[1] * z, x + half[0] * z, y + half[2] * z)


def real_gif(d, name, z, out, scale):
    fr = burst_frames(d, name)
    ims, durs = [], []
    for i, (p, f) in enumerate(fr):
        im = Image.open(p).convert("RGB").crop(crop_box(f["at"], z))
        if scale != 1:
            im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        ims.append(im.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
        nxt = fr[i + 1][1]["t"] if i + 1 < len(fr) else f["t"] + 80
        durs.append(max(30, nxt - f["t"]))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=durs, loop=0, optimize=True, disposal=1)


def attach_pts(view):
    att = json.load(open(os.path.join(NEW, "manifest.json"), encoding="utf-8"))["asas_do_arauto"]["attach"]
    if view == "s":
        return att["s"]
    if view == "n":
        return att["n"]
    pts = [att["e_near"], att["e_far"]]
    return [(15 - x, y) for x, y in pts] if view == "w" else pts


def annotated_real(d, name, k, view, z, out, label, half=(75, 62, 22), sc=None):
    """A real-client frame, enlarged, with the body's anatomy and the attachment points drawn
    from where the client put the character (no guessing: the recorded screen position)."""
    fr = burst_frames(d, name)
    p, f = fr[min(k, len(fr) - 1)]
    box = crop_box(f["at"], z, half)
    sc = sc or (3 if z == 2 else 6)
    im = Image.open(p).convert("RGB").crop(box)
    im = im.resize((im.width * sc, im.height * sc), Image.NEAREST)
    dr = ImageDraw.Draw(im)
    bx = (f["at"][0] - 8 * z - box[0]) * sc                  # the body's top-left (EntityView: offset -8, -16 - lift)
    by = (f["at"][1] - (16 + LIFT) * z - box[1]) * sc
    u = z * sc                                               # one body pixel
    dr.rectangle((bx, by, bx + 16 * u - 1, by + 9 * u - 1), outline=(255, 210, 90), width=2)
    dr.rectangle((bx, by + 9 * u, bx + 16 * u - 1, by + 13 * u - 1), outline=(120, 220, 255), width=2)
    dr.line((bx - 4 * u, by + 9 * u, bx + 20 * u, by + 9 * u), fill=(255, 120, 200), width=2)
    for (px, py) in attach_pts(view):
        cx, cy = bx + (px + 0.5) * u, by + (py + 0.5) * u
        r = max(5, u)
        dr.ellipse((cx - r, cy - r, cx + r, cy + r), outline=(255, 60, 60), width=3)
    bar = Image.new("RGB", (im.width, 26), (20, 19, 27))
    ImageDraw.Draw(bar).text((6, 5), label, fill=(235, 235, 240), font=FONT)
    o = Image.new("RGB", (im.width, im.height + 26), (20, 19, 27))
    o.paste(bar, (0, 0))
    o.paste(im, (0, 26))
    o.save(out)


def lab_gif(lab, sub, name, out):
    paths, meta = R.frames_of(os.path.join(lab, sub), name)
    R.gif(paths, out, meta["ms"])


def side_by_side(seqs, labels, out):
    n = max(len(s) for s in seqs)
    ims = []
    for k in range(0, n, 2):
        row = []
        for s, lb in zip(seqs, labels):
            im = Image.open(s[min(k, len(s) - 1)]).convert("RGB")
            o = Image.new("RGB", (im.width, im.height + 22), (20, 19, 27))
            o.paste(im, (0, 22))
            ImageDraw.Draw(o).text((6, 4), lb, fill=(235, 235, 240), font=FONT)
            row.append(o)
        W = sum(i.width for i in row) + 10 * (len(row) - 1)
        H = max(i.height for i in row)
        c = Image.new("RGB", (W, H), (20, 19, 27))
        x = 0
        for i in row:
            c.paste(i, (x, 0))
            x += i.width + 10
        ims.append(c.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=100, loop=0, optimize=True, disposal=1)


def main(lab_orig, lab_new, e2e, tests_json, out):
    if os.path.exists(out):
        shutil.rmtree(out)
    D = {k: os.path.join(out, k) for k in ("01_diagnostico", "02_asas_originais", "03_asas_corrigidas", "04_antes_depois",
                                           "05_cliente_real", "06_pranchas_de_ancoragem", "07_testes", "08_arquivos_modificados")}
    for d in D.values():
        os.makedirs(d)
    shutil.copy(os.path.join(ROOT, "design", "cosmetic_fx_wings_review", "DIAGNOSTICO.md"), os.path.join(D["01_diagnostico"], "DIAGNOSTICO.md"))
    B.board(ORIG, "asas_do_arauto", "herald", os.path.join(D["01_diagnostico"], "causa_raiz_arauto_original.png"), title="ANTES: a raiz (linha 4 do corpo) fica dentro da cabeça")
    B.board(ORIG, "asas_do_abismo", "patchwork_knight", os.path.join(D["01_diagnostico"], "causa_raiz_abismo_original.png"), title="ANTES: Asas do Abismo")
    for fid, outfit, nm in WINGS:
        # originals
        od = os.path.join(D["02_asas_originais"], fid)
        os.makedirs(od)
        for f in os.listdir(os.path.join(ORIG, "sheets")):
            if f.startswith(fid):
                shutil.copy(os.path.join(ORIG, "sheets", f), os.path.join(od, "sheet_" + f))
        for key, sub, name in (("4_direcoes", "views", fid + "_x2"), ("ampliado", "views", fid + "_x4"), ("andando", "walk", fid)):
            lab_gif(lab_orig, sub, name, os.path.join(od, "%s_%s.gif" % (fid, key)))
        # corrected
        nd = os.path.join(D["03_asas_corrigidas"], fid)
        os.makedirs(nd)
        for f in os.listdir(os.path.join(NEW, "sheets")):
            if f.startswith(fid):
                shutil.copy(os.path.join(NEW, "sheets", f), os.path.join(nd, "sheet_" + f))
        for key, sub, name in (("4_direcoes", "views", fid + "_x2"), ("ampliado", "views", fid + "_x4"), ("andando", "walk", fid), ("intensidades", "compare", fid)):
            lab_gif(lab_new, sub, name, os.path.join(nd, "%s_%s.gif" % (fid, key)))
        for v in ("s", "n", "e", "w"):
            B.strip_real(NEW, fid, outfit, os.path.join(nd, "%s_quadros_%s.png" % (fid, {"s": "frente", "n": "costas", "e": "direita", "w": "esquerda"}[v])), v)
        # before / after
        p1, _ = R.frames_of(os.path.join(lab_orig, "views"), fid + "_x2")
        p2, _ = R.frames_of(os.path.join(lab_new, "views"), fid + "_x2")
        side_by_side([p1, p2], ["ANTES", "DEPOIS"], os.path.join(D["04_antes_depois"], "%s_4_direcoes.gif" % fid))
        p1, _ = R.frames_of(os.path.join(lab_orig, "walk"), fid)
        p2, _ = R.frames_of(os.path.join(lab_new, "walk"), fid)
        side_by_side([p1, p2], ["ANTES", "DEPOIS"], os.path.join(D["04_antes_depois"], "%s_andando.gif" % fid))
        B.board(ORIG, fid, outfit, os.path.join(D["04_antes_depois"], "%s_prancha_antes.png" % fid), title="%s: ANTES" % nm)
        B.board(NEW, fid, outfit, os.path.join(D["04_antes_depois"], "%s_prancha_depois.png" % fid), title="%s: DEPOIS" % nm)
        B.board(NEW, fid, outfit, os.path.join(D["06_pranchas_de_ancoragem"], "%s_sprites_ancoragem.png" % fid), title="%s: pontos de fixação por direção (sobre o outfit)" % nm)
        for wo in ("warrior", "mage", "huntsman", "needlebearer"):
            B.board(NEW, fid, wo, os.path.join(D["06_pranchas_de_ancoragem"], "%s_em_%s.png" % (fid, wo)), title="%s sobre o outfit %s" % (nm, wo))
    # real client
    src = {"w_a": os.path.join(e2e, "w_a"), "w_b": os.path.join(e2e, "w_b")}
    rows = []
    for ph, name, label, view, z in REAL:
        real_gif(src[ph], name, z, os.path.join(D["05_cliente_real"], name + ".gif"), 1 if z == 2 else 2)
        real_gif(src[ph], name, z, os.path.join(D["05_cliente_real"], name + "_ampliado.gif"), 2 if z == 2 else 4)
        rows.append((name, label))
    for ph in ("w_a", "w_b"):
        for f in sorted(os.listdir(src[ph])):
            if f.endswith("_00.png") or f.endswith("_10.png"):
                shutil.copy(os.path.join(src[ph], f), os.path.join(D["05_cliente_real"], "tela_" + f))
    # anchoring boards on real frames
    real_boards = []
    for ph, name, k, view, z, label in [
            ("w_a", "z2_arauto_parado_frente", 6, "s", 2, "Frente: as raízes atrás dos ombros (linha 9), escondidas pelo tronco"),
            ("w_a", "z2_arauto_parado_costas", 6, "n", 2, "Costas: as duas articulações visíveis na parte de cima das costas"),
            ("w_a", "z2_arauto_parado_direita", 6, "e", 2, "Direita: a asa próxima sobre o dorso, a distante atrás"),
            ("w_a", "z2_arauto_parado_esquerda", 6, "w", 2, "Esquerda: o mesmo, espelhado"),
            ("w_a", "z2_arauto_abertura", 1, "s", 2, "Repouso: dobradas, corcova atrás dos ombros"),
            ("w_a", "z2_arauto_abertura", 18, "s", 2, "Abertura: a partir da raiz, cotovelos longe do rosto"),
            ("w_a", "z2_abismo_frente", 20, "s", 2, "Asas do Abismo abertas: membrana presa ao longo das costas"),
            ("w_a", "z2_abismo_direita", 20, "e", 2, "Asas do Abismo de lado"),
            ("w_a", "z1_arauto_parado_frente", 6, "s", 1, "Zoom 1×: frente"),
            ("w_a", "z1_arauto_parado_direita", 6, "e", 1, "Zoom 1×: lado")]:
        o = os.path.join(D["06_pranchas_de_ancoragem"], "cliente_real_%s_%02d.png" % (name, k))
        annotated_real(src[ph], name, k, view, z, o, label)
        real_boards.append((os.path.basename(o), label))
    lg = B.legend(900)
    lg.save(os.path.join(D["06_pranchas_de_ancoragem"], "_legenda.png"))
    # tests and files
    tests = json.load(open(tests_json, encoding="utf-8"))
    lines = ["# Testes", "", "| Teste | Resultado |", "|---|---|"] + ["| %s | %s |" % (a, b) for a, b in tests["rows"]]
    open(os.path.join(D["07_testes"], "RESULTADOS.md"), "w", encoding="utf-8").write("\n".join(lines) + "\n")
    for ph in ("w_a", "w_b"):
        shutil.copy(os.path.join(src[ph], "result.json"), os.path.join(D["07_testes"], "e2e_asas_%s.json" % ph))
    files = tests["files"]
    open(os.path.join(D["08_arquivos_modificados"], "ARQUIVOS.md"), "w", encoding="utf-8").write(
        "# Arquivos modificados\n\n" + "\n".join("- `%s`: %s" % (f, w) for f, w in files) + "\n")
    patch = subprocess.run(["git", "-C", ROOT, "diff", "HEAD", "--", "client", "shared", "tools/art/cosmetic_fx_v2.py", "tools/art/wings_anatomy_board.py",
                            "tools/cosmetic_fx_lab/lab.gd", "tests"], capture_output=True, text=True, encoding="utf-8").stdout
    open(os.path.join(D["08_arquivos_modificados"], "codigo.diff"), "w", encoding="utf-8").write(patch)
    shutil.copy(os.path.join(ROOT, "design", "cosmetic_fx_wings_review", "LEIA-ME.md"), os.path.join(out, "LEIA-ME.md"))
    catalogue(out, rows, real_boards, tests)
    print("package:", out)


CSS = """:root{--bg:#14131b;--card:#1d1c27;--ink:#ebebf0;--dim:#a9a8b8;--acc:#fbf236}
body{background:var(--bg);color:var(--ink);font:15px/1.5 system-ui,sans-serif;margin:0;padding:16px}
main{max-width:1240px;margin:auto} img{image-rendering:pixelated;max-width:100%;height:auto}
.card{background:var(--card);border-radius:10px;padding:14px 18px;margin:18px 0} .row{display:flex;flex-wrap:wrap;gap:12px;align-items:flex-start}
figure{margin:8px 0;max-width:100%} figcaption{color:var(--dim);font-size:.85em} nav a{color:var(--acc);margin-right:10px}
.warn{border-left:4px solid var(--acc);padding:6px 12px;background:#24232f} td,th{padding:4px 10px;border-bottom:1px solid #333;text-align:left} table{border-collapse:collapse}"""


def catalogue(out, rows, real_boards, tests):
    diag = open(os.path.join(ROOT, "design", "cosmetic_fx_wings_review", "DIAGNOSTICO.md"), encoding="utf-8").read()
    diag_html = "".join("<p>%s</p>" % l.replace("**", "") for l in diag.split("\n\n") if not l.startswith("#"))
    real = "".join('<figure><img src="05_cliente_real/%s_ampliado.gif"><figcaption>%s</figcaption></figure>' % (n, l) for n, l in rows)
    boards = "".join('<figure><img src="06_pranchas_de_ancoragem/%s"><figcaption>%s</figcaption></figure>' % (f, l) for f, l in real_boards)
    ba = ""
    for fid, _, nm in WINGS:
        ba += """<section class="card"><h2>%s</h2><div class="row">
<figure><img src="04_antes_depois/%s_4_direcoes.gif"><figcaption>Antes × depois: frente, lado, lado, costas (tamanho real)</figcaption></figure>
<figure><img src="04_antes_depois/%s_andando.gif"><figcaption>Antes × depois: andando</figcaption></figure></div>
<figure><img src="03_asas_corrigidas/%s/%s_ampliado.gif"><figcaption>Corrigida, ampliada</figcaption></figure>
<details><summary>Pranchas antes e depois (cabeça, ombros, tronco, fixação, repouso, abertura)</summary>
<img src="04_antes_depois/%s_prancha_antes.png"><img src="04_antes_depois/%s_prancha_depois.png"></details></section>""" % (nm, fid, fid, fid, fid, fid, fid)
    trows = "".join("<tr><td>%s</td><td>%s</td></tr>" % (a, b) for a, b in tests["rows"])
    html = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Strings — Anatomia das Asas</title><style>%s</style></head><body><main>
<h1>Strings — Correção anatômica das asas</h1>
<p class="warn"><b>Para sua avaliação visual. Nada aprovado nem liberado.</b> Protótipos isolados (laboratório); nenhum cosmético habilitado em produção.</p>
<nav><a href="#diag">Diagnóstico</a><a href="#real">Cliente real</a><a href="#pranchas">Pranchas</a><a href="#antesdepois">Antes × depois</a><a href="#testes">Testes</a></nav>
<section class="card" id="diag"><h2>Diagnóstico da causa-raiz</h2>%s<img src="01_diagnostico/causa_raiz_arauto_original.png"></section>
<section class="card" id="real"><h2>Cliente real (1366×768, zoom inteiro 2× e 1×)</h2><p>Gravações dos dois clientes ao mesmo tempo, ampliadas para ver (as versões sem ampliação estão na pasta).</p><div class="row">%s</div></section>
<section class="card" id="pranchas"><h2>Pranchas de ancoragem sobre capturas reais</h2><img src="06_pranchas_de_ancoragem/_legenda.png"><div class="row">%s</div>
<p>Pranchas por sprite e sobre outros outfits (Guerreiro, Mago, Caçador, Portador da Agulha) em <code>06_pranchas_de_ancoragem/</code>.</p></section>
<div id="antesdepois">%s</div>
<section class="card" id="testes"><h2>Testes</h2><table>%s</table></section>
</main></body></html>""" % (CSS, diag_html, real, boards, ba, trows)
    open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(html)


if __name__ == "__main__":
    main(*sys.argv[1:6])

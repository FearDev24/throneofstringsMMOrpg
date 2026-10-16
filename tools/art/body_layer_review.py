"""Body-cosmetic layer review package (D-092): root cause, before/after, revised sheets, real
client captures (with and without the diagnostic overlay), multiplayer, anchoring boards, the
per-cosmetic layer report, tests, changed files, pending items.

    python tools/art/body_layer_review.py <lab_before> <lab_after> <e2e_body> <tests_json> <out_dir>"""
import json
import os
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cosmetic_fx_review as R                       # noqa: E402
import body_layer_board as LB                        # noqa: E402

ROOT = R.ROOT
FONT = R.FONT
FX = os.path.join(ROOT, "design", "cosmetic_fx_v2")
MAN = json.load(open(os.path.join(FX, "manifest.json"), encoding="utf-8"))
TAGS = {"asas_arauto": "asas_do_arauto", "coroa": "coroa_espectral", "chamas": "chamas_da_alma", "tecelagem": "tecelagem_arcana",
        "asas_abismo": "asas_do_abismo", "lobo": "lobo_ancestral", "avatar": "avatar_carmesim_a", "guardiao": "guardiao_das_cordas_a"}
BEFORE_IDS = ["asas_do_arauto", "asas_do_abismo", "coroa_espectral", "chamas_da_alma", "tecelagem_arcana"]


def burst(d, name):
    meta = json.load(open(os.path.join(d, name + ".json")))
    out = []
    for i, f in enumerate(meta["frames"]):
        if f["at"] in ([0, 0], [0.0, 0.0]):
            break
        out.append((os.path.join(d, "%s_%02d.png" % (name, i)), f))
    return out


def burst_gif(d, name, out, scale=2):
    fr = burst(d, name)
    if not fr:
        return False
    ims, durs = [], []
    for i, (p, f) in enumerate(fr):
        x, y = int(f["at"][0]), int(f["at"][1])
        im = Image.open(p).convert("RGB").crop((x - 150, y - 125, x + 150, y + 45))
        if scale != 1:
            im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        ims.append(im.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
        nxt = fr[i + 1][1]["t"] if i + 1 < len(fr) else f["t"] + 80
        durs.append(max(30, nxt - f["t"]))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=durs, loop=0, optimize=True, disposal=1)
    return True


def crop_shot(src, out, scale=2):
    im = Image.open(src).convert("RGB")
    # the own character stands where the camera centres it (the map area's middle)
    c = im.crop((532 - 150, 336 - 125, 532 + 150, 336 + 45))
    c.resize((c.width * scale, c.height * scale), Image.NEAREST).save(out)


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
        W = sum(i.width for i in row) + 10
        c = Image.new("RGB", (W, max(i.height for i in row)), (20, 19, 27))
        x = 0
        for i in row:
            c.paste(i, (x, 0))
            x += i.width + 10
        ims.append(c.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=100, loop=0, optimize=True, disposal=1)


def main(lab_before, lab_after, e2e, tests_json, out):
    if os.path.exists(out):
        shutil.rmtree(out)
    D = {k: os.path.join(out, k) for k in ("01_diagnostico", "02_antes_depois", "03_spritesheets_revisados", "04_cliente_real",
                                           "05_multiplayer", "06_pranchas_de_ancoragem", "07_testes", "08_arquivos_alterados")}
    for d in D.values():
        os.makedirs(d)
    A, Bp = os.path.join(e2e, "b_a"), os.path.join(e2e, "b_b")
    # 01 diagnosis: the doc, the audit, the diagnostic overlay in the real client
    shutil.copy(os.path.join(ROOT, "docs", "STRINGS_BODY_COSMETIC_LAYER_REVIEW.md"), os.path.join(out, "STRINGS_BODY_COSMETIC_LAYER_REVIEW.md"))
    shutil.copy(os.path.join(ROOT, "design", "cosmetic_body_layers", "auditoria.md"), os.path.join(D["01_diagnostico"], "auditoria_de_camadas.md"))
    for tag in TAGS:
        for f in ("frente", "costas", "direita", "esquerda"):
            p = os.path.join(A, "%s_parado_%s_diag.png" % (tag, f))
            if os.path.exists(p):
                crop_shot(p, os.path.join(D["01_diagnostico"], "ferramenta_%s_%s.png" % (tag, f)))
    # 02 before / after (lab, the same tool, old sheets + old logic vs new)
    for fid in BEFORE_IDS:
        p1, _ = R.frames_of(os.path.join(lab_before, "views"), fid + "_x4")
        p2, _ = R.frames_of(os.path.join(lab_after, "views"), fid + "_x4")
        side_by_side([p1, p2], ["ANTES (lógica e folhas antigas)", "DEPOIS"], os.path.join(D["02_antes_depois"], "%s_4_direcoes.gif" % fid))
        p1, _ = R.frames_of(os.path.join(lab_before, "walk"), fid)
        p2, _ = R.frames_of(os.path.join(lab_after, "walk"), fid)
        side_by_side([p1, p2], ["ANTES", "DEPOIS"], os.path.join(D["02_antes_depois"], "%s_andando.gif" % fid))
    # 03 revised sheets + per-facing frame strips
    for fid, m in MAN.items():
        d = os.path.join(D["03_spritesheets_revisados"], fid)
        os.makedirs(d)
        for f in os.listdir(os.path.join(FX, "sheets")):
            if f == fid + ".png" or f.startswith(fid + "_"):
                shutil.copy(os.path.join(FX, "sheets", f), os.path.join(d, f))
    shutil.copy(os.path.join(FX, "manifest.json"), os.path.join(D["03_spritesheets_revisados"], "manifest.json"))
    shutil.copy(os.path.join(FX, "layer_rules_report.json"), os.path.join(D["03_spritesheets_revisados"], "layer_rules_report.json"))
    # 04 real client: every situation, gifs and stills
    rows = []
    for tag in TAGS:
        td = os.path.join(D["04_cliente_real"], tag)
        os.makedirs(td)
        for f in sorted(os.listdir(A)):
            if f.startswith(tag + "_") and f.endswith(".json"):
                name = f[:-5]
                if burst_gif(A, name, os.path.join(td, name + ".gif")):
                    rows.append((tag, name))
            elif f.startswith(tag + "_") and f.endswith(".png") and not f[len(tag) + 1:-4].split("_")[-1].isdigit():
                crop_shot(os.path.join(A, f), os.path.join(td, f))
    for f in ("lobo_em_combate.png", "lobo_em_combate_diag.png"):
        if os.path.exists(os.path.join(A, f)):
            crop_shot(os.path.join(A, f), os.path.join(D["04_cliente_real"], f))
    if os.path.exists(os.path.join(A, "lobo_em_combate_anim.json")):
        burst_gif(A, "lobo_em_combate_anim", os.path.join(D["04_cliente_real"], "lobo_em_combate_anim.gif"))
    # 05 multiplayer: Lyra recording Bram
    mp = []
    for f in sorted(os.listdir(Bp)):
        if f.startswith("lyra_ve_") and f.endswith(".json"):
            if burst_gif(Bp, f[:-5], os.path.join(D["05_multiplayer"], f[:-5] + ".gif")):
                mp.append(f[:-5])
    # 06 boards: every cosmetic, four facings and eight outfits, game layer plan
    for fid, m in MAN.items():
        LB.board_dirs(FX, MAN, fid, m["outfit"] if m["outfit"] in LB.OUTFITS else "warrior", os.path.join(D["06_pranchas_de_ancoragem"], "%s_direcoes.png" % fid))
        LB.board_outfits(FX, MAN, fid, os.path.join(D["06_pranchas_de_ancoragem"], "%s_oito_outfits.png" % fid))
    # 07 tests, 08 files
    tests = json.load(open(tests_json, encoding="utf-8"))
    open(os.path.join(D["07_testes"], "RESULTADOS.md"), "w", encoding="utf-8").write(
        "# Testes\n\n| Teste | Resultado |\n|---|---|\n" + "\n".join("| %s | %s |" % (a, b) for a, b in tests["rows"]) + "\n")
    for ph in ("b_a", "b_b"):
        shutil.copy(os.path.join(e2e, ph, "result.json"), os.path.join(D["07_testes"], "e2e_%s.json" % ph))
    open(os.path.join(D["08_arquivos_alterados"], "ARQUIVOS.md"), "w", encoding="utf-8").write(
        "# Arquivos alterados\n\n" + "\n".join("- `%s`: %s" % (f, w) for f, w in tests["files"]) + "\n")
    diff = subprocess.run(["git", "-C", ROOT, "diff", "HEAD", "--", "client", "shared", "tools/art/cosmetic_fx_v2.py", "tools/cosmetic_fx_lab/lab.gd", "tests"],
                          capture_output=True, text=True, encoding="utf-8").stdout
    open(os.path.join(D["08_arquivos_alterados"], "codigo.diff"), "w", encoding="utf-8").write(diff)
    catalogue(out, rows, mp, tests)
    print("package:", out)


CSS = """:root{--bg:#14131b;--card:#1d1c27;--ink:#ebebf0;--dim:#a9a8b8;--acc:#fbf236}
body{background:var(--bg);color:var(--ink);font:15px/1.5 system-ui,sans-serif;margin:0;padding:16px}
main{max-width:1240px;margin:auto} img{image-rendering:pixelated;max-width:100%;height:auto}
.card{background:var(--card);border-radius:10px;padding:14px 18px;margin:18px 0} .row{display:flex;flex-wrap:wrap;gap:10px;align-items:flex-start}
figure{margin:6px 0;max-width:100%} figcaption{color:var(--dim);font-size:.82em} nav a{color:var(--acc);margin-right:10px}
.warn{border-left:4px solid var(--acc);padding:6px 12px;background:#24232f} td,th{padding:4px 10px;border-bottom:1px solid #333;text-align:left} table{border-collapse:collapse}
details summary{cursor:pointer;color:var(--acc)}"""

NAMES = {"asas_arauto": "Asas do Arauto (asas · behind_body)", "coroa": "Coroa Espectral (halo · above_head)", "chamas": "Chamas da Alma (aura · around_body)",
         "tecelagem": "Tecelagem Arcana (aura · around_body)", "asas_abismo": "Asas do Abismo (asas · behind_body, periódicas)",
         "lobo": "Lobo Ancestral (espírito · manifest_behind)", "avatar": "Avatar Carmesim A (espírito · manifest_behind)", "guardiao": "Guardião das Cordas A (espírito · manifest_behind)"}


def catalogue(out, rows, mp, tests):
    secs = []
    for tag, title in NAMES.items():
        fid = TAGS[tag]
        gifs = [n for t, n in rows if t == tag]
        g = "".join('<figure><img src="04_cliente_real/%s/%s.gif"><figcaption>%s</figcaption></figure>' % (tag, n, n.replace(tag + "_", "").replace("_", " ")) for n in gifs)
        stills = sorted(f for f in os.listdir(os.path.join(out, "04_cliente_real", tag)) if f.endswith(".png"))
        st = "".join('<figure><img src="04_cliente_real/%s/%s"><figcaption>%s</figcaption></figure>' % (tag, f, f[:-4].replace(tag + "_", "").replace("_", " ")) for f in stills)
        ba = ""
        if fid in BEFORE_IDS:
            ba = '<figure><img src="02_antes_depois/%s_4_direcoes.gif"><figcaption>Antes × depois (frente, lado, lado, costas)</figcaption></figure>' % fid
        secs.append("""<section class="card" id="%s"><h2>%s</h2>%s
<div class="row"><figure><img src="06_pranchas_de_ancoragem/%s_direcoes.png"><figcaption>Prancha: quatro direções, regra do jogo, com cabeça, tronco, pés, âncora e limites</figcaption></figure></div>
<details><summary>Cliente real: animações (%d)</summary><div class="row">%s</div></details>
<details><summary>Cliente real: capturas com e sem diagnóstico (%d)</summary><div class="row">%s</div></details>
<details><summary>Sobre oito outfits</summary><img src="06_pranchas_de_ancoragem/%s_oito_outfits.png"></details></section>""" % (
            tag, title, ba, fid, len(gifs), g, len(stills), st, fid))
    mph = "".join('<figure><img src="05_multiplayer/%s.gif"><figcaption>%s</figcaption></figure>' % (n, n.replace("_", " ")) for n in mp)
    diag = "".join('<figure><img src="01_diagnostico/%s"><figcaption>%s</figcaption></figure>' % (f, f[:-4].replace("_", " "))
                   for f in sorted(os.listdir(os.path.join(out, "01_diagnostico"))) if f.endswith(".png") and ("frente" in f or "costas" in f))
    trows = "".join("<tr><td>%s</td><td>%s</td></tr>" % (a, b) for a, b in tests["rows"])
    nav = "".join('<a href="#%s">%s</a>' % (t, NAMES[t].split(" (")[0]) for t in NAMES)
    html = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Strings — Camadas dos Cosméticos</title><style>%s</style></head><body><main>
<h1>Strings — Camadas dos cosméticos corporais</h1>
<p class="warn"><b>Para sua avaliação visual.</b> Nada aprovado, nada liberado em produção (protótipos em laboratório). O relatório completo está em <code>STRINGS_BODY_COSMETIC_LAYER_REVIEW.md</code>.</p>
<nav><a href="#diag">Diagnóstico</a>%s<a href="#mp">Multiplayer</a><a href="#testes">Testes</a></nav>
<section class="card" id="diag"><h2>Ferramenta de diagnóstico no cliente real</h2>
<p>Branco: sprite 16×16 · amarelo: cabeça (linhas 0–8) · azul: tronco (9–12) · verde: pés · rosa: âncora do efeito · laranja: limites do efeito · vermelho: raízes das asas · texto: classe de camada e folhas atrás/na frente.</p><div class="row">%s</div></section>
%s
<section class="card" id="mp"><h2>Multiplayer: Lyra vê Bram</h2><div class="row">%s</div></section>
<section class="card" id="testes"><h2>Testes</h2><table>%s</table></section>
</main></body></html>""" % (CSS, nav, diag, "".join(secs), mph, trows)
    open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(html)


if __name__ == "__main__":
    main(*sys.argv[1:6])

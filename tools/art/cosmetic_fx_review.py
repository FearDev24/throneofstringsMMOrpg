"""Cosmetic FX review package (proposal only): turns the frames the Godot lab captured
(tools/cosmetic_fx_lab/lab.gd) and the sheets of tools/art/cosmetic_fx_lab.py into GIFs, boards,
an HTML catalogue and the reports, in one folder ready to zip.

    python tools/art/cosmetic_fx_review.py <lab_out_dir> <review_dir>

Nothing here touches the game: it reads design/cosmetic_fx and writes only to <review_dir>."""
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
FX = os.path.join(ROOT, "design", "cosmetic_fx")
MAN = json.load(open(os.path.join(FX, "manifest.json"), encoding="utf-8"))
BG = (34, 32, 44, 255)
try:
    FONT = ImageFont.truetype("arial.ttf", 12)          # accents (the default bitmap font has none)
except OSError:
    FONT = ImageFont.load_default()
KIND_PT = {"aura": "A · aura contínua", "manifestation": "B · manifestação periódica", "wings": "C · asas"}
OUTFIT_PT = {"portal_chronicler": "Cronista do Portal", "ashen_exorcist": "Exorcista Cinzento", "thread_weaver": "Tecelã de Fios",
             "herald": "Arauto", "patchwork_knight": "Cavaleiro de Retalhos", "huntsman": "Caçador", "warden": "Guardião",
             "tusk_raider": "Saqueador das Presas", "grove_keeper": "Guardiã do Bosque", "needlebearer": "Portador da Agulha"}


def frames_of(d, name):
    meta = json.load(open(os.path.join(d, name + ".json")))
    return [os.path.join(d, "%s_%03d.png" % (name, k)) for k in range(meta["frames"])], meta


def gif(paths, out, ms=50, scale=1, every=1):
    ims = []
    for p in paths[::every]:
        im = Image.open(p).convert("RGB")
        if scale != 1:
            im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        ims.append(im.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=ms * every, loop=0, optimize=True, disposal=1)


def sheet_layers(fid, view="s"):
    m = MAN[fid]
    keys = m["layers"]
    out = {}
    for l in keys:
        out[l] = Image.open(os.path.join(FX, "sheets", "%s%s.png" % (fid, "" if l == "main" else "_" + l))).convert("RGBA")
    return out


def body(outfit, view="s"):
    suf = {"s": "_s", "side": "", "n": "_n"}[view]
    for kind in ("concept", "refined"):
        p = os.path.join(ROOT, "design", "outfit_studio_r2", kind, outfit, "outfit_%s%s.png" % (outfit, suf))
        if os.path.exists(p):
            return Image.open(p).convert("RGBA").crop((0, 0, 16, 16))


def composite(fid, i, bg=BG):
    m = MAN[fid]
    W, H = m["w"], m["h"]
    ax, ay = m["anchor"]
    L = sheet_layers(fid)
    fr = Image.new("RGBA", (W, H), bg)
    for l in ("back", "main"):
        if l in L:
            fr.alpha_composite(L[l].crop((i * W, 0, i * W + W, H)))
    fr.alpha_composite(body(m["outfit"]), (ax - 8, ay - 15))
    if "front" in L:
        fr.alpha_composite(L["front"].crop((i * W, 0, i * W + W, H)))
    return fr


def phase_of(m, i):
    for name, (a, b) in m.get("phases", {}).items():
        if a <= i <= b:
            return name
    return "loop"


def peak_index(m):
    ph = m.get("phases", {})
    if "action" in ph:
        a, b = ph["action"]
        return (a + b) // 2
    if "loop" in ph:
        return ph["loop"][0] + 2
    return m["frames"] // 3


def frame_board(fid, out, sc=4):
    """Every frame of the effect with the outfit, enlarged, numbered and tagged with its phase."""
    m = MAN[fid]
    W, H, n = m["w"], m["h"], m["frames"]
    cols = min(n, 8)
    rows = (n + cols - 1) // cols
    cw, ch = W * sc + 8, H * sc + 22
    img = Image.new("RGBA", (cols * cw + 8, rows * ch + 8), (20, 19, 27, 255))
    d = ImageDraw.Draw(img)
    for i in range(n):
        x, y = 8 + (i % cols) * cw, 8 + (i // cols) * ch
        img.paste(composite(fid, i).resize((W * sc, H * sc), Image.NEAREST), (x, y + 14))
        d.text((x, y), "%02d  %s  %d ms" % (i, phase_of(m, i), m["frame_ms"]), fill=(220, 220, 230), font=FONT)
    img.save(out)


def size_board(out):
    """All ten at their real size (1 px = 1 px of the game) and at 3x, next to the 16 px body,
    over a 16 px grid with the 32/48/64 marks."""
    ids = list(MAN)
    G = max(64, max(-(-max(MAN[f]["w"], MAN[f]["h"]) // 16) * 16 for f in ids))
    sc = 3 if G <= 64 else 2
    cols = min(len(ids), 6 if G > 64 else 10)
    rows = -(-len(ids) // cols)
    cell = G * sc + 24
    rowh = G + 16 + G * sc + 60
    img = Image.new("RGBA", (cols * cell + 16, rows * rowh), (20, 19, 27, 255))
    d = ImageDraw.Draw(img)
    for j, fid in enumerate(ids):
        m = MAN[fid]
        fr = composite(fid, peak_index(m))
        x0 = 16 + (j % cols) * cell
        y0 = (j // cols) * rowh
        img.paste(fr, (x0, y0 + 8))                      # real size, top
        gy = y0 + G + 16                                 # enlarged on the 16 px grid
        g = Image.new("RGBA", (G * sc, G * sc), (30, 29, 40, 255))
        gd = ImageDraw.Draw(g)
        for k in range(0, G + 1, 16):
            gd.line((0, (G - k) * sc, G * sc, (G - k) * sc), fill=(55, 54, 70))
            gd.line((k * sc, 0, k * sc, G * sc), fill=(55, 54, 70))
        big = fr.resize((m["w"] * sc, m["h"] * sc), Image.NEAREST)
        ax, ay = m["anchor"]
        g.alpha_composite(big, ((G // 2 - ax) * sc, max(0, (G - ay - 1)) * sc))
        img.paste(g, (x0, gy))
        d.text((x0, gy + G * sc + 6), m["name"], fill=(235, 235, 240), font=FONT)
        d.text((x0, gy + G * sc + 20), "%dx%d px  (corpo 16x16)" % (m["w"], m["h"]), fill=(170, 170, 185), font=FONT)
        d.text((x0, gy + G * sc + 34), KIND_PT[m["kind"]], fill=(170, 170, 185), font=FONT)
    img.save(out)


def side_by_side(paths, labels, out, gap=6):
    ims = [Image.open(p).convert("RGB") for p in paths]
    W = sum(i.width for i in ims) + gap * (len(ims) - 1)
    H = max(i.height for i in ims) + 22
    img = Image.new("RGB", (W, H), (20, 19, 27))
    d = ImageDraw.Draw(img)
    x = 0
    for im, lb in zip(ims, labels):
        img.paste(im, (x, 22))
        d.text((x + 4, 5), lb, fill=(235, 235, 240), font=FONT)
        x += im.width + gap
    img.save(out)


def grid(paths, labels, out, cols=2, crop=None):
    ims = [Image.open(p).convert("RGB") for p in paths]
    if crop:
        ims = [i.crop(crop) for i in ims]
    w, h = ims[0].size
    rows = (len(ims) + cols - 1) // cols
    img = Image.new("RGB", (cols * (w + 6), rows * (h + 24)), (20, 19, 27))
    d = ImageDraw.Draw(img)
    for k, (im, lb) in enumerate(zip(ims, labels)):
        x, y = (k % cols) * (w + 6), (k // cols) * (h + 24)
        img.paste(im, (x, y + 22))
        d.text((x + 4, y + 5), lb, fill=(235, 235, 240), font=FONT)
    img.save(out)


def main(lab, rev):
    if os.path.exists(rev):
        shutil.rmtree(rev)
    os.makedirs(rev)
    for sub in ("conceitos", "previews_mapa", "legibilidade", "configuracoes", "relatorios"):
        os.makedirs(os.path.join(rev, sub))
    cat = []
    for fid, m in MAN.items():
        d = os.path.join(rev, "conceitos", fid)
        os.makedirs(d)
        for f in os.listdir(os.path.join(FX, "sheets")):
            if f == fid + ".png" or f.startswith(fid + "_"):
                shutil.copy(os.path.join(FX, "sheets", f), os.path.join(d, "sheet_" + f))
        frame_board(fid, os.path.join(d, "quadros_%s.png" % fid))
        files = {}
        for key, sub, name, sc in (("x2", "views", fid + "_x2", 1), ("x4", "views", fid + "_x4", 1),
                                   ("walk", "walk", fid, 1), ("compare", "compare", fid, 1)):
            paths, meta = frames_of(os.path.join(lab, sub), name)
            out = os.path.join(d, "%s_%s.gif" % (fid, key))
            gif(paths, out, meta["ms"], sc)
            files[key] = out
            if key == "x2":
                pk = min(len(paths) - 1, round(peak_index(m) * m["frame_ms"] / 50.0) + 1)
                shutil.copy(paths[pk], os.path.join(rev, "previews_mapa", "%s_tamanho_real.png" % fid))
                im = Image.open(paths[pk])
                im.resize((im.width * 2, im.height * 2), Image.NEAREST).save(os.path.join(rev, "previews_mapa", "%s_ampliado.png" % fid))
            if key == "compare":
                pk = min(len(paths) - 1, round(peak_index(m) * m["frame_ms"] / 50.0) + 1)
                src = Image.open(paths[pk]).convert("RGB")
                im = Image.new("RGB", (src.width, src.height + 20), (20, 19, 27))
                im.paste(src, (0, 0))
                dd = ImageDraw.Draw(im)
                for k2, lb in enumerate(["sem efeito", "100%", "60%", "30%", "part. reduzidas"]):
                    dd.text((60 + k2 * 112 - 8, src.height + 4), lb, fill=(235, 235, 240), font=FONT)
                im.save(os.path.join(d, "%s_com_sem_intensidade.png" % fid))
        cat.append((fid, m))
    size_board(os.path.join(rev, "comparacao_de_tamanhos.png"))
    # legibility
    L = os.path.join(lab, "legibility")
    leg = ["1_solo", "2_monstros", "3_grupo5", "4_multidao", "5_boss_seguro", "5_boss_sem_regra", "6_town", "6_sewers"]
    for name in leg:
        paths, meta = frames_of(L, name)
        gif(paths, os.path.join(rev, "legibilidade", name + ".gif"), meta["ms"], every=2)
        shutil.copy(paths[len(paths) * 2 // 3], os.path.join(rev, "legibilidade", name + ".png"))
    grid([os.path.join(rev, "legibilidade", n + ".png") for n in leg],
         ["1 solo", "2 contra monstros", "3 grupo de 5", "4 muitos jogadores com cosméticos", "5 arena de chefe (regra de segurança ligada)",
          "5 arena de chefe (SEM a regra: o que ela evita)", "6 cena clara (cidade)", "6 cena escura (esgoto)"],
         os.path.join(rev, "legibilidade", "_prancha_legibilidade.png"), cols=2, crop=(180, 60, 860, 500))
    # viewer settings
    M = os.path.join(lab, "modes")
    modes = [("all", "Mostrar todos"), ("reduce_others", "Reduzir efeitos dos outros"), ("only_mine", "Apenas os meus"),
             ("hide_large", "Ocultar manifestações grandes"), ("reduce_particles", "Reduzir partículas")]
    pks = []
    for md, lb in modes:
        paths, meta = frames_of(M, md)
        gif(paths, os.path.join(rev, "configuracoes", md + ".gif"), meta["ms"], every=2)
        pk = paths[30]
        shutil.copy(pk, os.path.join(rev, "configuracoes", md + ".png"))
        pks.append(os.path.join(rev, "configuracoes", md + ".png"))
    grid(pks, [lb for _, lb in modes], os.path.join(rev, "configuracoes", "_prancha_configuracoes.png"), cols=2, crop=(240, 80, 800, 480))
    shutil.copy(os.path.join(lab, "perf.json"), os.path.join(rev, "relatorios", "perf.json"))
    for f in ("COSMETIC_FX.md",):
        shutil.copy(os.path.join(ROOT, "docs", f), os.path.join(rev, "relatorios", f))
    shutil.copy(os.path.join(FX, "review_docs", "LEIA-ME.md"), os.path.join(rev, "LEIA-ME.md"))
    for f in ("ARQUITETURA_E_PERFORMANCE.md", "LEGIBILIDADE.md"):
        src = os.path.join(FX, "review_docs", f)
        if os.path.exists(src):
            shutil.copy(src, os.path.join(rev, "relatorios", f))
    shutil.copy(os.path.join(FX, "manifest.json"), os.path.join(rev, "relatorios", "manifest.json"))
    catalogue(rev, cat, json.load(open(os.path.join(lab, "perf.json"))))
    print("review:", rev)


def catalogue(rev, cat, perf):
    cards = []
    for fid, m in cat:
        extra = ("intervalo %.0f s" % m["interval_s"]) if "interval_s" in m else "contínuo"
        cards.append("""
<section class="card" id="%(fid)s">
 <h2>%(name)s <small>%(kind)s</small></h2>
 <p class="meta">Outfit: <b>%(outfit)s</b> · %(w)dx%(h)d px · %(frames)d quadros × %(ms)d ms · %(extra)s · camadas: %(layers)s</p>
 <p>%(note)s</p>
 <div class="row">
  <figure><img src="conceitos/%(fid)s/%(fid)s_x2.gif"><figcaption>Tamanho real (jogo 2x): frente, lado →, lado ←, costas</figcaption></figure>
  <figure><img src="conceitos/%(fid)s/%(fid)s_walk.gif"><figcaption>Andando: segue o personagem e vira com ele</figcaption></figure>
 </div>
 <figure><img src="conceitos/%(fid)s/%(fid)s_x4.gif"><figcaption>Ampliado (4x)</figcaption></figure>
 <figure><img src="conceitos/%(fid)s/%(fid)s_compare.gif"><figcaption>Sem efeito · 100%% · 60%% · 30%% · partículas reduzidas</figcaption></figure>
 <details><summary>Quadro a quadro e spritesheet</summary>
  <img src="conceitos/%(fid)s/quadros_%(fid)s.png">
 </details>
</section>""" % dict(fid=fid, name=m["name"], kind=KIND_PT[m["kind"]], outfit=OUTFIT_PT.get(m["outfit"], m["outfit"]),
                      w=m["w"], h=m["h"], frames=m["frames"], ms=m["frame_ms"], extra=extra, layers=", ".join(m["layers"]), note=m["note"]))
    rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (n, v["fps"], v["frame_ms"], v["update_ms"], v["draw_calls"])
                   for n, v in perf.items() if isinstance(v, dict))
    leg = ["1_solo", "2_monstros", "3_grupo5", "4_multidao", "5_boss_seguro", "5_boss_sem_regra", "6_town", "6_sewers"]
    legt = ["Solo", "Contra monstros", "Grupo de 5", "Muitos jogadores com cosméticos", "Chefe: regra de segurança ligada",
            "Chefe: SEM a regra (o que ela evita)", "Cena clara", "Cena escura"]
    modes = [("all", "Mostrar todos"), ("reduce_others", "Reduzir efeitos dos outros"), ("only_mine", "Apenas os meus"),
             ("hide_large", "Ocultar manifestações grandes"), ("reduce_particles", "Reduzir partículas")]
    html = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Strings — Cosméticos Espirituais</title>
<style>
:root{--bg:#14131b;--card:#1d1c27;--ink:#ebebf0;--dim:#a9a8b8;--acc:#fbf236}
body{background:var(--bg);color:var(--ink);font:15px/1.5 system-ui,sans-serif;margin:0;padding:16px}
main{max-width:1200px;margin:auto} h1{margin:.2em 0} h2 small{color:var(--dim);font-weight:400;font-size:.6em}
img{image-rendering:pixelated;max-width:100%%;height:auto} .card{background:var(--card);border-radius:10px;padding:14px 18px;margin:18px 0}
.row{display:flex;flex-wrap:wrap;gap:12px} figure{margin:8px 0} figcaption{color:var(--dim);font-size:.85em}
.meta{color:var(--dim)} nav a{color:var(--acc);margin-right:10px} table{border-collapse:collapse} td,th{padding:4px 10px;border-bottom:1px solid #333}
.warn{border-left:4px solid var(--acc);padding:6px 12px;background:#24232f}
</style></head><body><main>
<h1>Strings — Outfit Studio: Cosméticos Espirituais</h1>
<p class="warn"><b>Proposta para revisão.</b> Nada foi integrado ao jogo: nenhum outfit, save, combate, colisão ou cliente foi alterado.
Todas as animações abaixo foram capturadas quadro a quadro de uma cena isolada da Godot (<code>tools/cosmetic_fx_lab/lab.gd</code>),
com os outfits reais da segunda rodada, sobre capturas reais do jogo. Nenhuma ilustração estática é apresentada como animação.</p>
<p>Os outfits continuam inteiros (D-091: sem addons). Estes efeitos são uma camada de VFX separada: não modificam o corpo,
o equipamento, a animação base nem a colisão, e são desenhados abaixo de monstros, telegrafias, loot e interface.</p>
<nav>%(nav)s · <a href="#tamanhos">Tamanhos</a><a href="#legibilidade">Legibilidade</a><a href="#config">Configurações</a><a href="#perf">Performance</a></nav>
%(cards)s
<section class="card" id="tamanhos"><h2>Comparação de tamanhos</h2><p>Em cima: tamanho real. Embaixo: 3x sobre grade de 16 px (marcas 16/32/48/64). O corpo é sempre 16x16.</p>
<img src="comparacao_de_tamanhos.png"></section>
<section class="card" id="legibilidade"><h2>Legibilidade em jogo</h2><p>Detalhes em <code>relatorios/LEGIBILIDADE.md</code>.</p>%(leg)s</section>
<section class="card" id="config"><h2>Configurações propostas (cliente)</h2>%(modes)s</section>
<section class="card" id="perf"><h2>Performance (medida no lab)</h2><p>GPU: %(gpu)s · renderer: %(rend)s · VRAM das 15 spritesheets: %(kb)s KB.
Detalhes em <code>relatorios/ARQUITETURA_E_PERFORMANCE.md</code>.</p>
<table><tr><th>personagens com efeito</th><th>fps (sem vsync)</th><th>ms/quadro</th><th>ms de atualização (script)</th><th>draw calls</th></tr>%(rows)s</table></section>
</main></body></html>"""
    nav = "".join('<a href="#%s">%s</a>' % (fid, m["name"]) for fid, m in cat)
    legh = "".join('<figure><img src="legibilidade/%s.gif"><figcaption>%s</figcaption></figure>' % (n, t) for n, t in zip(leg, legt))
    modh = "".join('<figure><img src="configuracoes/%s.gif"><figcaption>%s</figcaption></figure>' % (n, t) for n, t in modes)
    open(os.path.join(rev, "index.html"), "w", encoding="utf-8").write(html % dict(
        nav=nav, cards="".join(cards), leg=legh, modes=modh, rows=rows, gpu=perf.get("gpu", "?"),
        rend=perf.get("renderer", "?"), kb=perf.get("sheets_kb", "?")))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])

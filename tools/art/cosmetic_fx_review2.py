"""Cosmetic FX 2.0 second review package (proposal only).

    python tools/art/cosmetic_fx_review2.py <lab_v1_out> <lab_v2_out> <review_dir>

<lab_v1_out> / <lab_v2_out>: frames captured by tools/cosmetic_fx_lab/lab.gd on the first
round (design/cosmetic_fx) and on this one (--fx=res://design/cosmetic_fx_v2/). Writes only to
<review_dir>: previous models, refined versions, the two alternatives of the priority effects,
sheets, individual frames, GIFs, walking, map previews, before/after, legibility, catalogue."""
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cosmetic_fx_review as R                       # noqa: E402

ROOT = R.ROOT
FX1 = os.path.join(ROOT, "design", "cosmetic_fx")
FX2 = os.path.join(ROOT, "design", "cosmetic_fx_v2")
MAN1 = json.load(open(os.path.join(FX1, "manifest.json"), encoding="utf-8"))
MAN2 = json.load(open(os.path.join(FX2, "manifest.json"), encoding="utf-8"))
FONT = R.FONT
INK = (235, 235, 240)
DIM = (170, 170, 185)
BG = (20, 19, 27)
PRIORITY = {"avatar_carmesim": ["avatar_carmesim_a", "avatar_carmesim_b"],
            "guardiao_das_cordas": ["guardiao_das_cordas_a", "guardiao_das_cordas_b"]}


def use(round_):
    R.FX, R.MAN = (FX1, MAN1) if round_ == 1 else (FX2, MAN2)


def v1_of(fid):
    m = MAN2[fid]
    return m.get("alt_of") or m.get("refined_from") or (fid if m.get("carried_over") else None)


def frames(lab, sub, name):
    return R.frames_of(os.path.join(lab, sub), name)


def label(im, text, sub=None):
    out = Image.new("RGB", (im.width, im.height + (36 if sub else 22)), BG)
    out.paste(im.convert("RGB"), (0, 22 if not sub else 36))
    d = ImageDraw.Draw(out)
    d.text((6, 4), text, fill=INK, font=FONT)
    if sub:
        d.text((6, 19), sub, fill=DIM, font=FONT)
    return out


def hstack(ims, gap=8):
    W = sum(i.width for i in ims) + gap * (len(ims) - 1)
    H = max(i.height for i in ims)
    out = Image.new("RGB", (W, H), BG)
    x = 0
    for i in ims:
        out.paste(i, (x, 0))
        x += i.width + gap
    return out


def vstack(ims, gap=8):
    W = max(i.width for i in ims)
    H = sum(i.height for i in ims) + gap * (len(ims) - 1)
    out = Image.new("RGB", (W, H), BG)
    y = 0
    for i in ims:
        out.paste(i, (0, y))
        y += i.height + gap
    return out


def side_gif(seqs, labels, out, ms=50, every=2):
    """Several captured sequences played side by side (shorter ones hold their last frame)."""
    n = max(len(s) for s in seqs)
    ims = []
    for k in range(0, n, every):
        row = [label(Image.open(s[min(k, len(s) - 1)]), lb) for s, lb in zip(seqs, labels)]
        ims.append(hstack(row).quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=ms * every, loop=0, optimize=True, disposal=1)


def peak_png(lab, sub, name, m):
    paths, _ = frames(lab, sub, name)
    pk = min(len(paths) - 1, round(R.peak_index(m) * m["frame_ms"] / 50.0) + 1)
    return Image.open(paths[pk]).convert("RGB")


def strip(fid, man_round, idx, sc):
    use(man_round)
    m = R.MAN[fid]
    ims = []
    for i in idx:
        fr = R.composite(fid, i).resize((m["w"] * sc, m["h"] * sc), Image.NEAREST)
        ims.append(label(fr, "%02d %s" % (i, R.phase_of(m, i))))
    return hstack(ims, 4)


def key_frames(m, n=8):
    ph = m.get("phases", {})
    pts = []
    for name in ("prep", "energy", "enter", "anticipation", "action", "hold", "exit", "loop"):
        if name in ph:
            a, b = ph[name]
            pts.append((a + b) // 2)
    if len(pts) < 4:
        pts = list(range(0, m["frames"], max(1, m["frames"] // n)))
    return sorted(set(pts))[:n]


def main(lab1, lab2, rev):
    if os.path.exists(rev):
        shutil.rmtree(rev)
    for sub in ("modelos_anteriores", "conceitos", "alternativas", "antes_depois", "previews_mapa", "legibilidade", "configuracoes", "relatorios"):
        os.makedirs(os.path.join(rev, sub))
    # ---- the first round, kept as it was
    use(1)
    for fid in MAN1:
        d = os.path.join(rev, "modelos_anteriores", fid)
        os.makedirs(d)
        for f in os.listdir(os.path.join(FX1, "sheets")):
            if f == fid + ".png" or f.startswith(fid + "_"):
                shutil.copy(os.path.join(FX1, "sheets", f), os.path.join(d, "sheet_" + f))
        paths, meta = frames(lab1, "views", fid + "_x2")
        R.gif(paths, os.path.join(d, fid + "_v1_x2.gif"), meta["ms"])
        R.frame_board(fid, os.path.join(d, "quadros_v1_%s.png" % fid), sc=3)
    # ---- this round
    use(2)
    for fid, m in MAN2.items():
        d = os.path.join(rev, "conceitos", fid)
        os.makedirs(os.path.join(d, "quadros_individuais"))
        for f in os.listdir(os.path.join(FX2, "sheets")):
            if f == fid + ".png" or f.startswith(fid + "_"):
                shutil.copy(os.path.join(FX2, "sheets", f), os.path.join(d, "sheet_" + f))
                sh = Image.open(os.path.join(FX2, "sheets", f))
                for i in range(m["frames"]):
                    sh.crop((i * m["w"], 0, i * m["w"] + m["w"], m["h"])).save(
                        os.path.join(d, "quadros_individuais", "%s_%02d.png" % (f[:-4], i)))
        R.frame_board(fid, os.path.join(d, "quadros_%s.png" % fid), sc=3 if m["w"] > 60 else 4)
        for key, sub, name in (("x2", "views", fid + "_x2"), ("x4", "views", fid + "_x4"), ("walk", "walk", fid), ("compare", "compare", fid)):
            paths, meta = frames(lab2, sub, name)
            R.gif(paths, os.path.join(d, "%s_%s.gif" % (fid, key)), meta["ms"])
        pk = peak_png(lab2, "views", fid + "_x2", m)
        pk.save(os.path.join(rev, "previews_mapa", "%s_tamanho_real.png" % fid))
        pk.resize((pk.width * 2, pk.height * 2), Image.NEAREST).save(os.path.join(rev, "previews_mapa", "%s_ampliado.png" % fid))
        # before / after
        old = v1_of(fid)
        if old and old in MAN1 and not m.get("carried_over"):
            p1, _ = frames(lab1, "views", old + "_x2")
            p2, _ = frames(lab2, "views", fid + "_x2")
            side_gif([p1, p2], ["ANTES (1ª rodada)", "DEPOIS: " + m["name"]], os.path.join(rev, "antes_depois", "%s.gif" % fid))
            a = label(peak_png(lab1, "views", old + "_x2", MAN1[old]), "ANTES (1ª rodada)", MAN1[old]["name"])
            b = label(pk, "DEPOIS", m["name"])
            hstack([a, b], 12).save(os.path.join(rev, "antes_depois", "%s.png" % fid))
    # ---- the two alternatives of each priority effect, against the first version
    for base, alts in PRIORITY.items():
        rows = [label(strip(base, 1, key_frames(MAN1[base]), 3), "1ª rodada", MAN1[base]["name"])]
        for a in alts:
            rows.append(label(strip(a, 2, key_frames(MAN2[a]), 2), MAN2[a]["name"], "quadros-chave: preparação, energia, materialização, antecipação, ação, permanência, dissolução"))
        vstack(rows, 16).save(os.path.join(rev, "alternativas", "%s_quadros_chave.png" % base))
        seqs = [frames(lab1, "views", base + "_x2")[0]] + [frames(lab2, "views", a + "_x2")[0] for a in alts]
        side_gif(seqs, ["1ª rodada"] + [MAN2[a]["name"] for a in alts], os.path.join(rev, "alternativas", "%s_lado_a_lado.gif" % base))
        seqs = [frames(lab2, "views", a + "_x4")[0] for a in alts]
        side_gif(seqs, [MAN2[a]["name"] + " (ampliado)" for a in alts], os.path.join(rev, "alternativas", "%s_ampliado.gif" % base))
    # ---- sizes
    R.size_board(os.path.join(rev, "comparacao_de_tamanhos.png"))
    use(1)
    R.size_board(os.path.join(rev, "modelos_anteriores", "comparacao_de_tamanhos_v1.png"))
    use(2)
    # ---- legibility and settings
    L = os.path.join(lab2, "legibility")
    leg = [("1_solo", "Solo"), ("2_monstros", "Contra monstros"), ("3_grupo5", "Grupo de 5"),
           ("3_grupo5_intenso", "Grupo de 5: cinco manifestações grandes ao mesmo tempo (sem limite)"),
           ("3_grupo5_intenso_limite2", "Grupo de 5 intenso com limite de 2 simultâneas"),
           ("4_multidao", "Muitos jogadores com cosméticos"),
           ("5_boss_seguro", "Arena de chefe (regra de segurança)"), ("5_boss_sem_regra", "Arena de chefe SEM a regra"),
           ("5_boss_intenso", "Chefe + cinco manifestações grandes (regra ligada)"),
           ("5_boss_intenso_sem_regra", "Chefe + cinco manifestações grandes SEM a regra (o que ela evita)"),
           ("5_boss_intenso_limite2", "Chefe + cinco manifestações, regra + limite de 2"),
           ("6_town", "Cena clara"), ("6_sewers", "Cena escura")]
    for name, _ in leg:
        paths, meta = R.frames_of(L, name)
        R.gif(paths, os.path.join(rev, "legibilidade", name + ".gif"), meta["ms"], every=2)
        pk = min(len(paths) - 1, 28)
        shutil.copy(paths[pk], os.path.join(rev, "legibilidade", name + ".png"))
    R.grid([os.path.join(rev, "legibilidade", n + ".png") for n, _ in leg], [t for _, t in leg],
           os.path.join(rev, "legibilidade", "_prancha_legibilidade.png"), cols=2, crop=(180, 20, 860, 500))
    M = os.path.join(lab2, "modes")
    modes = [("all", "Mostrar todos"), ("reduce_others", "Reduzir efeitos dos outros"), ("only_mine", "Apenas os meus"),
             ("hide_large", "Ocultar manifestações grandes"), ("reduce_particles", "Reduzir partículas"),
             ("sem_limite", "Sem limite de manifestações simultâneas"), ("limite_3", "Limite de 3 manifestações simultâneas")]
    for md, _ in modes:
        paths, meta = R.frames_of(M, md)
        R.gif(paths, os.path.join(rev, "configuracoes", md + ".gif"), meta["ms"], every=2)
        shutil.copy(paths[min(len(paths) - 1, 30)], os.path.join(rev, "configuracoes", md + ".png"))
    R.grid([os.path.join(rev, "configuracoes", m_ + ".png") for m_, _ in modes], [t for _, t in modes],
           os.path.join(rev, "configuracoes", "_prancha_configuracoes.png"), cols=2, crop=(240, 40, 800, 480))
    # ---- reports
    shutil.copy(os.path.join(lab2, "perf.json"), os.path.join(rev, "relatorios", "perf.json"))
    shutil.copy(os.path.join(ROOT, "docs", "COSMETIC_FX.md"), os.path.join(rev, "relatorios", "COSMETIC_FX.md"))
    shutil.copy(os.path.join(FX2, "manifest.json"), os.path.join(rev, "relatorios", "manifest_v2.json"))
    shutil.copy(os.path.join(FX1, "manifest.json"), os.path.join(rev, "relatorios", "manifest_v1.json"))
    for f in os.listdir(os.path.join(FX2, "review_docs")):
        dst = os.path.join(rev, f) if f == "LEIA-ME.md" else os.path.join(rev, "relatorios", f)
        shutil.copy(os.path.join(FX2, "review_docs", f), dst)
    catalogue(rev, leg, modes, json.load(open(os.path.join(lab2, "perf.json"))))
    print("review:", rev)


CSS = """:root{--bg:#14131b;--card:#1d1c27;--ink:#ebebf0;--dim:#a9a8b8;--acc:#fbf236}
body{background:var(--bg);color:var(--ink);font:15px/1.5 system-ui,sans-serif;margin:0;padding:16px}
main{max-width:1240px;margin:auto} h2 small{color:var(--dim);font-weight:400;font-size:.6em}
img{image-rendering:pixelated;max-width:100%;height:auto} .card{background:var(--card);border-radius:10px;padding:14px 18px;margin:18px 0}
.row{display:flex;flex-wrap:wrap;gap:12px;align-items:flex-start} figure{margin:8px 0} figcaption{color:var(--dim);font-size:.85em}
.meta{color:var(--dim)} nav a{color:var(--acc);margin-right:10px;white-space:nowrap} table{border-collapse:collapse} td,th{padding:4px 10px;border-bottom:1px solid #333}
.warn{border-left:4px solid var(--acc);padding:6px 12px;background:#24232f} .tag{display:inline-block;background:#2d2b3c;border-radius:6px;padding:0 8px;margin-left:6px;font-size:.75em;color:var(--acc)}"""


def catalogue(rev, leg, modes, perf):
    secs = []
    for base, alts in PRIORITY.items():
        secs.append("""<section class="card" id="alt_%(b)s"><h2>%(n)s <small>duas propostas para escolher</small></h2>
<p>Silhuetas diferentes, não só cores. Em cima, a 1ª rodada; depois as alternativas A e B, quadro a quadro pelas sete etapas.</p>
<figure><img src="alternativas/%(b)s_lado_a_lado.gif"><figcaption>1ª rodada · A · B, em tamanho real</figcaption></figure>
<figure><img src="alternativas/%(b)s_ampliado.gif"><figcaption>A e B ampliados</figcaption></figure>
<figure><img src="alternativas/%(b)s_quadros_chave.png"><figcaption>Quadros-chave</figcaption></figure></section>""" % dict(
            b=base, n=MAN1[base]["name"]))
    for fid, m in MAN2.items():
        tag = "mantida da 1ª rodada" if m.get("carried_over") else ("alternativa" if m.get("alt_of") else "refinada")
        extra = ("a cada %.0f s" % m["interval_s"]) if "interval_s" in m else "contínuo"
        ba = "" if m.get("carried_over") else '<figure><img src="antes_depois/%s.gif"><figcaption>Antes × depois</figcaption></figure>' % fid
        secs.append("""<section class="card" id="%(fid)s"><h2>%(name)s <small>%(kind)s</small><span class="tag">%(tag)s</span></h2>
<p class="meta">Outfit: <b>%(outfit)s</b> · %(w)d×%(h)d px · %(frames)d quadros × %(ms)d ms · %(extra)s · fases: %(ph)s</p>
<p>%(note)s</p>
<div class="row"><figure><img src="conceitos/%(fid)s/%(fid)s_x2.gif"><figcaption>Tamanho real: frente, lado, lado, costas</figcaption></figure>
<figure><img src="conceitos/%(fid)s/%(fid)s_walk.gif"><figcaption>Andando com o efeito ativo</figcaption></figure></div>
<figure><img src="conceitos/%(fid)s/%(fid)s_x4.gif"><figcaption>Ampliado</figcaption></figure>
%(ba)s
<figure><img src="conceitos/%(fid)s/%(fid)s_compare.gif"><figcaption>Sem efeito · 100%% · 60%% · 30%% · partículas reduzidas</figcaption></figure>
<details><summary>Quadro a quadro</summary><img src="conceitos/%(fid)s/quadros_%(fid)s.png"></details></section>""" % dict(
            fid=fid, name=m["name"], kind=R.KIND_PT[m["kind"]], tag=tag, outfit=R.OUTFIT_PT.get(m["outfit"], m["outfit"]),
            w=m["w"], h=m["h"], frames=m["frames"], ms=m["frame_ms"], extra=extra,
            ph=", ".join(m.get("phases", {}).keys()) or "loop", note=m["note"], ba=ba))
    legh = "".join('<figure><img src="legibilidade/%s.gif"><figcaption>%s</figcaption></figure>' % (n, t) for n, t in leg)
    modh = "".join('<figure><img src="configuracoes/%s.gif"><figcaption>%s</figcaption></figure>' % (n, t) for n, t in modes)
    rows = "".join("<tr><td>%s</td><td>%s</td><td>%s</td><td>%s</td><td>%s</td></tr>" % (n, v["fps"], v["frame_ms"], v["update_ms"], v["draw_calls"])
                   for n, v in perf.items() if isinstance(v, dict))
    nav = "".join('<a href="#alt_%s">%s (A/B)</a>' % (b, MAN1[b]["name"]) for b in PRIORITY) + "".join(
        '<a href="#%s">%s</a>' % (f, m["name"]) for f, m in MAN2.items() if not m.get("alt_of"))
    html = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Strings — Cosmetic FX 2.0</title><style>%s</style></head><body><main>
<h1>Strings — Cosmetic FX 2.0: manifestações espirituais</h1>
<p class="warn"><b>Segunda rodada, proposta para aprovação visual.</b> Nada foi integrado: nenhum outfit, save, combate, colisão ou cliente foi alterado.
Todas as animações foram capturadas quadro a quadro na cena isolada da Godot (<code>tools/cosmetic_fx_lab/lab.gd</code>) sobre capturas reais.
O laboratório não equivale à integração em produção.</p>
<p>As grandes manifestações agora são figuras com volume, desenhadas parte a parte (sombreamento em 4 tons DB32, contorno interno e externo),
reconstruídas em cada quadro a partir das articulações: os quadros intermediários continuam nítidos, sem pixels borrados.
Cada manifestação passa pelas sete etapas: preparação, energia, materialização, antecipação, ação, permanência e dissolução.
As auras discretas que já funcionavam (Coroa Espectral, Chamas da Alma) foram mantidas.</p>
<nav>%s · <a href="#tamanhos">Tamanhos</a><a href="#legibilidade">Legibilidade</a><a href="#config">Configurações</a><a href="#perf">Performance</a></nav>
%s
<section class="card" id="tamanhos"><h2>Comparação de tamanhos</h2><p>Em cima tamanho real; embaixo 3x sobre grade de 16 px. O corpo continua 16×16.</p>
<img src="comparacao_de_tamanhos.png"><p>1ª rodada:</p><img src="modelos_anteriores/comparacao_de_tamanhos_v1.png"></section>
<section class="card" id="legibilidade"><h2>Legibilidade</h2><p>Detalhes em <code>relatorios/LEGIBILIDADE_v2.md</code>.</p><div class="row">%s</div></section>
<section class="card" id="config"><h2>Configurações e limite de manifestações simultâneas</h2><div class="row">%s</div></section>
<section class="card" id="perf"><h2>Performance (lab)</h2><p>GPU: %s · renderer: %s</p>
<table><tr><th>personagens com efeito</th><th>fps (sem vsync)</th><th>ms/quadro</th><th>atualização (script)</th><th>draw calls</th></tr>%s</table></section>
</main></body></html>""" % (CSS, nav, "".join(secs), legh, modh, perf.get("gpu", "?"), perf.get("renderer", "?"), rows)
    open(os.path.join(rev, "index.html"), "w", encoding="utf-8").write(html)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], sys.argv[3])

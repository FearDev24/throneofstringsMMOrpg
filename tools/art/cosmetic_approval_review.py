"""Cosmetic approval review package (D-092): everything the owner needs to approve (or not)
each cosmetic, with nothing released. Builds a folder (zip it after):

    python tools/art/cosmetic_approval_review.py <e2e_vazio_dir> <e2e_lab_dir> <second_review_dir> <tests_json> <out_dir>

- real captures of the new interface (tests/e2e/cosmetic_e2e.gd on a scratch server);
- multiplayer GIFs from both clients (burst sequences captured in the real client);
- the A / B alternatives and every other refined cosmetic (from the second art review);
- legibility and viewer settings; the technical report, test results and an approval form;
- index.html."""
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cosmetic_fx_review as R                       # noqa: E402

ROOT = R.ROOT
FONT = R.FONT
MAN2 = json.load(open(os.path.join(ROOT, "design", "cosmetic_fx_v2", "manifest.json"), encoding="utf-8"))
ALTS = {"avatar_carmesim": ["avatar_carmesim_a", "avatar_carmesim_b"], "guardiao_das_cordas": ["guardiao_das_cordas_a", "guardiao_das_cordas_b"]}

UI_SHOTS = [
    ("vazio", "01_aba_outfits", "Aba Outfits (servidor normal): igual a antes"),
    ("vazio", "02_aba_cosmeticos_vazia", "Aba Cosméticos num servidor normal: nenhum aprovado, Nenhum equipado, estado vazio"),
    ("lab_a", "10_lista_lab", "Laboratório: lista com miniaturas, categoria, estado e como obter"),
    ("lab_a", "11_bloqueado_previa", "Um cosmético bloqueado: prévia permitida, Confirmar desabilitado"),
    ("lab_a", "12_previa_dir0", "Prévia: frente"), ("lab_a", "12_previa_dir1", "Prévia: lado"),
    ("lab_a", "12_previa_dir3", "Prévia: costas"), ("lab_a", "13_previa_sem_efeito", "Prévia sem o efeito (comparar)"),
    ("lab_a", "14_previa_ampliada", "Prévia ampliada"), ("lab_a", "15_equipado_janela", "Confirmado: equipado"),
    ("lab_a", "16_mundo_asas", "No mundo, na frente do prédio"),
    ("lab_a", "21_combate_sem_espirito", "Em combate real: nenhum espírito"),
    ("lab_a", "22_espirito_depois_do_combate", "10 s depois de sair do combate: o espírito volta"),
    ("lab_b", "31_so_os_meus", "Opção: apenas os meus (o outro jogador sem efeito)"),
    ("lab_b", "32_reduzir_outros", "Opção: reduzir os dos outros"), ("lab_b", "33_mostrar_todos", "Opção: mostrar todos"),
    ("relog", "40_relog_janela", "Depois de logout e login: continua equipado"), ("relog", "41_nenhum", "Tirando com Nenhum"),
]
MP = [
    ("lab_a", "m_a_asas_parado", "Bram (o próprio cliente): Asas do Arauto paradas"),
    ("lab_a", "m_a_asas_andando", "Bram andando: as asas acompanham"),
    ("lab_a", "m_a_asas_virando", "Bram virando de direção"),
    ("lab_b", "m_b_asas_do_outro", "Lyra (outro cliente) vê as asas de Bram"),
    ("lab_a", "m_a_espirito", "Bram: o Lobo Ancestral 10 s fora de combate"),
    ("lab_b", "m_b_espirito_do_outro", "Lyra vê o Lobo de Bram (sincronizado, ciclo próprio)"),
]


def burst_gif(src_dir, name, out, scale=1):
    meta = json.load(open(os.path.join(src_dir, name + ".json")))
    fr = meta["frames"]
    for i, f in enumerate(fr):                       # the followed player left the screen: stop there
        if f["at"] == [0, 0] or f["at"] == [0.0, 0.0]:
            fr = fr[:i]
            break
    ims, durs = [], []
    for i, f in enumerate(fr):
        x, y = int(f["at"][0]), int(f["at"][1])
        im = Image.open(os.path.join(src_dir, "%s_%02d.png" % (name, i))).convert("RGB").crop((x - 220, y - 250, x + 220, y + 70))
        if scale != 1:
            im = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        ims.append(im.quantize(colors=255, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
        nxt = fr[i + 1]["t"] if i + 1 < len(fr) else f["t"] + 80
        durs.append(max(30, nxt - f["t"]))
    ims[0].save(out, save_all=True, append_images=ims[1:], duration=durs, loop=0, optimize=True, disposal=1)
    ims[len(ims) // 2].convert("RGB").save(out[:-4] + ".png")


def main(vazio, lab, second, tests_json, out):
    if os.path.exists(out):
        shutil.rmtree(out)
    dirs = {k: os.path.join(out, k) for k in ("1_interface", "2_multiplayer", "3_alternativas_AB", "4_cosmeticos_refinados", "5_legibilidade", "relatorios")}
    for d in dirs.values():
        os.makedirs(d)
    src = {"vazio": os.path.join(vazio, "vazio"), "lab_a": os.path.join(lab, "lab_a"), "lab_b": os.path.join(lab, "lab_b"), "relog": os.path.join(lab, "relog")}
    for ph, name, _ in UI_SHOTS:
        shutil.copy(os.path.join(src[ph], name + ".png"), os.path.join(dirs["1_interface"], name + ".png"))
    for ph, name, _ in MP:
        burst_gif(src[ph], name, os.path.join(dirs["2_multiplayer"], name + ".gif"))
        burst_gif(src[ph], name, os.path.join(dirs["2_multiplayer"], name + "_2x.gif"), scale=2)
    # the alternatives and the refined ones, from the second art review (exact 2x lab captures)
    for f in os.listdir(os.path.join(second, "alternativas")):
        shutil.copy(os.path.join(second, "alternativas", f), os.path.join(dirs["3_alternativas_AB"], f))
    for fid, m in MAN2.items():
        dst = dirs["3_alternativas_AB"] if m.get("alt_of") else dirs["4_cosmeticos_refinados"]
        shutil.copytree(os.path.join(second, "conceitos", fid), os.path.join(dst, fid))
        ba = os.path.join(second, "antes_depois", fid + ".gif")
        if os.path.exists(ba):
            shutil.copy(ba, os.path.join(dst, fid, "antes_depois.gif"))
            shutil.copy(ba[:-4] + ".png", os.path.join(dst, fid, "antes_depois.png"))
    for sub in ("legibilidade", "configuracoes"):
        shutil.copytree(os.path.join(second, sub), os.path.join(dirs["5_legibilidade"], sub))
    shutil.copy(os.path.join(second, "comparacao_de_tamanhos.png"), os.path.join(out, "comparacao_de_tamanhos.png"))
    # reports
    for f in ("docs/STRINGS_COSMETIC_SELECTION_SYSTEM.md", "docs/COSMETIC_FX.md", "design/cosmetic_fx_v2/review_docs/LEGIBILIDADE_v2.md",
              "design/cosmetic_fx_v2/review_docs/ARQUITETURA_E_PERFORMANCE_v2.md", "design/cosmetic_selection/benchmark_cliente.json"):
        shutil.copy(os.path.join(ROOT, f), os.path.join(dirs["relatorios"], os.path.basename(f)))
    shutil.copy(os.path.join(second, "relatorios", "perf.json"), os.path.join(dirs["relatorios"], "perf_laboratorio.json"))
    for ph in ("vazio", "lab_a", "lab_b", "relog"):
        shutil.copy(os.path.join(src[ph], "result.json"), os.path.join(dirs["relatorios"], "e2e_%s.json" % ph))
    tests = json.load(open(tests_json, encoding="utf-8"))
    open(os.path.join(dirs["relatorios"], "RESULTADOS_DOS_TESTES.md"), "w", encoding="utf-8").write(tests_md(tests))
    open(os.path.join(out, "FICHA_DE_APROVACAO.md"), "w", encoding="utf-8").write(form())
    shutil.copy(os.path.join(ROOT, "design", "cosmetic_selection", "LEIA-ME_APROVACAO.md"), os.path.join(out, "LEIA-ME.md"))
    catalogue(out, tests)
    print("package:", out)


def tests_md(t):
    lines = ["# Resultados dos testes (código atual, depois da última alteração do cliente)", ""]
    lines.append("| Teste | Resultado |")
    lines.append("|---|---|")
    for row in t["rows"]:
        lines.append("| %s | %s |" % (row[0], row[1]))
    lines += ["", "Detalhes do E2E por fase: `e2e_vazio.json`, `e2e_lab_a.json`, `e2e_lab_b.json`, `e2e_relog.json`."]
    for k, v in t.get("notes", {}).items():
        lines.append("- **%s**: %s" % (k, v))
    return "\n".join(lines) + "\n"


def form():
    lines = ["# Ficha de aprovação dos cosméticos", "",
             "Nada está liberado. Marque o que aprova; só depois disso algum cosmético entra em `resources/data/cosmetics.json` (`\"approved\": true`).", "",
             "## Escolha entre alternativas", "",
             "| Cosmético | A | B | Nenhuma (refazer) | Observações |", "|---|---|---|---|---|",
             "| Avatar Carmesim | [ ] Colosso | [ ] Fúria | [ ] | |",
             "| Guardião das Cordas | [ ] Tecelão Velado | [ ] Sentinela Tecida | [ ] | |", "",
             "## Demais cosméticos", "",
             "| Cosmético | Categoria | Comportamento | Aprovar | Ajustar | Rejeitar | Observações |", "|---|---|---|---|---|---|---|"]
    for fid, m in MAN2.items():
        if m.get("alt_of"):
            continue
        beh = "a cada 10 s, fora de combate" if (m["kind"] == "manifestation" or "interval_s" in m) else "contínuo"
        cat = {"aura": "Aura", "wings": "Asas", "manifestation": "Espírito"}.get(m["kind"], "Outro")
        lines.append("| %s | %s | %s | [ ] | [ ] | [ ] | |" % (m["name"], cat, beh))
    lines += ["", "## Também a decidir", "",
              "- Como cada um será obtido (missão, evento, conquista, loja de cosméticos).",
              "- Se o celular usa \"Reduzir os dos outros\" por padrão.",
              "- Combinações (aura + asas) continuam fora até nova aprovação."]
    return "\n".join(lines) + "\n"


CSS = """:root{--bg:#14131b;--card:#1d1c27;--ink:#ebebf0;--dim:#a9a8b8;--acc:#fbf236;--ok:#7fd88a}
body{background:var(--bg);color:var(--ink);font:15px/1.5 system-ui,sans-serif;margin:0;padding:16px}
main{max-width:1240px;margin:auto} h2 small{color:var(--dim);font-weight:400;font-size:.6em}
img{image-rendering:pixelated;max-width:100%;height:auto} .card{background:var(--card);border-radius:10px;padding:14px 18px;margin:18px 0}
.row{display:flex;flex-wrap:wrap;gap:12px;align-items:flex-start} figure{margin:8px 0;max-width:100%} figcaption{color:var(--dim);font-size:.85em}
nav a{color:var(--acc);margin-right:10px;white-space:nowrap} table{border-collapse:collapse} td,th{padding:4px 10px;border-bottom:1px solid #333;text-align:left}
.warn{border-left:4px solid var(--acc);padding:6px 12px;background:#24232f} .ok{color:var(--ok)} .tag{display:inline-block;background:#2d2b3c;border-radius:6px;padding:0 8px;margin-left:6px;font-size:.75em;color:var(--acc)}
.thumbs figure{width:420px}"""


def catalogue(out, tests):
    ui = "".join('<figure><img src="1_interface/%s.png"><figcaption>%s</figcaption></figure>' % (n, c) for _, n, c in UI_SHOTS)
    mp = "".join('<figure><img src="2_multiplayer/%s_2x.gif"><figcaption>%s</figcaption></figure>' % (n, c) for _, n, c in MP)
    alts = ""
    for base, ab in ALTS.items():
        cards = "".join("""<div class="card"><h3>%s</h3><p>%s</p><div class="row">
<figure><img src="3_alternativas_AB/%s/%s_x2.gif"><figcaption>Tamanho real: frente, lado, lado, costas</figcaption></figure>
<figure><img src="3_alternativas_AB/%s/%s_walk.gif"><figcaption>Andando</figcaption></figure></div>
<figure><img src="3_alternativas_AB/%s/%s_x4.gif"><figcaption>Ampliado</figcaption></figure>
<figure><img src="3_alternativas_AB/%s/antes_depois.gif"><figcaption>1ª rodada × esta</figcaption></figure>
<details><summary>Quadro a quadro</summary><img src="3_alternativas_AB/%s/quadros_%s.png"></details></div>""" % (
            MAN2[a]["name"], MAN2[a]["note"], a, a, a, a, a, a, a, a, a) for a in ab)
        alts += """<section class="card" id="%s"><h2>%s <small>escolha A ou B</small></h2>
<figure><img src="3_alternativas_AB/%s_lado_a_lado.gif"><figcaption>1ª rodada · A · B lado a lado</figcaption></figure>
<figure><img src="3_alternativas_AB/%s_ampliado.gif"><figcaption>A e B ampliados</figcaption></figure>
<figure><img src="3_alternativas_AB/%s_quadros_chave.png"><figcaption>Quadros-chave das sete etapas</figcaption></figure>%s</section>""" % (
            base, {"avatar_carmesim": "Avatar Carmesim", "guardiao_das_cordas": "Guardião das Cordas"}[base], base, base, base, cards)
    refined = ""
    for fid, m in MAN2.items():
        if m.get("alt_of"):
            continue
        beh = "a cada 10 s, fora de combate" if (m["kind"] == "manifestation" or "interval_s" in m) else "contínuo (inclusive em combate)"
        tag = "mantida da 1ª rodada" if m.get("carried_over") else "refinada"
        ba = "" if m.get("carried_over") else '<figure><img src="4_cosmeticos_refinados/%s/antes_depois.gif"><figcaption>Antes × depois</figcaption></figure>' % fid
        refined += """<section class="card" id="%s"><h2>%s<span class="tag">%s</span></h2><p><b>%s</b> · %d×%d px · %s</p><p>%s</p>
<div class="row"><figure><img src="4_cosmeticos_refinados/%s/%s_x2.gif"><figcaption>Tamanho real, 4 direções</figcaption></figure>
<figure><img src="4_cosmeticos_refinados/%s/%s_walk.gif"><figcaption>Andando</figcaption></figure></div>
<figure><img src="4_cosmeticos_refinados/%s/%s_x4.gif"><figcaption>Ampliado</figcaption></figure>%s
<figure><img src="4_cosmeticos_refinados/%s/%s_compare.gif"><figcaption>Sem efeito · 100%% · 60%% · 30%% · partículas reduzidas</figcaption></figure></section>""" % (
            fid, m["name"], tag, R.KIND_PT[m["kind"]], m["w"], m["h"], beh, m["note"], fid, fid, fid, fid, fid, fid, ba, fid, fid)
    leg = ["3_grupo5_intenso", "3_grupo5_intenso_limite2", "5_boss_intenso", "5_boss_intenso_sem_regra", "5_boss_intenso_limite2", "6_sewers"]
    legh = "".join('<figure><img src="5_legibilidade/legibilidade/%s.gif"><figcaption>%s</figcaption></figure>' % (n, n.replace("_", " ")) for n in leg)
    trows = "".join("<tr><td>%s</td><td class='ok'>%s</td></tr>" % (a, b) for a, b in tests["rows"])
    nav = '<a href="#interface">Interface</a><a href="#multiplayer">Multiplayer</a><a href="#avatar_carmesim">Avatar A/B</a><a href="#guardiao_das_cordas">Guardião A/B</a>' + "".join(
        '<a href="#%s">%s</a>' % (f, m["name"]) for f, m in MAN2.items() if not m.get("alt_of")) + '<a href="#legibilidade">Legibilidade</a><a href="#testes">Testes</a>'
    html = """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Strings — Aprovação de Cosméticos</title><style>%s</style></head><body><main>
<h1>Strings — Revisão para aprovação dos cosméticos</h1>
<p class="warn"><b>Nada foi liberado.</b> O sistema de seleção (D-092) está no jogo, aprovado na arquitetura e nas regras; nenhum cosmético está habilitado em produção.
Os modelos aparecem aqui como protótipos de laboratório para você escolher. Marque suas escolhas em <code>FICHA_DE_APROVACAO.md</code>.</p>
<p><b>Regras confirmadas:</b> categorias (auras, asas, espíritos, outros) e comportamentos (<code>continuous</code>, <code>periodic_out_of_combat</code>) independentes;
auras contínuas também em combate; espíritos a cada 10 s, só fora de combate, somem na hora ao entrar em combate, contagem reinicia ao sair;
no máximo 3 manifestações simultâneas, sem fila de efeitos atrasados; nenhum atributo ou mudança de jogabilidade.</p>
<nav>%s</nav>
<section class="card" id="interface"><h2>Interface real <small>cliente do jogo, servidor de teste</small></h2><div class="row thumbs">%s</div></section>
<section class="card" id="multiplayer"><h2>Multiplayer: dois jogadores <small>Bram e Lyra, dois clientes reais ao mesmo tempo</small></h2>
<p>Sequências gravadas em tempo real pelos dois clientes (ampliadas 2× para ver; os mesmos GIFs em tamanho real estão na pasta).</p><div class="row">%s</div></section>
%s
<h2 style="margin-top:28px">Demais cosméticos refinados</h2>%s
<section class="card"><h2>Comparação de tamanhos</h2><img src="comparacao_de_tamanhos.png"></section>
<section class="card" id="legibilidade"><h2>Legibilidade no caso mais intenso</h2><p>Mais cenas em <code>5_legibilidade/</code>.</p><div class="row">%s</div></section>
<section class="card" id="testes"><h2>Testes (código atual)</h2><table>%s</table><p>Relatório técnico: <code>relatorios/STRINGS_COSMETIC_SELECTION_SYSTEM.md</code>.</p></section>
</main></body></html>""" % (CSS, nav, ui, mp, alts, refined, legh, trows)
    open(os.path.join(out, "index.html"), "w", encoding="utf-8").write(html)


if __name__ == "__main__":
    main(*sys.argv[1:6])

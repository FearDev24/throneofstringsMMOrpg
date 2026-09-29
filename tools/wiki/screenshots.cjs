// Screenshots of the generated wiki at desktop and phone width (proof for docs/wiki_screens/).
//   node tools/wiki/screenshots.cjs [wikiDir] [outDir]
// Needs Playwright with Chromium (NODE_PATH=$(npm root -g) if it is installed globally).
const { chromium } = require("playwright");
const path = require("node:path");
const fs = require("node:fs");
const { pathToFileURL } = require("node:url");

const wiki = path.resolve(process.argv[2] || "wiki");
const out = path.resolve(process.argv[3] || "docs/wiki_screens");
fs.mkdirSync(out, { recursive: true });

const pages = [
  ["01_inicio", "index.html"],
  ["02_criaturas_indice", "criaturas/index.html"],
  ["03_criatura_bog_lurker", "criaturas/bog_lurker.html"],
  ["04_chefe_hoarfrost_wyrm", "chefes/hoarfrost_wyrm.html"],
  ["05_itens_indice", "itens/index.html"],
  ["06_item_ember_wand", "itens/ember_wand.html"],
  ["07_magia_inferno_wave", "magias/inferno_wave.html"],
  ["08_runa_cinder_wall", "magias/rune_cinder_wall.html"],
  ["09_mapa_hollowmere", "mapas/town.html"],
  ["10_mapa_greenwood", "mapas/greenwood.html"],
  ["11_vocacao_cleric", "vocacoes/cleric.html"],
  ["12_npc_brom", "npcs/merchant.html"],
  ["13_missao_crown_of_ash", "missoes/orc_chief.html"],
  ["14_mecanicas", "mecanicas/index.html"],
  ["15_historia", "historia/01-origem-do-universo.html"],
  ["16_atualizacoes", "atualizacoes.html"],
  ["17_screenshots", "screenshots.html"],
];
const sizes = [["desktop", { width: 1366, height: 900 }, false], ["phone", { width: 390, height: 844 }, true]];
const only = process.env.ONLY ? process.env.ONLY.split(",") : null;

(async () => {
const browser = await chromium.launch();
for (const [tag, viewport, mobile] of sizes) {
  const ctx = await browser.newContext({ viewport, deviceScaleFactor: 1, isMobile: mobile, hasTouch: mobile });
  const page = await ctx.newPage();
  for (const [name, rel] of pages) {
    if (only && !only.includes(name)) continue;
    await page.goto(pathToFileURL(path.join(wiki, rel)).href, { waitUntil: "load" });
    await page.evaluate(() => document.fonts && document.fonts.ready);
    await page.waitForTimeout(300);
    const full = !["14", "15", "17"].some((p) => name.startsWith(p));
    await page.screenshot({ path: path.join(out, `${name}_${tag}.png`), fullPage: full && tag === "desktop" ? true : false });
    // a filtered/search view for proof that the JS works
  }
  if (!only || only.includes("18_busca")) {
    await page.goto(pathToFileURL(path.join(wiki, "index.html")).href);
    await page.fill("#q", "frost");
    await page.waitForTimeout(200);
    await page.screenshot({ path: path.join(out, `18_busca_${tag}.png`) });
  }
  if (!only || only.includes("19_filtro")) {
    await page.goto(pathToFileURL(path.join(wiki, "criaturas/index.html")).href);
    await page.selectOption("select[data-key=weak]", "fire");
    await page.waitForTimeout(200);
    await page.screenshot({ path: path.join(out, `19_filtro_fraco_fogo_${tag}.png`), fullPage: tag === "desktop" });
  }
  await ctx.close();
}
await browser.close();
console.log("screenshots in", out);
})();

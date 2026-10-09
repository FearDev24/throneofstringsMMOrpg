// Ranking page (GET /api/ranking, server/scripts/network/ranking.gd): categories, skill and
// vocation filters, a podium for the top three and the list below. The page's state lives in
// the address (#level, #skills/sword, ...), so a link opens the same view.
(function () {
  "use strict";
  var S = window.Strings;
  var SKILLS = [["sword", "Espada"], ["axe", "Machado"], ["club", "Clava"], ["distance", "Distância"],
    ["shielding", "Escudo"], ["magic", "Magia"]];
  var VOCS = [["", "Todas"], ["warrior", "Warrior"], ["archer", "Archer"], ["mage", "Mage"], ["cleric", "Cleric"]];
  var VALUE = { level: "Nível", skills: "Habilidade", bosses: "Chefes derrotados", achievements: "Conquistas" };
  var data = null, cat = "level", skill = "sword", voc = "";

  function $(s) { return document.querySelector(s); }
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined && text !== null) e.textContent = text;
    return e;
  }

  function readHash() {
    var h = location.hash.replace(/^#/, "").split("/");
    if (VALUE[h[0]]) cat = h[0];
    if (cat === "skills" && h[1] && SKILLS.some(function (s) { return s[0] === h[1]; })) skill = h[1];
  }
  function writeHash() {
    var h = "#" + cat + (cat === "skills" ? "/" + skill : "");
    if (location.hash !== h) history.replaceState(null, "", h);
  }

  function chips(box, list, cur, pick) {
    box.textContent = "";
    list.forEach(function (it) {
      var b = el("button", "rk-chip" + (it[0] === cur ? " on" : ""), it[1]);
      b.type = "button";
      b.setAttribute("aria-pressed", it[0] === cur ? "true" : "false");
      b.addEventListener("click", function () { pick(it[0]); });
      box.appendChild(b);
    });
  }

  function rows() {
    if (!data) return [];
    var list = cat === "skills" ? (data.skills && data.skills[skill]) || [] : data[cat] || [];
    return voc ? list.filter(function (r) { return r.vocation === voc; }) : list;
  }

  function art(r, size) {
    var img = el("img", "px");
    img.src = "img/" + r.vocation + "_walk.gif";
    img.alt = "";
    img.width = size; img.height = size;
    img.onerror = function () { img.style.visibility = "hidden"; };
    return img;
  }

  function render() {
    document.querySelectorAll(".rk-tab").forEach(function (t) {
      var on = t.getAttribute("data-cat") === cat;
      t.classList.toggle("on", on);
      t.setAttribute("aria-selected", on ? "true" : "false");
    });
    var sk = $("#rk-skills");
    sk.hidden = cat !== "skills";
    chips(sk, SKILLS, skill, function (v) { skill = v; writeHash(); render(); });
    chips($("#rk-vocs"), VOCS, voc, function (v) { voc = v; render(); });

    var podium = $("#rk-podium"), list = $("#rk-list");
    podium.textContent = ""; list.textContent = "";
    if (!data) return;
    var all = rows();
    if (!all.length) {
      var e = el("div", "empty");
      e.appendChild(el("p", "", cat === "bosses" ? "Ninguém derrotou um chefe ainda. Que tal ser o primeiro?"
        : "Ainda não há ninguém aqui."));
      podium.appendChild(e);
      return;
    }
    var label = cat === "skills" ? SKILLS.filter(function (s) { return s[0] === skill; })[0][1] : VALUE[cat];
    // podium: 2nd, 1st, 3rd (the winner in the middle, taller)
    [1, 0, 2].forEach(function (i) {
      var r = all[i];
      if (!r) return;
      var p = el("div", "rk-place p" + (i + 1));
      p.appendChild(el("span", "rk-medal", String(i + 1)));
      var a = el("div", "rk-art"); a.appendChild(art(r, 64)); p.appendChild(a);
      p.appendChild(el("strong", "rk-name", r.name));
      p.appendChild(el("span", "rk-voc", r.vocation_name + (cat === "level" ? "" : " · nível " + r.level)));
      var v = el("span", "rk-val"); v.appendChild(el("b", "", String(r.value))); v.appendChild(document.createTextNode(" " + label.toLowerCase()));
      p.appendChild(v);
      podium.appendChild(p);
    });
    all.slice(3).forEach(function (r, i) {
      var li = el("li", "rk-row");
      li.appendChild(el("span", "rk-pos", String(i + 4)));
      var a = el("span", "rk-mini"); a.appendChild(art(r, 32)); li.appendChild(a);
      var who = el("span", "rk-who");
      who.appendChild(el("strong", "", r.name));
      who.appendChild(el("span", "rk-voc", r.vocation_name + (cat === "level" ? "" : " · nível " + r.level)));
      li.appendChild(who);
      li.appendChild(el("span", "rk-num", String(r.value)));
      list.appendChild(li);
    });
  }

  function updatedText() {
    if (!data || !data.updated_at) return "";
    var mins = Math.max(0, Math.round((Date.now() / 1000 - data.updated_at) / 60));
    var when = mins < 1 ? "agora mesmo" : "há " + mins + (mins === 1 ? " minuto" : " minutos");
    return data.players + (data.players === 1 ? " personagem" : " personagens") + " · atualizado " + when;
  }

  function load() {
    S.call("GET", "/ranking").then(function (r) {
      if (!r.ok) {
        $("#rk-updated").textContent = S.errorText(r);
        return;
      }
      data = r;
      $("#rk-updated").textContent = updatedText();
      render();
    });
  }

  document.querySelectorAll(".rk-tab").forEach(function (t) {
    t.addEventListener("click", function () { cat = t.getAttribute("data-cat"); writeHash(); render(); });
  });
  window.addEventListener("hashchange", function () { readHash(); render(); });
  readHash();
  render();
  load();
  setInterval(function () { $("#rk-updated").textContent = updatedText(); }, 60000);
})();

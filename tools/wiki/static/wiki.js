/* Strings wiki: search, table filters/sorting, map marker toggle, spell calculator.
   No libraries, no network: works from file:// and on GitHub Pages. */
(function () {
  "use strict";
  var ROOT = document.documentElement.getAttribute("data-root") || "";
  function norm(s) {
    return (s || "").toString().toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "");
  }

  // ---- menu: on phones the groups fold behind the "Menu" button ----
  var nav = document.querySelector("nav.sections"), tog = nav && nav.querySelector(".nav-toggle");
  if (tog) tog.addEventListener("click", function () {
    var open = nav.classList.toggle("open");
    tog.setAttribute("aria-expanded", open ? "true" : "false");
  });

  // ---- search (index in js/search-index.js: window.WIKI_INDEX = [[title, url, kind, extra], ...]) ----
  var input = document.getElementById("q");
  var box = document.getElementById("q-results");
  var sel = -1;
  function results(q) {
    var idx = window.WIKI_INDEX || [];
    q = norm(q).trim();
    if (!q) return [];
    var words = q.split(/\s+/), out = [];
    for (var i = 0; i < idx.length; i++) {
      var e = idx[i], t = norm(e[0]), hay = t + " " + norm(e[2]) + " " + norm(e[3]);
      var ok = true;
      for (var w = 0; w < words.length; w++) if (hay.indexOf(words[w]) < 0) { ok = false; break; }
      if (!ok) continue;
      var score = t === q ? 0 : (t.indexOf(q) === 0 ? 1 : (t.indexOf(q) >= 0 ? 2 : 3));
      out.push([score, t.length, e]);
    }
    out.sort(function (a, b) { return a[0] - b[0] || a[1] - b[1]; });
    return out.slice(0, 14).map(function (x) { return x[2]; });
  }
  function render() {
    var r = results(input.value);
    box.innerHTML = "";
    sel = -1;
    r.forEach(function (e) {
      var a = document.createElement("a");
      a.href = ROOT + e[1];
      var t = document.createElement("span"); t.textContent = e[0];
      var k = document.createElement("span"); k.className = "k"; k.textContent = e[2];
      a.appendChild(t); a.appendChild(k); box.appendChild(a);
    });
    if (!r.length && input.value.trim()) {
      var n = document.createElement("a"); n.textContent = "Nada encontrado"; box.appendChild(n);
    }
    box.classList.toggle("open", !!input.value.trim());
  }
  if (input && box) {
    input.addEventListener("input", render);
    input.addEventListener("focus", render);
    input.addEventListener("keydown", function (ev) {
      var links = box.querySelectorAll("a[href]");
      if (ev.key === "ArrowDown" || ev.key === "ArrowUp") {
        ev.preventDefault();
        sel = Math.max(0, Math.min(links.length - 1, sel + (ev.key === "ArrowDown" ? 1 : -1)));
        links.forEach(function (l, i) { l.classList.toggle("sel", i === sel); });
      } else if (ev.key === "Enter" && links.length) {
        location.href = links[Math.max(sel, 0)].href;
      } else if (ev.key === "Escape") {
        box.classList.remove("open");
      }
    });
    document.addEventListener("click", function (ev) {
      if (!ev.target.closest || !ev.target.closest(".search")) box.classList.remove("open");
    });
  }

  // ---- filters: <div class="filters" data-for="tableId"> with [data-key] selects and [data-min]/[data-max] numbers ----
  document.querySelectorAll(".filters[data-for]").forEach(function (f) {
    var table = document.getElementById(f.getAttribute("data-for"));
    if (!table) return;
    var rows = Array.prototype.slice.call(table.querySelectorAll("tbody tr"));
    var counter = f.querySelector(".count");
    function apply() {
      var shown = 0;
      rows.forEach(function (row) {
        var ok = true;
        f.querySelectorAll("select[data-key]").forEach(function (s) {
          if (!ok || !s.value) return;
          var vals = (row.getAttribute("data-" + s.getAttribute("data-key")) || "").split(" ");
          if (vals.indexOf(s.value) < 0) ok = false;
        });
        f.querySelectorAll("input[data-min]").forEach(function (i) {
          if (ok && i.value !== "" && parseFloat(row.getAttribute("data-" + i.getAttribute("data-min"))) < parseFloat(i.value)) ok = false;
        });
        f.querySelectorAll("input[data-max]").forEach(function (i) {
          if (ok && i.value !== "" && parseFloat(row.getAttribute("data-" + i.getAttribute("data-max"))) > parseFloat(i.value)) ok = false;
        });
        f.querySelectorAll("input[data-text]").forEach(function (i) {
          if (ok && i.value && norm(row.textContent).indexOf(norm(i.value)) < 0) ok = false;
        });
        row.style.display = ok ? "" : "none";
        if (ok) shown++;
      });
      if (counter) counter.textContent = shown + " de " + rows.length;
    }
    f.addEventListener("input", apply);
    f.addEventListener("change", apply);
    var reset = f.querySelector("button[type=reset]");
    if (reset) reset.addEventListener("click", function () {
      f.querySelectorAll("select, input").forEach(function (e) { e.value = ""; });
      apply();
    });
    apply();
  });

  // ---- sortable tables: <th data-sort="num|text"> ----
  document.querySelectorAll("table.data").forEach(function (table) {
    table.querySelectorAll("th[data-sort]").forEach(function (th, _i) {
      var col = Array.prototype.indexOf.call(th.parentNode.children, th);
      var asc = true;
      th.addEventListener("click", function () {
        var body = table.tBodies[0];
        var rows = Array.prototype.slice.call(body.rows);
        var num = th.getAttribute("data-sort") === "num";
        rows.sort(function (a, b) {
          var x = a.cells[col], y = b.cells[col];
          var vx = x.getAttribute("data-v") || x.textContent, vy = y.getAttribute("data-v") || y.textContent;
          if (num) { vx = parseFloat(vx) || 0; vy = parseFloat(vy) || 0; return asc ? vx - vy : vy - vx; }
          return asc ? norm(vx).localeCompare(norm(vy)) : norm(vy).localeCompare(norm(vx));
        });
        rows.forEach(function (r) { body.appendChild(r); });
        asc = !asc;
      });
    });
  });

  // ---- map markers toggle ----
  document.querySelectorAll("input[data-marks]").forEach(function (cb) {
    var view = document.getElementById(cb.getAttribute("data-marks"));
    cb.addEventListener("change", function () { view.classList.toggle("nomarks", !cb.checked); });
  });

  // ---- spell calculator: level*lf + skill*sf + base (weapon: skill = weapon_skill*attack/20) ----
  document.querySelectorAll("form.calc").forEach(function (form) {
    var d = form.dataset, out = form.querySelector("output");
    function calc() {
      var lvl = parseFloat(form.elements.level.value) || 0;
      var sk = parseFloat(form.elements.skill.value) || 0;
      if (d.formula === "weapon") sk = sk * (parseFloat(form.elements.attack.value) || 0) / 20;
      var lf = parseFloat(d.lf), s0 = parseFloat(d.s0), s1 = parseFloat(d.s1), b0 = parseFloat(d.b0), b1 = parseFloat(d.b1);
      var mn = Math.floor(lvl * lf + sk * s0 + b0), mx = Math.floor(lvl * lf + sk * s1 + b1);
      out.textContent = mn + " – " + Math.max(mn, mx);
    }
    form.addEventListener("input", calc);
    calc();
  });

  // ---- gallery viewer: an image opens over the page (arrows, Esc, click outside), so the
  // player never leaves the gallery. Without JS the link still opens the image file.
  var figs = Array.prototype.slice.call(document.querySelectorAll(".gallery figure a"));
  if (figs.length) {
    var ov = document.createElement("div");
    ov.className = "lightbox";
    ov.setAttribute("hidden", "");
    ov.innerHTML = '<button class="lb-close" aria-label="Voltar à galeria">✕ Voltar à galeria</button>' +
      '<button class="lb-prev" aria-label="Anterior">‹</button><figure><img alt=""><figcaption></figcaption></figure>' +
      '<button class="lb-next" aria-label="Próxima">›</button>';
    document.body.appendChild(ov);
    var img = ov.querySelector("img"), cap = ov.querySelector("figcaption"), cur = 0;
    function show(i) {
      cur = (i + figs.length) % figs.length;
      var a = figs[cur];
      img.src = a.getAttribute("href");
      var fc = a.parentNode.querySelector("figcaption");
      cap.textContent = (fc ? fc.textContent : "") + "  ·  " + (cur + 1) + " / " + figs.length;
      ov.removeAttribute("hidden");
      document.body.classList.add("lb-open");
    }
    function hide() { ov.setAttribute("hidden", ""); document.body.classList.remove("lb-open"); img.removeAttribute("src"); }
    figs.forEach(function (a, i) {
      a.addEventListener("click", function (ev) { ev.preventDefault(); show(i); });
    });
    ov.querySelector(".lb-close").addEventListener("click", hide);
    ov.querySelector(".lb-prev").addEventListener("click", function (ev) { ev.stopPropagation(); show(cur - 1); });
    ov.querySelector(".lb-next").addEventListener("click", function (ev) { ev.stopPropagation(); show(cur + 1); });
    ov.addEventListener("click", function (ev) { if (ev.target === ov) hide(); });
    document.addEventListener("keydown", function (ev) {
      if (ov.hasAttribute("hidden")) return;
      if (ev.key === "Escape") hide();
      else if (ev.key === "ArrowLeft") show(cur - 1);
      else if (ev.key === "ArrowRight") show(cur + 1);
    });
  }
})();

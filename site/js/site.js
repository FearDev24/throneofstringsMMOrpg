// Home page: downloads, community links, server address, account sign-up.
(function () {
  "use strict";
  var S = window.Strings;
  var cfg = S.cfg;

  function $(sel) { return document.querySelector(sel); }
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text) e.textContent = text;
    return e;
  }

  // ---- community links ----
  var links = cfg.links || {};
  document.querySelectorAll("a[data-link]").forEach(function (a) {
    var url = links[a.getAttribute("data-link")];
    if (url) { a.href = url; a.target = "_blank"; a.rel = "noopener"; a.hidden = false; }
  });

  // ---- server address ----
  // (only on pages that still show it: the downloaded game has the server built in)
  var addr = $("#server-addr");
  if (addr) addr.textContent = cfg.serverAddress || "";
  if (addr) addr.addEventListener("click", function () {
    if (!navigator.clipboard) return;
    navigator.clipboard.writeText(addr.textContent).then(function () {
      addr.classList.add("done");
      setTimeout(function () { addr.classList.remove("done"); }, 1500);
    }, function () {});
  });

  // ---- downloads ----
  // downloads/latest.json (tools/upload_builds.ps1) names this release's own files
  // (strings-android-v8.apk ...): a download never mixes two releases. Without it the plain
  // names from config.js are used.
  var box = $("#downloads");
  fetch("downloads/latest.json", { cache: "no-store" }).then(function (r) {
    return r.ok ? r.json() : null;
  }, function () { return null; }).then(function (latest) {
    (cfg.downloads || []).forEach(function (d) {
      var file = latest && latest[d.id] ? "downloads/" + latest[d.id] : d.file;
      addDownload({ id: d.id, label: d.label, detail: d.detail, file: file });
    });
  }, function () {
    (cfg.downloads || []).forEach(addDownload);
  });
  function addDownload(d) {
    var card = el("div", "dl");
    card.className = "dl dl-" + (d.id || "");
    card.appendChild(el("span", "t", d.label));
    var detail = el("span", "d", d.detail || "");
    card.appendChild(detail);
    var btn = el("a", "btn primary", "Baixar para " + d.label);
    btn.href = d.file;
    btn.setAttribute("download", "");
    card.appendChild(btn);
    box.appendChild(card);
    // Files hosted next to the site: show "Em breve" until the build is uploaded.
    if (!/^https?:/.test(d.file)) {
      fetch(d.file, { method: "HEAD", cache: "no-store" }).then(function (r) {
        if (!r.ok) { unavailable(btn); return; }
        var bytes = parseInt(r.headers.get("Content-Length") || "0", 10);
        if (bytes > 0) detail.textContent += " · " + (bytes / 1048576).toFixed(1).replace(".", ",") + " MB";
      }, function () { unavailable(btn); });
    }
  }
  function unavailable(btn) {
    btn.textContent = "Em breve";
    btn.setAttribute("aria-disabled", "true");
    btn.removeAttribute("href");
  }

  // ---- sign-up: creates the account, signs in and opens the dashboard ----
  var form = $("#register");
  var msg = $("#register-msg");
  function show(text, ok) { msg.textContent = text; msg.className = "msg " + (ok ? "ok" : "err"); }
  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var account = form.account.value.trim().toLowerCase();
    var email = form.email.value.trim();
    var pw = form.password.value;
    if (!/^[a-z0-9_]{3,20}$/.test(account)) return show("Nome de conta inválido: use de 3 a 20 letras, números ou _.", false);
    if (!/^[^@\s]+@[^@\s.]+(\.[^@\s.]+)+$/.test(email)) return show("Digite um e-mail válido.", false);
    if (pw.length < 8 || pw.length > 64) return show("A senha precisa ter de 8 a 64 caracteres.", false);
    if (pw !== form.password2.value) return show("As senhas não são iguais.", false);
    var button = form.querySelector("button");
    button.disabled = true;
    show("Criando conta…", true);
    S.call("POST", "/register", { account: account, email: email, password: pw, website: form.website.value }).then(function (res) {
      if (!res.ok) { show(S.errorText(res), false); return; }
      // Servers that require a confirmed e-mail answer the login with email_unconfirmed;
      // the others (local servers) open the dashboard right away.
      return S.call("POST", "/login", { account: account, password: pw }).then(function (lr) {
        if (lr.ok) {
          S.signedIn(lr.account, lr.token);
          location.href = "conta.html";
          return;
        }
        form.reset();
        if (lr.code === "email_unconfirmed") {
          show("Conta \u201c" + res.account + "\u201d criada! Enviamos um link de confirmação para " + email +
            ". Abra o link para liberar a conta (veja também o spam e a aba Promoções). Depois é só entrar no jogo.", true);
        } else {
          show("Conta criada! Entre em \u201cMinha conta\u201d para ver seus personagens.", true);
        }
      });
    }).then(function () { button.disabled = false; });
  });
  // ---- the weekend event (D-137): a banner with a countdown, the guide and the scoreboard ----
  var GUIDES = { forge_awakens: "guias/evento-forja-desperta.html" };
  function span(sec) {
    sec = Math.max(0, Math.floor(sec));
    var d = Math.floor(sec / 86400), h = Math.floor(sec % 86400 / 3600), m = Math.floor(sec % 3600 / 60);
    return d > 0 ? d + (d === 1 ? " dia " : " dias ") + h + " h" : h > 0 ? h + " h " + String(m).padStart(2, "0") + " min" : Math.max(1, m) + " min";
  }
  function eventBanner(ev) {
    var box = $("#ev-banner");
    if (!box || !ev || !ev.id) return;
    var wikiBase = (cfg.wikiUrl || "wiki/index.html").replace(/index\.html$/, "");
    function paint() {
      var now = Date.now() / 1000;
      var state = now < ev.start ? "Começa em " + span(ev.start - now)
        : now < ev.end ? "Acontecendo agora · termina em " + span(ev.end - now) : "Encerrado · veja os campeões";
      box.textContent = "";
      var t = el("div", "ev-text");
      t.appendChild(el("span", "ev-kicker", "Evento do fim de semana"));
      t.appendChild(el("strong", "", ev.name_pt || ev.name));
      t.appendChild(el("span", "ev-when", state));
      box.appendChild(t);
      var links = el("div", "ev-links");
      var g = el("a", "btn", "Guia do evento");
      g.href = wikiBase + (GUIDES[ev.id] || "guias/index.html");
      var r = el("a", "btn primary", "Placar");
      r.href = "ranking.html#event";
      links.appendChild(g); links.appendChild(r);
      box.appendChild(links);
      box.classList.toggle("live", now >= ev.start && now < ev.end);
      box.hidden = false;
    }
    paint();
    setInterval(paint, 30000);
  }
  // ---- ranking teaser: the top five by level (ranking.html has the rest) ----
  var top = $("#rank-top");
  S.call("GET", "/ranking").then(function (r) {
    if (r.ok) eventBanner(r.event);
    if (!top) return;
    if (!r.ok || !r.level || !r.level.length) { top.hidden = true; return; }
    r.level.slice(0, 5).forEach(function (c) {
      var li = el("li");
      var img = el("img", "px");
      img.src = "img/" + c.vocation + "_walk.gif"; img.alt = ""; img.width = 28; img.height = 28;
      li.appendChild(img);
      li.appendChild(el("b", "", c.rank + "."));
      li.appendChild(document.createTextNode(" " + c.name + " · " + c.level));
      top.appendChild(li);
    });
  });
})();

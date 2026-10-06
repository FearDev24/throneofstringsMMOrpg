// Strings website: downloads, server status, account sign-up (WebApi on the game server).
(function () {
  "use strict";
  var cfg = window.STRINGS_SITE || {};
  var api = (cfg.apiBase || "/api").replace(/\/$/, "");

  // Error codes from AuthService / WebApi, in the site's language.
  var ERRORS = {
    bad_account: "Nome de conta inválido: use de 3 a 20 letras, números ou _.",
    bad_password: "A senha precisa ter de 6 a 64 caracteres.",
    account_taken: "Esse nome de conta já existe. Escolha outro.",
    rate_limited: "Muitas tentativas a partir da sua rede. Tente de novo mais tarde.",
    bad_request: "Não foi possível enviar o cadastro. Recarregue a página e tente de novo.",
    server: "O servidor não conseguiu salvar a conta. Tente de novo em instantes."
  };

  function $(sel) { return document.querySelector(sel); }
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text) e.textContent = text;
    return e;
  }

  // ---- wiki and community links ----
  var wikiBase = (cfg.wikiUrl || "wiki/index.html").replace(/index\.html$/, "");
  document.querySelectorAll("a[data-wiki]").forEach(function (a) {
    a.href = wikiBase + a.getAttribute("href").replace(/^wiki\//, "");
  });
  var links = cfg.links || {};
  document.querySelectorAll("a[data-link]").forEach(function (a) {
    var url = links[a.getAttribute("data-link")];
    if (url) { a.href = url; a.target = "_blank"; a.rel = "noopener"; a.hidden = false; }
  });

  // ---- server address ----
  var addr = $("#server-addr");
  addr.textContent = cfg.serverAddress || "";
  addr.addEventListener("click", function () {
    if (!navigator.clipboard) return;
    navigator.clipboard.writeText(addr.textContent).then(function () {
      addr.classList.add("done");
      setTimeout(function () { addr.classList.remove("done"); }, 1500);
    }, function () {});
  });

  // ---- downloads ----
  var box = $("#downloads");
  (cfg.downloads || []).forEach(function (d) {
    var card = el("div", "dl");
    card.appendChild(el("span", "t", d.label));
    card.appendChild(el("span", "d", d.detail || ""));
    var btn = el("a", "btn primary", "Baixar para " + d.label);
    btn.href = d.file;
    btn.setAttribute("download", "");
    card.appendChild(btn);
    box.appendChild(card);
    // Files hosted next to the site: show "Em breve" until the build is uploaded.
    if (!/^https?:/.test(d.file)) {
      fetch(d.file, { method: "HEAD", cache: "no-store" }).then(function (r) {
        if (!r.ok) unavailable(btn);
      }, function () { unavailable(btn); });
    }
  });
  function unavailable(btn) {
    btn.textContent = "Em breve";
    btn.setAttribute("aria-disabled", "true");
    btn.removeAttribute("href");
  }

  // ---- server status ----
  var status = $("#status");
  function refreshStatus() {
    fetch(api + "/status", { cache: "no-store" }).then(function (r) { return r.json(); }).then(function (s) {
      if (!s.ok) throw new Error("status");
      status.className = "status on";
      status.lastChild.textContent = "Online · " + s.online + (s.online === 1 ? " jogador" : " jogadores");
    }).catch(function () {
      status.className = "status off";
      status.lastChild.textContent = "Servidor offline";
    });
  }
  refreshStatus();
  setInterval(refreshStatus, 30000);

  // ---- sign-up ----
  var form = $("#register");
  var msg = $("#register-msg");
  function show(text, ok) { msg.textContent = text; msg.className = "msg " + (ok ? "ok" : "err"); }
  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var account = form.account.value.trim().toLowerCase();
    var pw = form.password.value;
    if (!/^[a-z0-9_]{3,20}$/.test(account)) return show(ERRORS.bad_account, false);
    if (pw.length < 6 || pw.length > 64) return show(ERRORS.bad_password, false);
    if (pw !== form.password2.value) return show("As senhas não são iguais.", false);
    var button = form.querySelector("button");
    button.disabled = true;
    show("Criando conta…", true);
    fetch(api + "/register", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ account: account, password: pw, website: form.website.value })
    }).then(function (r) { return r.json(); }).then(function (res) {
      if (res.ok) {
        form.reset();
        show("Conta “" + res.account + "” criada! Abra o jogo, digite o servidor e entre com ela.", true);
      } else {
        show(ERRORS[res.code] || res.text || ERRORS.server, false);
      }
    }).catch(function () {
      show("Não foi possível falar com o servidor. Ele pode estar offline; tente mais tarde.", false);
    }).then(function () { button.disabled = false; });
  });
})();

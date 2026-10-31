// "Minha conta": sign in, then the dashboard (account data, characters and Carretéis: buying
// Spools through Mercado Pago, D-106).
(function () {
  "use strict";
  var S = window.Strings;
  var VOC_ART = { warrior: 1, archer: 1, mage: 1, cleric: 1 };   // site/img/<id>_walk.gif

  function $(sel) { return document.querySelector(sel); }
  function el(tag, cls, text) {
    var e = document.createElement(tag);
    if (cls) e.className = cls;
    if (text !== undefined) e.textContent = text;
    return e;
  }
  function msg(id, text, ok) { var m = $(id); m.textContent = text; m.className = "msg " + (ok ? "ok" : "err"); }
  function date(unix) {
    return unix ? new Date(unix * 1000).toLocaleDateString("pt-BR", { day: "2-digit", month: "short", year: "numeric" }) : "";
  }
  function plural(n, one, many) { return n + " " + (n === 1 ? one : many); }
  function ago(unix) {
    if (!unix) return "";
    var d = Math.floor((Date.now() / 1000 - unix) / 86400);
    return d <= 0 ? "hoje" : d === 1 ? "ontem" : "há " + d + " dias";
  }

  function notice(text, ok) {
    var n = $("#notice");
    n.textContent = text;
    n.className = "notice " + (ok ? "ok" : "err");
    n.hidden = false;
  }

  function emailState(email, verified) {
    $("#d-email").textContent = email || "não cadastrado";
    $("#d-email").classList.toggle("muted", !email);
    var st = $("#d-email-state");
    st.hidden = !email;
    st.textContent = verified ? "confirmado" : "não confirmado";
    st.className = "badge " + (verified ? "on" : "warn");
    $("#confirm-box").hidden = !email || verified;
  }

  function showLogin(text) {
    $("#dash").hidden = true;
    $("#login-box").hidden = false;
    $("#nav-account").textContent = "Minha conta";
    if (text) msg("#login-msg", text, false);
  }

  function load() {
    if (!S.getToken()) return showLogin();
    S.call("GET", "/account").then(function (a) {
      if (!a.ok) {
        if (a.code === "auth") S.signOut();
        return showLogin(S.errorText(a));
      }
      render(a);
    });
  }

  // ---- Carretéis (Spools): packs, buying through Mercado Pago, the purchase list ----
  var packs = null;
  var STATUS = {
    pending: ["aguardando pagamento", "warn"], holding: ["liberando", "warn"], paid: ["pago", "on"], rejected: ["recusado", "bad"],
    expired: ["expirado", "off"], failed: ["não iniciado", "off"], refunded: ["devolvido", "off"], charged_back: ["contestado", "bad"]
  };
  function brl(v) { return Number(v).toLocaleString("pt-BR", { style: "currency", currency: "BRL" }); }
  function num(v) { return Number(v).toLocaleString("pt-BR"); }

  var canBuy = false;
  var rulesVersion = 1;
  function renderSpools(a) {
    canBuy = !!a.buy_enabled && !a.buy_locked;
    rulesVersion = a.rules_version || 1;
    $("#buy-locked").hidden = !a.buy_locked;
    var rw = $("#refund-warn");
    rw.hidden = !(a.refunds > 0 && !a.buy_locked);
    rw.textContent = a.refunds === 1
      ? "Esta conta tem 1 reembolso registrado. Com mais de 2, a compra de Carretéis é bloqueada e a conta pode ser bloqueada."
      : "Esta conta tem " + a.refunds + " reembolsos registrados. Mais um bloqueia a compra de Carretéis, e a conta pode ser bloqueada.";
    $("#buy-agree").disabled = !canBuy;
    $("#d-spools").textContent = num(a.spools || 0);
    var lb = a.launch_bonus || {};
    var mine = $("#lb-mine");
    mine.hidden = !(lb.bought > 0);
    mine.textContent = lb.given
      ? "Seu bônus de lançamento já foi entregue: +" + num(lb.bonus) + " Carretéis."
      : "Você já comprou " + num(lb.bought) + " Carretéis no beta: seu bônus no lançamento será de +" + num(lb.bonus) + " Carretéis.";
    $("#d-spools-word").textContent = a.spools === 1 ? "Carretel" : "Carretéis";
    $("#buy-off").hidden = !!a.buy_enabled;
    var list = $("#orders");
    list.textContent = "";
    (a.orders || []).forEach(function (o) {
      var li = el("li");
      li.appendChild(el("span", "", o.name + " · " + num(o.spools) + " Carretéis · " + brl(o.amount)));
      var st = STATUS[o.status] || [o.status, "off"];
      li.appendChild(el("span", "badge " + st[1], st[0]));
      li.appendChild(el("span", "when", date(o.paid_at || o.created)));
      list.appendChild(li);
    });
    $("#orders-box").hidden = !(a.orders || []).length;
    if (packs) return drawPacks();
    S.call("GET", "/spools/packs").then(function (r) {
      packs = r.ok ? r.packs : [];
      drawPacks();
    });
  }

  // "Comprar" works only after the buyer ticks "Li e concordo com as regras da compra".
  function syncButtons() {
    var ok = canBuy && $("#buy-agree").checked;
    document.querySelectorAll(".pack .btn").forEach(function (x) { x.disabled = !ok; });
  }
  $("#buy-agree").addEventListener("change", syncButtons);

  function drawPacks() {
    var box = $("#packs");
    box.textContent = "";
    packs.forEach(function (p, i) {
      var card = el("article", "pack" + (i === packs.length - 1 ? " best" : ""));
      if (p.bonus) card.appendChild(el("span", "bonus", "+" + p.bonus + "%"));
      var art = el("div", "pack-art");
      for (var k = 0; k <= i; k++) {
        var img = el("img", "px");
        img.src = "img/spool.png";
        img.alt = "";
        art.appendChild(img);
      }
      card.appendChild(art);
      card.appendChild(el("span", "n", p.name));
      var q = el("span", "q", num(p.spools));
      q.appendChild(el("small", "", "Carretéis"));
      card.appendChild(q);
      card.appendChild(el("span", "p", brl(p.price)));
      card.appendChild(el("span", "lb", "+" + num(Math.floor(p.spools * 0.5)) + " no lançamento"));
      var b = el("button", "btn primary", "Comprar");
      b.type = "button";
      b.setAttribute("aria-label", "Comprar " + p.name + ": " + num(p.spools) + " Carretéis por " + brl(p.price));
      b.addEventListener("click", function () { buy(p); });
      card.appendChild(b);
      box.appendChild(card);
    });
    syncButtons();
  }

  // Only Mercado Pago's own pages (or this page, on a test server) are followed.
  function safeCheckout(url) {
    if (/^conta\.html\?/.test(url)) return true;
    try {
      var u = new URL(url);
      return u.protocol === "https:" && /(^|\.)mercadopago\.com(\.br)?$/.test(u.hostname);
    } catch (e) { return false; }
  }

  function buy(p) {
    document.querySelectorAll(".pack .btn").forEach(function (x) { x.disabled = true; });
    msg("#buy-msg", "Abrindo o pagamento de " + p.name + " (" + brl(p.price) + ")…", true);
    S.call("POST", "/spools/checkout", { pack: p.id, rules: rulesVersion }).then(function (r) {
      if (!r.ok || !safeCheckout(r.url)) {
        syncButtons();
        if (r.code === "auth") { S.signOut(); return showLogin(S.errorText(r)); }
        return msg("#buy-msg", r.ok ? "Não foi possível abrir o pagamento. Tente de novo em instantes." : S.errorText(r), false);
      }
      location.href = r.url;
    });
  }

  // Back from Mercado Pago (conta.html?compra=ORDER): ask the server until the order is settled.
  // The server reads the payment from Mercado Pago itself; this page only shows the result.
  var watching = "";
  var jumped = false;
  function watchOrder(id, test) {
    watching = id;
    var tries = 0;
    var box = $("#buy-status");
    function show(text, ok) {
      box.textContent = text;
      box.className = "notice " + (ok ? "ok" : "err");
      box.hidden = false;
    }
    show("Conferindo seu pagamento com o Mercado Pago…", true);
    function tick() {
      S.call("GET", "/spools/order?id=" + encodeURIComponent(id)).then(function (r) {
        if (watching !== id) return;
        if (!r.ok) { watching = ""; return show(S.errorText(r), false); }
        var o = r.order;
        if (o.status !== "pending") history.replaceState(null, "", location.pathname + "#carreteis");
        $("#test-pay").hidden = !(test && o.status === "pending");
        if (o.status === "paid") {
          watching = "";
          load();
          return show("Pagamento aprovado! +" + num(o.spools) + " Carretéis na sua conta. Obrigado por apoiar o Strings!", true);
        }
        if (o.status === "holding") {
          watching = "";
          load();
          var at = new Date(o.release_at * 1000).toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit" });
          return show("Pagamento aprovado! Por segurança, na primeira compra com cartão os " + num(o.spools) +
            " Carretéis entram às " + at + ". Não precisa fazer nada: eles chegam sozinhos, mesmo com o jogo aberto.", true);
        }
        if (o.status === "rejected" || o.status === "failed" || o.status === "expired") {
          watching = "";
          load();
          return show("O pagamento de " + o.name + " não foi aprovado. Nada foi cobrado por esta compra; você pode tentar de novo.", false);
        }
        tries += 1;
        if (tries > 40) {
          watching = "";
          load();
          return show("Seu pagamento ainda está em análise. Quando o Mercado Pago aprovar, os Carretéis entram sozinhos na conta: pode fechar esta página.", true);
        }
        setTimeout(tick, tries < 10 ? 3000 : 6000);
      });
    }
    tick();
    function approve(card) {
      S.call("POST", "/payments/fake/approve", { order: id, card: card }).then(function (r) {
        if (!r.ok) show(S.errorText(r), false);
      });
    }
    $("#test-approve").onclick = function () { approve(false); };
    $("#test-approve-card").onclick = function () { approve(true); };
  }

  function render(a) {
    $("#login-box").hidden = true;
    $("#dash").hidden = false;
    $("#nav-account").textContent = a.account;
    $("#d-account").textContent = a.account;
    $("#d-account2").textContent = a.account;
    emailState(a.email, a.email_verified);
    $("#d-days").textContent = a.days === 0 ? "hoje" : plural(a.days, "dia", "dias");
    $("#d-created").textContent = "desde " + date(a.created_at);
    $("#d-count").textContent = a.characters.length;
    $("#d-slots").textContent = "de " + a.max_characters + " vagas";
    var best = null;
    a.characters.forEach(function (c) { if (!best || c.level > best.level) best = c; });
    $("#d-best").textContent = best ? best.level : "–";
    $("#d-best-name").textContent = best ? best.name : "nenhum personagem";
    renderSpools(a);
    if (location.hash === "#carreteis" && !jumped) {     // the game's "Buy Spools" button lands here
      jumped = true;
      setTimeout(function () { $("#carreteis").scrollIntoView(); }, 50);
    }

    var box = $("#d-chars");
    box.textContent = "";
    if (!a.characters.length) {
      var empty = el("div", "empty");
      empty.appendChild(el("p", "", "Você ainda não tem personagens."));
      empty.appendChild(el("p", "small muted", "Abra o jogo, entre com esta conta e crie o primeiro: escolha entre Warrior, Archer, Mage e Cleric."));
      box.appendChild(empty);
      return;
    }
    a.characters.forEach(function (c) {
      var card = el("article", "char");
      var art = el("div", "char-art");
      if (VOC_ART[c.vocation]) {
        var img = el("img", "px");
        img.src = "img/" + c.vocation + "_walk.gif";
        img.alt = "";
        img.width = 64; img.height = 64;
        art.appendChild(img);
      }
      card.appendChild(art);
      var body = el("div", "char-body");
      var name = el("h3", "", c.name);
      if (c.online) name.appendChild(el("span", "badge on", "online"));
      body.appendChild(name);
      var line = el("p", "char-line");
      line.appendChild(el("span", "lvl", "Nível " + c.level));
      line.appendChild(document.createTextNode(" · "));
      var voc = el("a", "", c.vocation_name);
      voc.href = (S.cfg.wikiUrl || "wiki/index.html").replace(/index\.html$/, "") + "vocacoes/" + c.vocation + ".html";
      line.appendChild(voc);
      body.appendChild(line);
      var meta = el("p", "small muted");
      meta.textContent = "Em " + c.map_name + (c.online ? "" : (c.last_logout_at ? " · visto " + ago(c.last_logout_at) : "")) +
        (c.created_at ? " · criado em " + date(c.created_at) : "");
      body.appendChild(meta);
      card.appendChild(body);
      box.appendChild(card);
    });
  }

  // ---- sign in ----
  var login = $("#login");
  login.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var account = login.account.value.trim().toLowerCase();
    if (!account || !login.password.value) return msg("#login-msg", "Digite a conta e a senha.", false);
    var b = login.querySelector("button");
    b.disabled = true;
    msg("#login-msg", "Entrando…", true);
    S.call("POST", "/login", { account: account, password: login.password.value }).then(function (r) {
      b.disabled = false;
      if (!r.ok) {
        if (r.code === "email_unconfirmed") {
          return msg("#login-msg", "Sua conta ainda não foi liberada: confirme o e-mail pelo link que enviamos para " + r.email +
            (r.resent ? ". Acabamos de enviar um link novo" : "") + ". Veja também o spam.", false);
        }
        return msg("#login-msg", S.errorText(r), false);
      }
      S.signedIn(r.account, r.token);
      login.reset();
      msg("#login-msg", "", true);
      load();
      if (q.get("compra")) watchOrder(q.get("compra"), q.get("teste") === "1");
    });
  });

  // ---- sign out ----
  $("#logout").addEventListener("click", function () {
    S.call("POST", "/logout").then(function () {
      S.signOut();
      showLogin();
    });
  });

  // ---- change e-mail ----
  var ef = $("#email-form");
  $("#email-edit").addEventListener("click", function () {
    ef.hidden = false;
    ef.email.focus();
  });
  $("#email-cancel").addEventListener("click", function () { ef.hidden = true; ef.reset(); });
  ef.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var email = ef.email.value.trim();
    if (!/^[^@\s]+@[^@\s.]+(\.[^@\s.]+)+$/.test(email)) return msg("#email-msg", "Digite um e-mail válido.", false);
    if (!ef.password.value) return msg("#email-msg", "Digite sua senha atual.", false);
    S.call("POST", "/account/email", { email: email, password: ef.password.value }).then(function (r) {
      if (!r.ok) return msg("#email-msg", S.errorText(r), false);
      emailState(r.email, r.email_verified);
      ef.hidden = true;
      ef.reset();
      msg("#email-msg", r.email_verified ? "E-mail mantido." : "E-mail atualizado. Enviamos um link de confirmação para " + r.email + ".", true);
    });
  });

  // ---- resend the confirmation e-mail ----
  $("#email-resend").addEventListener("click", function () {
    var b = $("#email-resend");
    b.disabled = true;
    S.call("POST", "/account/email/resend").then(function (r) {
      b.disabled = false;
      msg("#email-msg", r.ok ? "Enviamos um novo link de confirmação. Veja também a caixa de spam." : S.errorText(r), r.ok);
    });
  });

  // ---- confirmation link from the e-mail: conta.html?conta=...&confirmar=... ----
  var q = new URLSearchParams(location.search);
  if (q.get("confirmar")) {
    S.call("POST", "/email/confirm", { account: q.get("conta") || "", token: q.get("confirmar") }).then(function (r) {
      notice(r.ok ? "E-mail " + r.email + " confirmado! Sua conta está liberada: entre aqui no site ou direto no jogo." : S.errorText(r), r.ok);
      load();
    });
    history.replaceState(null, "", location.pathname);   // the secret should not stay in the address bar
  } else {
    load();
    if (q.get("compra") && S.getToken()) watchOrder(q.get("compra"), q.get("teste") === "1");
  }
})();

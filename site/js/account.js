// "Minha conta": sign in, then the dashboard (account data and characters).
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
  }
})();

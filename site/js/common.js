// Shared by every page: settings, API calls, the site sign-in token, wiki links, server status.
(function () {
  "use strict";
  var cfg = window.STRINGS_SITE || {};
  var api = (cfg.apiBase || "/api").replace(/\/$/, "");
  var TOKEN_KEY = "strings.token";

  // Error codes from AuthService / WebApi, in the site's language.
  var ERRORS = {
    bad_account: "Nome de conta inválido: use de 3 a 20 letras, números ou _.",
    bad_password: "Senha fraca: use 8 a 64 caracteres misturando letras com números ou símbolos, sem repetir um só caractere e sem o nome da conta.",
    bad_email: "Digite um e-mail válido.",
    account_taken: "Esse nome de conta já existe. Escolha outro.",
    bad_login: "Conta ou senha incorretas.",
    locked: "Muitas tentativas erradas. Espere um pouco e tente de novo.",
    rate_limited: "Muitas tentativas a partir da sua rede. Tente de novo mais tarde.",
    auth: "Sua sessão expirou. Entre de novo.",
    bad_token: "Este link é inválido ou já expirou. Para receber outro, entre com sua conta e senha.",
    email_unconfirmed: "Sua conta ainda não foi liberada: confirme o e-mail pelo link que enviamos.",
    already_confirmed: "Este e-mail já está confirmado.",
    wait: "Espere um pouco antes de pedir outro e-mail.",
    bad_password_check: "Senha atual incorreta.",
    bad_request: "Não foi possível enviar. Recarregue a página e tente de novo.",
    server: "O servidor não conseguiu salvar. Tente de novo em instantes.",
    payments_off: "A compra de Carretéis está fechada no momento. Volte mais tarde.",
    payments_down: "O Mercado Pago não respondeu. Tente de novo em alguns minutos.",
    bad_pack: "Esse pacote não existe mais. Recarregue a página.",
    bad_order: "Não encontramos essa compra na sua conta.",
    buy_locked: "A compra de Carretéis está bloqueada nesta conta por causa de reembolsos. Fale com a equipe no Discord.",
    rules: "Leia e marque \"Li e concordo com as regras da compra\" antes de comprar.",
    too_many_orders: "Você tem compras abertas sem pagamento. Pague uma delas ou espere elas expirarem (3 dias)."
  };
  var OFFLINE = "Não foi possível falar com o servidor. Ele pode estar offline; tente mais tarde.";

  // localStorage can throw (private mode, blocked storage): the site still works, it just
  // forgets the sign-in when the page closes.
  var memToken = "";
  function getToken() {
    try { return localStorage.getItem(TOKEN_KEY) || memToken; } catch (e) { return memToken; }
  }
  function setToken(t) {
    memToken = t || "";
    try { if (t) localStorage.setItem(TOKEN_KEY, t); else localStorage.removeItem(TOKEN_KEY); } catch (e) {}
  }

  // fetch wrapper: resolves to the JSON body ({ok: ...}); network failures become {ok:false, offline:true}.
  function call(method, path, body) {
    var headers = {};
    if (body !== undefined) headers["Content-Type"] = "application/json";
    var t = getToken();
    if (t) headers["Authorization"] = "Bearer " + t;
    return fetch(api + path, {
      method: method, headers: headers, cache: "no-store",
      body: body === undefined ? undefined : JSON.stringify(body)
    }).then(function (r) { return r.json(); }).catch(function () {
      return { ok: false, offline: true };
    });
  }
  function errorText(res) {
    if (res.offline) return OFFLINE;
    if (res.code === "wait" && res.retry_in) return "Acabamos de enviar um e-mail. Espere " + res.retry_in + " segundos para pedir outro.";
    return ERRORS[res.code] || res.text || ERRORS.server;
  }

  // Wiki links: data-wiki hrefs are written as "wiki/..." and follow cfg.wikiUrl.
  var wikiBase = (cfg.wikiUrl || "wiki/index.html").replace(/index\.html$/, "");
  document.querySelectorAll("a[data-wiki]").forEach(function (a) {
    a.href = wikiBase + a.getAttribute("href").replace(/^wiki\//, "");
  });

  // Server status pill in the header.
  var status = document.getElementById("status");
  function refreshStatus() {
    if (!status) return;
    call("GET", "/status").then(function (s) {
      status.className = "status " + (s.ok ? "on" : "off");
      status.lastChild.textContent = s.ok
        ? "Online · " + s.online + (s.online === 1 ? " jogador" : " jogadores")
        : "Servidor offline";
    });
  }
  refreshStatus();
  setInterval(refreshStatus, 30000);

  // Header "Minha conta" link shows the account name when signed in.
  var accLink = document.getElementById("nav-account");
  try {
    var who = localStorage.getItem("strings.account");
    if (accLink && who && getToken()) accLink.textContent = who;
  } catch (e) {}

  window.Strings = {
    cfg: cfg, call: call, errorText: errorText, getToken: getToken,
    signedIn: function (account, token) {
      setToken(token);
      try { localStorage.setItem("strings.account", account); } catch (e) {}
    },
    signOut: function () {
      setToken("");
      try { localStorage.removeItem("strings.account"); } catch (e) {}
    }
  };
})();

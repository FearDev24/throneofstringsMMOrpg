// "Esqueci minha senha": ask for a reset link, then choose a new password from that link.
(function () {
  "use strict";
  var S = window.Strings;
  function $(sel) { return document.querySelector(sel); }
  function msg(id, text, ok) { var m = $(id); m.textContent = text; m.className = "msg " + (ok ? "ok" : "err"); }

  var q = new URLSearchParams(location.search);
  var account = q.get("conta") || "";
  var token = q.get("token") || "";

  if (!token) {
    $("#ask").hidden = false;
    var ask = $("#ask-form");
    ask.addEventListener("submit", function (ev) {
      ev.preventDefault();
      var acc = ask.account.value.trim().toLowerCase();
      if (!acc) return msg("#ask-msg", "Digite o nome da conta.", false);
      var b = ask.querySelector("button");
      b.disabled = true;
      S.call("POST", "/password/forgot", { account: acc }).then(function (r) {
        b.disabled = false;
        // The server answers the same for every account, so the page does too.
        msg("#ask-msg", r.ok
          ? "Pronto! Se a conta “" + acc + "” tiver um e-mail confirmado, o link chega em alguns minutos. Veja também a caixa de spam. O link vale por 1 hora."
          : S.errorText(r), r.ok);
      });
    });
    return;
  }

  // Keep the secret out of the address bar and the history once it is read.
  history.replaceState(null, "", location.pathname);
  $("#reset").hidden = false;
  $("#reset-account").textContent = account;
  var form = $("#reset-form");
  form.addEventListener("submit", function (ev) {
    ev.preventDefault();
    var pw = form.password.value;
    if (pw.length < 6 || pw.length > 64) return msg("#reset-msg", "A senha precisa ter de 6 a 64 caracteres.", false);
    if (pw !== form.password2.value) return msg("#reset-msg", "As senhas não são iguais.", false);
    var b = form.querySelector("button");
    b.disabled = true;
    S.call("POST", "/password/reset", { account: account, token: token, password: pw }).then(function (r) {
      if (!r.ok) {
        b.disabled = false;
        return msg("#reset-msg", S.errorText(r), false);
      }
      S.signOut();
      form.reset();
      form.querySelectorAll("input").forEach(function (i) { i.disabled = true; });
      var m = $("#reset-msg");
      m.className = "msg ok";
      m.textContent = "Senha alterada! Use a nova senha no jogo e no site. ";
      var a = document.createElement("a");
      a.href = "conta.html";
      a.textContent = "Entrar em Minha conta";
      m.appendChild(a);
    });
  });
})();

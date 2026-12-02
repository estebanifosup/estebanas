#!/usr/bin/env python3
"""nas-web : interface web minimale au-dessus de nas-users.

Toute la logique est dans /usr/local/sbin/nas-users. Cette application ne fait
qu'appeler ses commandes (via sudo, avec une liste d'arguments, jamais de shell)
et afficher le résultat.
"""
import hmac
import json
import os
import re
import secrets
import subprocess
import time

from flask import Flask, abort, flash, redirect, render_template, request, session, url_for
from jinja2 import DictLoader
from waitress import serve
from werkzeug.security import check_password_hash

NAS_USERS = ["sudo", "-n", "/usr/local/sbin/nas-users"]
NAME_RE = re.compile(r"^[a-z][a-z0-9_-]{2,31}$")
ADMIN = os.environ.get("NAS_ADMIN", "admin")

with open("/etc/nas/web.secret", encoding="utf-8") as f:
    SECRET = f.read().strip()
with open("/etc/nas/web.auth", encoding="utf-8") as f:
    PW_HASH = f.read().strip()

app = Flask(__name__)
app.secret_key = SECRET
app.config.update(
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Strict",
    PERMANENT_SESSION_LIFETIME=1800,
)


def same(a, b):
    """Comparaison à temps constant."""
    return hmac.compare_digest((a or "").encode(), (b or "").encode())


def nas_users(*args, password=None):
    """Exécute nas-users ; renvoie (succès, message)."""
    try:
        r = subprocess.run(
            NAS_USERS + list(args),
            input=(password + "\n") if password is not None else "",
            capture_output=True, text=True, timeout=60, check=False,
        )
    except subprocess.TimeoutExpired:
        return False, "Délai dépassé."
    out = (r.stdout if r.returncode == 0 else r.stderr).strip()
    return r.returncode == 0, out or ("OK" if r.returncode == 0 else "Échec de nas-users.")


def check_name(name):
    if not NAME_RE.fullmatch(name or ""):
        abort(400)
    return name


def csrf_token():
    if "csrf" not in session:
        session["csrf"] = secrets.token_hex(16)
    return session["csrf"]


app.jinja_env.globals["csrf_token"] = csrf_token


@app.before_request
def protect():
    if request.method == "POST" and not same(request.form.get("csrf"), session.get("csrf")):
        abort(400)
    if request.endpoint != "login" and not session.get("auth"):
        return redirect(url_for("login"))
    return None


def apply_access(name):
    """Traduit le formulaire (data + projets) en commandes grant/revoke."""
    data = request.form.get("data", "none")
    if data not in ("none", "data-ro", "data-rw"):
        abort(400)
    steps = [("revoke", "data-rw"), ("revoke", "data-ro")] if data == "none" else [("grant", data)]
    steps.append(("grant" if request.form.get("projets") else "revoke", "projets"))
    return [out for ok, out in (nas_users(cmd, name, acc) for cmd, acc in steps) if not ok]


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        if same(request.form.get("user"), ADMIN) and check_password_hash(PW_HASH, request.form.get("password", "")):
            session.clear()
            session["auth"] = True
            session.permanent = True
            return redirect(url_for("index"))
        time.sleep(2)
        flash("Identifiants incorrects.", "err")
    return render_template("login.html", admin=ADMIN)


@app.post("/logout")
def logout():
    session.clear()
    return redirect(url_for("login"))


@app.get("/")
def index():
    ok, out = nas_users("list", "--json")
    users = []
    if ok:
        users = json.loads(out)
    else:
        flash(out, "err")
    return render_template("index.html", users=users)


@app.post("/users")
def add_user():
    name = check_name(request.form.get("name"))
    ok, out = nas_users("add", name, password=request.form.get("password", ""))
    errors = apply_access(name) if ok else []
    flash(out, "ok" if ok else "err")
    for e in errors:
        flash(e, "err")
    return redirect(url_for("index"))


@app.post("/users/<name>/access")
def set_access(name):
    check_name(name)
    errors = apply_access(name)
    for e in errors:
        flash(e, "err")
    if not errors:
        flash(f"Accès de {name} mis à jour (effectif à sa prochaine connexion).", "ok")
    return redirect(url_for("index"))


@app.post("/users/<name>/password")
def set_password(name):
    check_name(name)
    ok, out = nas_users("passwd", name, password=request.form.get("password", ""))
    flash(out, "ok" if ok else "err")
    return redirect(url_for("index"))


@app.post("/users/<name>/delete")
def delete_user(name):
    check_name(name)
    ok, out = nas_users("del", name)
    flash(out, "ok" if ok else "err")
    return redirect(url_for("index"))


TEMPLATES = {
    "base.html": """<!doctype html>
<html lang="fr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>NAS – utilisateurs</title>
<style>
:root{--bg:#f5f6f8;--fg:#1c2230;--card:#fff;--line:#d8dce3;--accent:#2f6fde;--err:#c62828;--ok:#2e7d32;color-scheme:light}
@media (prefers-color-scheme:dark){:root{--bg:#14171d;--fg:#e5e7eb;--card:#1d2129;--line:#343b47;--accent:#6c9cff;--err:#ef6b6b;--ok:#6cc06f;color-scheme:dark}}
*{box-sizing:border-box}
body{margin:0;font:15px/1.5 system-ui,-apple-system,"Segoe UI",sans-serif;background:var(--bg);color:var(--fg)}
main{max-width:980px;margin:2rem auto;padding:0 1rem}
header{display:flex;justify-content:space-between;align-items:center;gap:1rem}
h1{font-size:1.4rem;margin:0} h2{font-size:1.05rem;margin:0 0 .8rem}
.card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:1rem 1.2rem;margin:1rem 0}
.scroll{overflow-x:auto}
table{width:100%;border-collapse:collapse}
th,td{padding:.55rem .4rem;border-bottom:1px solid var(--line);text-align:left;vertical-align:middle}
th{font-size:.85rem;opacity:.75;font-weight:600}
input,select,button{font:inherit;padding:.35rem .55rem;border:1px solid var(--line);border-radius:6px;background:var(--card);color:var(--fg)}
button{cursor:pointer} .primary{background:var(--accent);border-color:var(--accent);color:#fff} .danger{color:var(--err)}
form.inline{display:flex;gap:.4rem;align-items:center;flex-wrap:wrap;margin:0}
.flash{padding:.6rem 1rem;border-radius:8px;margin:.5rem 0;border:1px solid}
.flash.ok{border-color:var(--ok);color:var(--ok)} .flash.err{border-color:var(--err);color:var(--err)}
.muted{opacity:.7;font-size:.9rem}
</style></head><body><main>
{% with msgs = get_flashed_messages(with_categories=true) %}{% for cat, m in msgs %}
<div class="flash {{ cat }}">{{ m }}</div>{% endfor %}{% endwith %}
{% block body %}{% endblock %}
</main></body></html>""",

    "login.html": """{% extends "base.html" %}{% block body %}
<div class="card" style="max-width:360px;margin:4rem auto">
  <h2>Administration du NAS</h2>
  <form method="post" class="inline" style="flex-direction:column;align-items:stretch">
    <input type="hidden" name="csrf" value="{{ csrf_token() }}">
    <input name="user" value="{{ admin }}" autocomplete="username" required>
    <input name="password" type="password" placeholder="Mot de passe" autocomplete="current-password" required>
    <button class="primary">Se connecter</button>
  </form>
</div>{% endblock %}""",

    "index.html": """{% extends "base.html" %}{% block body %}
<header>
  <h1>Utilisateurs du NAS</h1>
  <form method="post" action="{{ url_for('logout') }}"><input type="hidden" name="csrf" value="{{ csrf_token() }}"><button>Déconnexion</button></form>
</header>

<div class="card scroll">
  <h2>Utilisateurs et accès</h2>
  {% if users %}
  <table>
    <tr><th>Utilisateur</th><th>Accès</th><th>Mot de passe</th><th></th></tr>
    {% for u in users %}
    <tr>
      <td><strong>{{ u.name }}</strong></td>
      <td>
        <form method="post" action="{{ url_for('set_access', name=u.name) }}" class="inline">
          <input type="hidden" name="csrf" value="{{ csrf_token() }}">
          <select name="data">
            <option value="none" {% if 'data-rw' not in u.access and 'data-ro' not in u.access %}selected{% endif %}>Data : aucun</option>
            <option value="data-ro" {% if 'data-ro' in u.access %}selected{% endif %}>Data : lecture</option>
            <option value="data-rw" {% if 'data-rw' in u.access %}selected{% endif %}>Data : lecture/écriture</option>
          </select>
          <label><input type="checkbox" name="projets" {% if 'projets' in u.access %}checked{% endif %}> Projets</label>
          <button>Enregistrer</button>
        </form>
      </td>
      <td>
        <form method="post" action="{{ url_for('set_password', name=u.name) }}" class="inline">
          <input type="hidden" name="csrf" value="{{ csrf_token() }}">
          <input name="password" type="password" minlength="8" placeholder="Nouveau" autocomplete="new-password" required>
          <button>Changer</button>
        </form>
      </td>
      <td>
        <form method="post" action="{{ url_for('delete_user', name=u.name) }}" onsubmit="return confirm('Supprimer {{ u.name }} ?')">
          <input type="hidden" name="csrf" value="{{ csrf_token() }}">
          <button class="danger">Supprimer</button>
        </form>
      </td>
    </tr>
    {% endfor %}
  </table>
  {% else %}<p class="muted">Aucun utilisateur.</p>{% endif %}
</div>

<div class="card">
  <h2>Nouvel utilisateur</h2>
  <form method="post" action="{{ url_for('add_user') }}" class="inline">
    <input type="hidden" name="csrf" value="{{ csrf_token() }}">
    <input name="name" placeholder="nom" pattern="[a-z][a-z0-9_\\-]{2,31}" required>
    <input name="password" type="password" minlength="8" placeholder="Mot de passe" autocomplete="new-password" required>
    <select name="data">
      <option value="none">Data : aucun</option>
      <option value="data-ro">Data : lecture</option>
      <option value="data-rw">Data : lecture/écriture</option>
    </select>
    <label><input type="checkbox" name="projets"> Projets</label>
    <button class="primary">Créer</button>
  </form>
  <p class="muted">Le partage Public est accessible à tous (accès invité) et n'a pas besoin de compte.
  Le compte administrateur est géré en ligne de commande uniquement.</p>
</div>{% endblock %}""",
}
app.jinja_loader = DictLoader(TEMPLATES)

if __name__ == "__main__":
    serve(app, host=os.environ.get("ZT_IP", "127.0.0.1"),
          port=int(os.environ.get("WEB_PORT", "8090")), threads=4)

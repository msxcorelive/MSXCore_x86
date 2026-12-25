#!/usr/bin/env python3
"""MSXCore: simple web manager for the MSXMEDIA folder.

Served by waitress on port 80 (systemd service msxweb.service). It can list,
upload, download, rename, delete, create folders and edit text files inside
MSXWEB_ROOT (the MSXMEDIA folder of the active user). It does not allow
escaping that folder (absolute paths, '..' and symbolic links are checked).

Authentication is HTTP basic: on the live image it uses MSXWEB_USER and
MSXWEB_PASSWORD; on an installed system (MSXWEB_PAM=1) it checks the system
account password with PAM (service MSXWEB_PAM_SERVICE, default "msxweb").
"""

import hmac
import os
import shutil
import time
from datetime import datetime
from functools import wraps
from pathlib import Path
from urllib.parse import quote

from flask import Flask, Response, abort, redirect, render_template_string, request, send_file, url_for

ROOT = Path(os.environ.get("MSXWEB_ROOT", "/home/msx/msx-media")).resolve()
WEB_USER = os.environ.get("MSXWEB_USER", "msx")
WEB_PASSWORD = os.environ.get("MSXWEB_PASSWORD", "msxcore")
PAM_MODE = os.environ.get("MSXWEB_PAM", "").strip().lower() in ("1", "true", "yes", "on")
PAM_SERVICE = os.environ.get("MSXWEB_PAM_SERVICE", "msxweb")

TEXT_EXT = {".txt", ".md", ".bas", ".asm", ".c", ".h", ".cfg", ".conf", ".ini",
            ".json", ".xml", ".tcl", ".sh", ".py", ".log", ".csv", ".dtd"}

app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = int(os.environ.get("MSXWEB_MAX_UPLOAD", str(2 * 1024 ** 3)))


def within_root(path: Path) -> bool:
    try:
        path.resolve().relative_to(ROOT)
        return True
    except (ValueError, OSError):
        return False


def safe_path(rel: str) -> Path:
    rel = (rel or "").strip()
    if "\x00" in rel or rel.startswith("/") or rel.startswith("\\"):
        abort(400)
    candidate = (ROOT / rel).resolve()
    if not within_root(candidate):
        abort(403)
    return candidate


def relative(path: Path) -> str:
    try:
        value = path.relative_to(ROOT).as_posix()
    except ValueError:
        abort(403)
    return "" if value == "." else value


def pam_check(username: str, password: str) -> bool:
    try:
        import PAM
    except Exception:
        return False

    def pam_conv(auth, query_list, user_data):
        responses = []
        for query, query_type in query_list:
            if query_type in (PAM.PAM_PROMPT_ECHO_OFF, PAM.PAM_PROMPT_ECHO_ON):
                responses.append((password, 0))
            elif query_type in (PAM.PAM_ERROR_MSG, PAM.PAM_TEXT_INFO):
                responses.append(("", 0))
            else:
                return None
        return responses

    try:
        auth = PAM.pam()
        auth.start(PAM_SERVICE)
        auth.set_item(PAM.PAM_USER, username)
        auth.set_item(PAM.PAM_CONV, pam_conv)
        auth.authenticate()
        auth.acct_mgmt()
        return True
    except Exception:
        return False


def check_auth() -> bool:
    auth = request.authorization
    if not auth or not auth.username or auth.password is None:
        return False
    if not hmac.compare_digest(auth.username, WEB_USER):
        return False
    if PAM_MODE:
        return pam_check(auth.username, auth.password)
    return hmac.compare_digest(auth.password, WEB_PASSWORD)


def requires_auth(view):
    @wraps(view)
    def wrapped(*args, **kwargs):
        if not check_auth():
            return Response("Authentication required\n", 401,
                            {"WWW-Authenticate": 'Basic realm="MSXCore MSXMEDIA"'})
        return view(*args, **kwargs)
    return wrapped


def human_size(size: int) -> str:
    value = float(size)
    for unit in ("B", "KiB", "MiB", "GiB", "TiB"):
        if value < 1024 or unit == "TiB":
            return f"{value:.0f} {unit}" if unit == "B" else f"{value:.1f} {unit}"
        value /= 1024.0
    return f"{size} B"


def file_icon(entry) -> str:
    if entry["is_dir"]:
        return "📁"
    ext = entry["ext"]
    if ext in (".rom", ".mx1", ".mx2", ".ri"):
        return "🎮"
    if ext in (".cas", ".tsx"):
        return "📼"
    if ext in (".dsk", ".dmk", ".fdi"):
        return "💾"
    if ext in (".txt", ".md", ".cfg", ".ini", ".json", ".xml", ".log"):
        return "📝"
    return "📄"


TEMPLATE = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>MSXCore - MSXMEDIA Files</title>
<link rel="icon" type="image/png" href="{{ url_for('favicon') }}">
<style>
:root { color-scheme: dark; }
* { box-sizing: border-box; }
body { margin: 0; font-family: system-ui, -apple-system, "Segoe UI", sans-serif;
       background: #151a24; color: #e7edf7; }
header { background: #1f2a44; border-bottom: 1px solid #30425f; padding: 14px 20px;
         display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; }
header h1 { margin: 0; font-size: 1.15rem; letter-spacing: .2px; }
header h1 img { width: 28px; height: 28px; vertical-align: middle; margin-right: 8px; border-radius: 6px; }
header h1 span { color: #8ec7ff; }
header .meta { color: #a8b8d0; font-size: .85rem; }
main { max-width: 1100px; margin: 0 auto; padding: 18px 16px 50px; }
.crumbs { display: flex; flex-wrap: wrap; gap: 6px; align-items: center; margin-bottom: 14px; font-size: .95rem; }
.crumbs a { color: #8ec7ff; text-decoration: none; }
.crumbs a:hover { text-decoration: underline; }
.crumbs .sep { color: #6d7c92; }
.panel { background: #1b2333; border: 1px solid #2c3b54; border-radius: 10px; padding: 14px; margin-bottom: 14px; }
.toolbar { display: flex; gap: 10px; flex-wrap: wrap; align-items: center; }
.toolbar form { margin: 0; }
.toolbar input[type=file] { color: #d8e4f5; max-width: 280px; }
button, .btn { font: inherit; font-size: .9rem; border: 1px solid #3c5680; background: #24395c;
               color: #eaf2ff; border-radius: 6px; padding: 7px 11px; cursor: pointer; text-decoration: none;
               display: inline-flex; align-items: center; gap: 6px; }
button:hover, .btn:hover { background: #2f4c7c; }
button.danger { border-color: #7b3340; background: #4a202a; }
button.danger:hover { background: #6b2a37; }
button.small { padding: 4px 8px; font-size: .8rem; }
table { width: 100%; border-collapse: collapse; }
th, td { text-align: left; padding: 9px 8px; border-bottom: 1px solid #27344a; vertical-align: middle; }
th { color: #9fb1ca; font-size: .78rem; text-transform: uppercase; letter-spacing: .5px; font-weight: 600; }
tr:hover td { background: #1d283b; }
td.name a { color: #eaf2ff; text-decoration: none; font-weight: 600; }
td.name a:hover { color: #8ec7ff; }
td.name .icon { display: inline-block; width: 1.5em; }
td.size, td.date { color: #a8b8d0; font-size: .86rem; white-space: nowrap; }
td.actions { white-space: nowrap; text-align: right; }
td.actions form { display: inline; }
.empty { color: #a8b8d0; text-align: center; padding: 28px 10px; }
.error { background: #4a202a; border-color: #7b3340; color: #ffd9df; }
.ok { background: #1c3b2f; border-color: #2f6b54; color: #d7ffe9; }
textarea { width: 100%; min-height: 55vh; background: #101621; color: #e7edf7; border: 1px solid #33455f;
           border-radius: 8px; padding: 12px; font-family: ui-monospace, Consolas, monospace; font-size: .92rem; }
input[type=text] { background: #101621; color: #e7edf7; border: 1px solid #33455f; border-radius: 6px; padding: 7px 9px; font: inherit; }
.hint { color: #a8b8d0; font-size: .85rem; margin-top: 8px; }
@media (max-width: 720px) {
  th.date, td.date { display: none; }
  td.actions { white-space: normal; }
  .toolbar input[type=file] { max-width: 100%; }
}
</style>
</head>
<body>
<header>
  <h1><img src="{{ url_for('favicon') }}" alt="">MSXCore · MSXMEDIA Files</h1>
  <div class="meta">Local web server · <strong>MSXMEDIA</strong></div>
</header>
<main>
{% if error %}<div class="panel error">{{ error }}</div>{% endif %}
{% if message %}<div class="panel ok">{{ message }}</div>{% endif %}
{% if mode == 'list' %}
  <div class="crumbs">
    <a href="{{ url_for('index') }}">MSXMEDIA</a>
    {% for c in crumbs %}<span class="sep">/</span><a href="{{ url_for('index', path=c.path) }}">{{ c.name }}</a>{% endfor %}
  </div>
  <div class="panel toolbar">
    <form action="{{ url_for('upload') }}" method="post" enctype="multipart/form-data">
      <input type="hidden" name="path" value="{{ path }}">
      <input type="file" name="files" multiple required>
      <button type="submit">⬆ Upload files</button>
    </form>
    <form action="{{ url_for('mkdir') }}" method="post" onsubmit="return askName(this, 'New folder name:');">
      <input type="hidden" name="path" value="{{ path }}">
      <input type="hidden" name="name">
      <button type="submit">📁 New folder</button>
    </form>
    <span class="meta">Free: {{ usage.free }} of {{ usage.total }}</span>
  </div>
  <div class="panel">
    <table>
      <thead><tr><th>Name</th><th>Size</th><th class="date">Modified</th><th style="text-align:right">Actions</th></tr></thead>
      <tbody>
      {% if path %}
      <tr><td class="name" colspan="4"><span class="icon">⬆</span><a href="{{ url_for('index', path=parent) }}">.. (up)</a></td></tr>
      {% endif %}
      {% for e in entries %}
      <tr>
        <td class="name">
          <span class="icon">{{ e.icon }}</span>
          {% if e.is_dir %}
            <a href="{{ url_for('index', path=e.rel) }}">{{ e.name }}/</a>
          {% else %}
            <a href="{{ url_for('download', path=e.rel) }}">{{ e.name }}</a>
          {% endif %}
        </td>
        <td class="size">{{ e.size }}</td>
        <td class="date">{{ e.date }}</td>
        <td class="actions">
          {% if not e.is_dir %}
            <a class="btn small" href="{{ url_for('download', path=e.rel) }}">Download</a>
            {% if e.editable %}<a class="btn small" href="{{ url_for('edit', path=e.rel) }}">Edit</a>{% endif %}
          {% endif %}
          <button type="button" class="small" onclick='renameItem({{ e.rel|tojson }}, {{ e.name|tojson }})'>Rename</button>
          <button type="button" class="small danger" onclick='deleteItem({{ e.rel|tojson }}, {{ e.name|tojson }}, {{ "true" if e.is_dir else "false" }})'>Delete</button>
        </td>
      </tr>
      {% else %}
      <tr><td colspan="4" class="empty">Folder is empty. Upload files or create a folder.</td></tr>
      {% endfor %}
      </tbody>
    </table>
  </div>
  <form id="rename-form" method="post" action="{{ url_for('rename') }}" style="display:none">
    <input type="hidden" name="path"><input type="hidden" name="name">
  </form>
  <form id="delete-form" method="post" action="{{ url_for('delete') }}" style="display:none">
    <input type="hidden" name="path">
  </form>
  <script>
  function askName(form, msg) {
    var name = prompt(msg);
    if (!name) return false;
    form.querySelector('input[name=name]').value = name;
    return true;
  }
  function renameItem(rel, current) {
    var name = prompt('New name for "' + current + '":', current);
    if (!name || name === current) return;
    var f = document.getElementById('rename-form');
    f.querySelector('input[name=path]').value = rel;
    f.querySelector('input[name=name]').value = name;
    f.submit();
  }
  function deleteItem(rel, name, isDir) {
    var msg = 'Delete ' + (isDir ? 'the folder "' + name + '" and all its contents' : 'the file "' + name + '"') + '?';
    if (!confirm(msg)) return;
    var f = document.getElementById('delete-form');
    f.querySelector('input[name=path]').value = rel;
    f.submit();
  }
  </script>
{% elif mode == 'edit' %}
  <div class="crumbs">
    <a href="{{ url_for('index') }}">MSXMEDIA</a>
    <span class="sep">/</span><a href="{{ url_for('index', path=parent) }}">..</a>
    <span class="sep">/</span><span>{{ name }}</span>
  </div>
  <div class="panel">
    <form method="post" action="{{ url_for('save') }}">
      <input type="hidden" name="path" value="{{ path }}">
      <textarea name="content" spellcheck="false">{{ content }}</textarea>
      <div class="toolbar" style="margin-top:10px">
        <button type="submit">💾 Save</button>
        <a class="btn" href="{{ url_for('index', path=parent) }}">Cancel</a>
      </div>
    </form>
  </div>
{% endif %}
</main>
</body>
</html>
"""


def render_page(**kwargs):
    kwargs.setdefault("error", None)
    kwargs.setdefault("message", None)
    return render_template_string(TEMPLATE, **kwargs)


FAVICON_PATH = Path("/usr/share/icons/hicolor/32x32/apps/msxcore-live.png")


@app.route("/favicon.png")
@app.route("/favicon.ico")
def favicon():
    return send_file(FAVICON_PATH, mimetype="image/png", max_age=86400)


@app.route("/")
@requires_auth
def index():
    rel = (request.args.get("path") or "").strip().replace("\\", "/").strip("/")
    message = request.args.get("message")
    error = request.args.get("error")
    path = safe_path(rel)
    if path.exists() and path.is_file():
        return redirect(url_for("index", path=relative(path.parent)))
    if not path.exists() or not path.is_dir():
        return render_page(mode="list", error="The folder does not exist.", path="", entries=[], crumbs=[],
                           parent="", usage={"free": "?", "total": "?"}, message=None), 404

    entries = []
    try:
        children = list(path.iterdir())
    except OSError:
        children = []
    for child in sorted(children, key=lambda c: (not c.is_dir(), c.name.lower())):
        try:
            resolved = child.resolve()
        except OSError:
            continue
        if not within_root(resolved):
            continue
        try:
            st = resolved.stat()
        except OSError:
            continue
        is_dir = resolved.is_dir()
        ext = child.suffix.lower()
        entries.append({
            "name": child.name,
            "rel": child.relative_to(ROOT).as_posix(),
            "is_dir": is_dir,
            "size": "" if is_dir else human_size(st.st_size),
            "date": datetime.fromtimestamp(st.st_mtime).strftime("%Y-%m-%d %H:%M"),
            "icon": file_icon({"is_dir": is_dir, "ext": ext}),
            "editable": (not is_dir) and ext in TEXT_EXT and st.st_size <= 256 * 1024,
        })

    usage_raw = shutil.disk_usage(str(ROOT if ROOT.exists() else Path("/")))
    usage = {"free": human_size(usage_raw.free), "total": human_size(usage_raw.total)}

    crumbs = []
    acc = []
    for part in relative(path).split("/") if relative(path) else []:
        if not part:
            continue
        acc.append(part)
        crumbs.append({"name": part, "path": "/".join(acc)})

    parent = relative(path.parent) if path != ROOT else ""
    return render_page(mode="list", path=relative(path), entries=entries, crumbs=crumbs,
                       parent=parent, usage=usage, message=message, error=error)


@app.route("/download")
@requires_auth
def download():
    path = safe_path(request.args.get("path", ""))
    if not path.is_file():
        abort(404)
    return send_file(path, as_attachment=True, download_name=path.name, conditional=True)


@app.route("/upload", methods=["POST"])
@requires_auth
def upload():
    rel = (request.form.get("path") or "").strip().strip("/")
    folder = safe_path(rel)
    if not folder.is_dir():
        abort(404)
    saved = 0
    for item in request.files.getlist("files"):
        if not item or not item.filename:
            continue
        name = os.path.basename(item.filename.replace("\\", "/")).strip()
        if not name or name in (".", "..") or "\x00" in name:
            continue
        dest = (folder / name).resolve()
        if not within_root(dest) or dest.is_dir():
            continue
        item.save(dest)
        saved += 1
    return redirect(url_for("index", path=rel, message=f"{saved} file(s) uploaded"))


@app.route("/mkdir", methods=["POST"])
@requires_auth
def mkdir():
    rel = (request.form.get("path") or "").strip().strip("/")
    folder = safe_path(rel)
    name = (request.form.get("name") or "").strip()
    if not name or "/" in name or "\\" in name or name in (".", "..") or "\x00" in name:
        return redirect(url_for("index", path=rel, error="Invalid folder name"))
    if not folder.is_dir():
        abort(404)
    dest = folder / name
    try:
        dest.mkdir()
    except FileExistsError:
        return redirect(url_for("index", path=rel, error="The folder already exists"))
    except OSError as exc:
        return redirect(url_for("index", path=rel, error=f"Could not create: {exc}"))
    return redirect(url_for("index", path=rel, message="Folder created"))


@app.route("/rename", methods=["POST"])
@requires_auth
def rename():
    rel = (request.form.get("path") or "").strip().strip("/")
    target = safe_path(rel)
    if target == ROOT:
        abort(400)
    name = (request.form.get("name") or "").strip()
    if not name or "/" in name or "\\" in name or name in (".", "..") or "\x00" in name:
        return redirect(url_for("index", path=relative(target.parent), error="Invalid name"))
    dest = target.parent / name
    if dest.exists():
        return redirect(url_for("index", path=relative(target.parent), error="A file or folder with that name already exists"))
    try:
        target.rename(dest)
    except OSError as exc:
        return redirect(url_for("index", path=relative(target.parent), error=f"Could not rename: {exc}"))
    return redirect(url_for("index", path=relative(target.parent), message="Renamed"))


@app.route("/delete", methods=["POST"])
@requires_auth
def delete():
    rel = (request.form.get("path") or "").strip().strip("/")
    target = safe_path(rel)
    if target == ROOT:
        abort(400)
    parent = relative(target.parent)
    try:
        if target.is_dir():
            shutil.rmtree(target)
        else:
            target.unlink()
    except OSError as exc:
        return redirect(url_for("index", path=parent, error=f"Could not delete: {exc}"))
    return redirect(url_for("index", path=parent, message="Deleted"))


@app.route("/edit", methods=["GET", "POST"])
@requires_auth
def edit():
    rel = (request.args.get("path") or request.form.get("path") or "").strip().strip("/")
    target = safe_path(rel)
    if not target.is_file():
        abort(404)
    if target.suffix.lower() not in TEXT_EXT:
        return redirect(url_for("index", path=relative(target.parent)))
    if request.method == "POST":
        content = request.form.get("content", "")
        try:
            target.write_text(content, encoding="utf-8", newline="")
        except OSError as exc:
            return render_page(mode="edit", error=f"Could not save: {exc}", path=rel,
                               parent=relative(target.parent), name=target.name, content=content,
                               crumbs=[], entries=[], usage={}, message=None, user="")
        return redirect(url_for("index", path=relative(target.parent), message="File saved"))
    try:
        content = target.read_text(encoding="utf-8", errors="replace")
    except OSError as exc:
        return redirect(url_for("index", path=relative(target.parent), error=f"Could not read: {exc}"))
    return render_page(mode="edit", path=rel, parent=relative(target.parent), name=target.name,
                       content=content, errors=None)


@app.route("/save", methods=["POST"])
@requires_auth
def save():
    rel = (request.form.get("path") or "").strip().strip("/")
    target = safe_path(rel)
    if target.suffix.lower() not in TEXT_EXT:
        abort(400)
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(request.form.get("content", ""), encoding="utf-8", newline="")
    return redirect(url_for("index", path=relative(target.parent), message="File saved"))


if __name__ == "__main__":
    ROOT.mkdir(parents=True, exist_ok=True)
    from waitress import serve
    host = os.environ.get("MSXWEB_HOST", "0.0.0.0")
    port = int(os.environ.get("MSXWEB_PORT", "80"))
    serve(app, host=host, port=port, threads=8)

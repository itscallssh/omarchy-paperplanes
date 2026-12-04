#!/usr/bin/env python3
# A tiny stand-in for the parts of GitHub Paper Planes talks to: the device
# sign-in, /user, gists and their comments (the mailbox). For test/planes.test.sh only.
# Usage: mockgithub.py PORTFILE   (writes the port it listens on)
import json, sys, threading, secrets, re
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import urlparse, parse_qs

CLIENT_ID = "Ov23liYpVGDBTsqfRTVw"
strict = [False]
lock = threading.Lock()
users = set()          # lowercase logins that exist
tokens = {}            # token -> {"user": login, "scopes": "gist"}
gists = {}             # id -> {"owner", "list_for", "files": {name: content}, "public", "raw_url"?}
devices = {}           # device_code -> polls
next_comment = [1000]
next_login = ["alice"]
limit = [False]        # answer every API call with GitHub's rate-limit 403 # who approves the next device sign-in ("!denied", "!expired", "!slow")

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass

    def send(self, code, obj=None, headers=None):
        body = b"" if obj is None else (obj if isinstance(obj, bytes) else json.dumps(obj).encode())
        self.send_response(code)
        for k, v in (headers or {}).items(): self.send_header(k, v)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def base(self): return "http://%s" % self.headers.get("Host")
    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return self.rfile.read(n) if n else b""
    def who(self):
        a = self.headers.get("Authorization", "")
        m = re.match(r"^Bearer (\S+)$", a)
        return tokens.get(m.group(1)) if m else None

    def gist_json(self, gid, g, content=False):
        files = {}
        for name, c in g["files"].items():
            f = {"filename": name, "raw_url": "%s/raw/%s/%s/raw/%s" % (self.base(), g["owner"], gid, name)}
            if content: f["content"] = c; f["truncated"] = False
            files[name] = f
        owner = g.get("detail_owner", g["owner"]) if content else g["owner"]
        return {"id": gid, "public": g["public"], "owner": {"login": owner}, "files": files}

    def do_GET(self):
        u = urlparse(self.path); p = u.path
        if limit[0] and not p.startswith("/_"):
            return self.send(403, {"message": "API rate limit exceeded"}, {"X-RateLimit-Remaining": "0"})
        with lock:
            if p == "/user":
                t = self.who()
                if not t: return self.send(401, {"message": "Bad credentials"})
                return self.send(200, {"login": t["user"]}, {"X-OAuth-Scopes": t["scopes"]})
            if p == "/gists":
                t = self.who()
                if not t: return self.send(401, {"message": "Requires authentication"})
                mine = [self.gist_json(i, g) for i, g in gists.items() if g["owner"].lower() == t["user"].lower()]
                return self.send(200, mine)
            m = re.match(r"^/gists/([0-9a-f]+)/comments$", p)
            if m:
                g = gists.get(m.group(1))
                if not g: return self.send(404, {"message": "Not Found"})
                cs = g.setdefault("comments", [])
                tag = '"%s"' % ",".join(str(c["id"]) for c in cs)
                if self.headers.get("If-None-Match") == tag: return self.send(304, b"", {"ETag": tag})
                return self.send(200, [{"id": c["id"], "user": {"login": c["user"]}, "body": c["body"]} for c in cs], {"ETag": tag})
            m = re.match(r"^/gists/([0-9a-f]+)$", p)
            if m:
                g = gists.get(m.group(1))
                if not g: return self.send(404, {"message": "Not Found"})
                return self.send(200, self.gist_json(m.group(1), g, True))
            m = re.match(r"^/users/([^/]+)/gists$", p)
            if m:
                name = m.group(1).lower()
                if name not in users: return self.send(404, {"message": "Not Found"})
                lst = [self.gist_json(i, g) for i, g in gists.items() if g["public"] and g.get("list_for", g["owner"]).lower() == name]
                return self.send(200, lst)
            m = re.match(r"^/raw/([^/]+)/([0-9a-f]+)/raw/(.+)$", p)
            if m:
                g = gists.get(m.group(2))
                if not g or m.group(3) not in g["files"]: return self.send(404, b"404")
                return self.send(200, g["files"][m.group(3)].encode())
            m = re.match(r"^/_strict/([01])$", p)
            if m:
                # like GitHub may be: only a comment's author can take it away
                strict[0] = m.group(1) == "1"
                return self.send(200, {"strict": strict[0]})
            m = re.match(r"^/_comments/([^/]+)$", p)
            if m:
                n = sum(len(g.get("comments", [])) for g in gists.values() if g["owner"].lower() == m.group(1).lower())
                return self.send(200, {"count": n})
            m = re.match(r"^/_count/([^/]+)$", p)
            if m:
                n = sum(1 for g in gists.values() if g["owner"].lower() == m.group(1).lower() and "paperplanes.json" in g["files"])
                return self.send(200, {"count": n})
        self.send(404, {"message": "Not Found"})

    def do_POST(self):
        p = urlparse(self.path).path; raw = self.body()
        with lock:
            if p == "/login/device/code":
                f = parse_qs(raw.decode())
                if f.get("client_id") != [CLIENT_ID] or f.get("scope") != ["gist"]:
                    return self.send(200, {"error": "unauthorized_client"})
                dc = secrets.token_hex(16)
                devices[dc] = 0
                return self.send(200, {"device_code": dc, "user_code": "WDJB-MJHT", "verification_uri": self.base() + "/login/device", "expires_in": 900, "interval": 0})
            if p == "/login/oauth/access_token":
                f = parse_qs(raw.decode())
                dc = (f.get("device_code") or [""])[0]
                if f.get("client_id") != [CLIENT_ID] or dc not in devices or f.get("grant_type") != ["urn:ietf:params:oauth:grant-type:device_code"]:
                    return self.send(200, {"error": "incorrect_device_code"})
                devices[dc] += 1
                if devices[dc] < 2: return self.send(200, {"error": "authorization_pending"})
                who = next_login[0]
                if who == "!denied": return self.send(200, {"error": "access_denied"})
                if who == "!expired": return self.send(200, {"error": "expired_token"})
                if who == "!noscope":
                    t = "gho_" + secrets.token_hex(18); tokens[t] = {"user": "nobody", "scopes": ""}
                    return self.send(200, {"access_token": t, "token_type": "bearer", "scope": ""})
                t = "gho_" + secrets.token_hex(18)
                tokens[t] = {"user": who, "scopes": "gist"}
                users.add(who.lower())
                return self.send(200, {"access_token": t, "token_type": "bearer", "scope": "gist"})
            m = re.match(r"^/gists/([0-9a-f]+)/comments$", p)
            if m:
                t = self.who(); g = gists.get(m.group(1))
                if not t: return self.send(401, {"message": "Requires authentication"})
                if not g: return self.send(404, {"message": "Not Found"})
                body = json.loads(raw).get("body", "")
                if not body or len(body) > 65536: return self.send(422, {"message": "Validation Failed"})
                cid = next_comment[0]; next_comment[0] += 1
                g.setdefault("comments", []).append({"id": cid, "user": t["user"], "body": body})
                return self.send(201, {"id": cid, "body": body})
            if p == "/gists":
                t = self.who()
                if not t or "gist" not in t["scopes"].split(", "): return self.send(404 if t else 401, {"message": "Not Found"})
                b = json.loads(raw)
                gid = secrets.token_hex(16)
                gists[gid] = {"owner": t["user"], "public": bool(b.get("public")), "files": {k: v["content"] for k, v in b["files"].items()}}
                return self.send(201, self.gist_json(gid, gists[gid], True))
            # test controls
            if p == "/_limit": limit[0] = raw.decode().strip() == "on"; return self.send(200, {})
            if p == "/_next": next_login[0] = raw.decode().strip(); return self.send(200, {})
            if p == "/_user": users.add(raw.decode().strip().lower()); return self.send(200, {})
            if p == "/_token":
                b = json.loads(raw); tokens[b["token"]] = {"user": b["user"], "scopes": b["scopes"]}; users.add(b["user"].lower())
                return self.send(200, {})
            if p == "/_inject":
                b = json.loads(raw); gid = secrets.token_hex(16)
                gists[gid] = {"owner": b["owner"], "list_for": b["list_for"], "public": True, "files": {"paperplanes.json": b["content"]}}
                if b.get("detail_owner"): gists[gid]["detail_owner"] = b["detail_owner"]
                users.add(b["list_for"].lower())
                return self.send(200, {"id": gid})
        self.send(404, {"message": "Not Found"})

    def do_PATCH(self):
        m = re.match(r"^/gists/([0-9a-f]+)$", urlparse(self.path).path); raw = self.body()
        with lock:
            t = self.who(); g = gists.get(m.group(1)) if m else None
            if not t: return self.send(401, {"message": "Requires authentication"})
            if not g or g["owner"].lower() != t["user"].lower() or "gist" not in t["scopes"].split(", "): return self.send(404, {"message": "Not Found"})
            b = json.loads(raw)
            for k, v in b.get("files", {}).items(): g["files"][k] = v["content"]
            return self.send(200, self.gist_json(m.group(1), g, True))

    def do_DELETE(self):
        path = urlparse(self.path).path
        mc = re.match(r"^/gists/([0-9a-f]+)/comments/([0-9]+)$", path)
        if mc:
            with lock:
                t = self.who(); g = gists.get(mc.group(1))
                if not t: return self.send(401, {"message": "Requires authentication"})
                cs = (g or {}).get("comments", [])
                c = next((c for c in cs if c["id"] == int(mc.group(2))), None)
                if not g or not c: return self.send(404, {"message": "Not Found"})
                if t["user"].lower() not in (g["owner"].lower(), c["user"].lower()): return self.send(404, {"message": "Not Found"})
                if strict[0] and t["user"].lower() != c["user"].lower(): return self.send(403, {"message": "Must have admin rights"})
                cs.remove(c)
                self.send_response(204); self.end_headers(); return
        m = re.match(r"^/gists/([0-9a-f]+)$", path)
        with lock:
            t = self.who(); g = gists.get(m.group(1)) if m else None
            if not t: return self.send(401, {"message": "Requires authentication"})
            if not g or g["owner"].lower() != t["user"].lower(): return self.send(404, {"message": "Not Found"})
            del gists[m.group(1)]
            self.send_response(204); self.end_headers()

s = ThreadingHTTPServer(("127.0.0.1", 0), H)
open(sys.argv[1], "w").write(str(s.server_address[1]))
s.serve_forever()

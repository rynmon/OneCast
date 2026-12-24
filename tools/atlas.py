"""The Forever fishing atlas: players' data reports, pasted from CurseForge comments into
reports/*.txt, read and merged into AtlasData.lua (shipped with the addon) and
reports/summary.md (for you: what's confirmed, what's new, and draft changelog credits).

Usage, from the repository root:  python tools/atlas.py [--rebuild] [--offline]

Reports sent as GitHub issues (or in their comments) are fetched by the script itself; --offline
leaves them out.

Paste comments into any .txt file under reports/ just as they come off the page: names, "2 hours
ago", double-spaced lines and all. Reads the report code (OneCast:H,...) that 1.2 and later add,
and the readable reports of older versions. Each character's newest report counts once: reports
hold all-time totals. Codes carry a random per-character ID; older reports go by commenter name,
and a report pasted without its commenter by its own text.

By default the reports are added to the atlas already in AtlasData.lua, so reports/ only needs
the new ones. What each character added is kept in tools/atlas-ledger.json (commit it with the
atlas): a character's newer report replaces their older one, and a report already in is skipped.
The players in the atlas from before the ledger (8, to 23 November 2026) can't be replaced that
way; their newer reports are added as new players. --rebuild builds the atlas from reports/ alone
instead, for when every comment is pasted there.
"""
import re, os, sys, json, glob, hashlib, datetime, urllib.request, urllib.parse
from collections import defaultdict

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
STEP = 25
DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"

def b36(s):
    return int(s, 36) if s else 0

def checksum(s):
    total = 0
    for i, ch in enumerate(s.encode("utf-8"), start=1):
        total = (total + i * ch) % 1679616
    out = ""
    n = total
    if n == 0:
        return "0"
    while n:
        out = DIGITS[n % 36] + out
        n //= 36
    return out

# --- What the addon already lists ------------------------------------------------------------
def read(path):
    return open(os.path.join(ROOT, path), encoding="utf-8").read()

AREA_OF = {name: int(i) for name, i in re.findall(r'\["([^"]+)"\]\s*=\s*(\d+)', read("ZoneNames.lua"))}
NAME_OF = {}
for name, i in AREA_OF.items():
    NAME_OF.setdefault(i, name)
LISTED = {}
levels = read("ZoneLevels.lua")
for block in re.finditer(r"\[(\d+)\]\s*=\s*\{(.*?)\n\t\}", levels[:levels.index("ns.ZONE_FISHING_SKILL")], re.S):
    body = re.sub(r"--[^\n]*", "", block.group(2))
    for name in re.findall(r'"([^"]+)"', body):
        LISTED[name] = int(block.group(1))

def words(token):
    """Text from a code: + for a space, and :hh for each byte that isn't a letter, digit or '."""
    out = bytearray()
    for part in re.findall(r":[0-9a-f]{2}|.", token):
        out += bytes([int(part[1:], 16)]) if len(part) == 3 else part.replace("+", " ").encode("utf-8")
    return out.decode("utf-8", "replace")

def zone_key(token):
    """A zone from a code: an area ID in base 36, or @Name+With+Plus."""
    if token.startswith("@"):
        name = words(token[1:])
        return AREA_OF.get(name, name)
    return b36(token)

def zone_name(key):
    return NAME_OF.get(key, str(key)) if isinstance(key, int) else key

# --- Reading the pastes ----------------------------------------------------------------------
AGO = re.compile(r"^(just now|\d+\s+(second|minute|hour|day|week|month|year)s?\s+ago)$", re.I)
HEADER = re.compile(r"\s*OneCast \S+ data report")
CODE_START = "OneCast:H,"

def find_code(text):
    """The report code in `text`, whole: split over lines or with words run on after it, its checksum
    says where it ends. Returns the code, or None, and whether one was started at all."""
    at = text.find(CODE_START)
    if at < 0:
        return None, False
    joined = re.sub(r"\s+", "", text[at:])
    for m in re.finditer("!X,", joined):
        check = checksum(joined[:m.start()])
        if joined.startswith(check, m.end()):
            return joined[:m.end()] + check, True
    return None, True

def new_report(source, author):
    return {"source": source, "author": author, "id": None, "date": "", "version": "",
            "zones": {}, "camp": {}, "containers": {}, "journey": [], "drops": [],
            "lures": [], "foods": [], "messages": []}

def parse_code(code, source, author):
    """A report from its code, already checked by find_code."""
    body = code.rpartition("!X,")[0]
    r = new_report(source, author)
    target = None  # the record I lines belong to
    for rec in body[len("OneCast:"):].split("!"):
        f = rec.split(",")
        kind = f[0]
        if kind == "H":
            r["version"], r["locale"], r["id"] = f[2], f[3], f[4]
            r["rank"], r["cap"], r["date"] = b36(f[5]), b36(f[6]), f[7]
        elif kind == "Z":
            z = {"casts": b36(f[2]), "catches": b36(f[3]), "getaways": b36(f[4]), "steps": {}, "items": {}}
            r["zones"][zone_key(f[1])] = z
            target = z["items"]
            current = z
        elif kind == "S":
            current["steps"][b36(f[1]) * STEP] = [b36(f[2]), b36(f[3])]
        elif kind == "I" and target is not None:
            target[b36(f[1])] = target.get(b36(f[1]), 0) + b36(f[2])
        elif kind == "B":
            r["camp"][f[1]] = {"catches": b36(f[2]), "items": {}}
            target = r["camp"][f[1]]["items"]
        elif kind == "O":
            r["containers"][b36(f[1])] = {"opened": b36(f[2]), "items": {}}
            target = r["containers"][b36(f[1])]["items"]
        elif kind == "J":
            r["journey"].append({"kind": f[1], "id": b36(f[2]), "how": f[3], "npc": b36(f[4]), "zone": zone_key(f[5]), "bonus": b36(f[6])})
            target = None
        elif kind == "D":
            r["drops"].append({"item": b36(f[1]), "npc": b36(f[2]), "zone": zone_key(f[3]), "count": b36(f[4]), "object": len(f) > 5 and f[5] == "o"})
            target = None
        elif kind == "L":
            r["lures"].append({"item": b36(f[1]), "enchant": b36(f[2]), "spell": b36(f[3]), "bonus": b36(f[4]), "zone": zone_key(f[5]), "name": words(f[6])})
            target = None
        elif kind == "F":
            r["foods"].append({"item": b36(f[1]), "spell": b36(f[2]), "bonus": b36(f[3]), "zone": zone_key(f[4]), "name": words(f[5])})
            target = None
        elif kind == "M":
            r["messages"].append({"count": b36(f[1]), "id": words(f[2]), "text": words(f[3])})
            target = None
    return r

CAMP_KEY = {"Rare Fishing": "hut", "Uncommon Fishing": "rack"}

def parse_text(lines, source, author):
    """A readable report from before the code (1.0.0 to 1.1)."""
    r = new_report(source, author)
    section, current, camp = None, None, None
    for line in lines:
        s = line.strip()
        m = re.match(r"OneCast (\S+) data report", s)
        if m:
            r["version"] = m.group(1)
            continue
        m = re.match(r"Fishing (\d+)/(\d+)", s)
        if m:
            r["rank"], r["cap"] = int(m.group(1)), int(m.group(2))
            continue
        m = re.match(r"Game .*?, (\w{4}), (\d{4})-(\d\d)-(\d\d)$", s)
        if m:
            r["locale"], r["date"] = m.group(1), m.group(2) + m.group(3) + m.group(4)
            continue
        if s.startswith("New to OneCast"):
            section = "new"; continue
        if s.startswith("Zone levels:"):
            section = "zones"; continue
        if s.startswith("Camp buffs:"):
            section = "camp"; continue
        if s.startswith("What fished-up containers held"):
            section = "containers"; continue
        if s.startswith("Unrecognised fishing messages"):
            section = "messages"; continue
        if section == "new":
            m = re.match(r"- Learned (.+?) \((\d+)\) from the trainer (.+?) \[(\d+)\] in (.+)$", s)
            if m:
                r["journey"].append({"kind": "s", "id": int(m.group(2)), "how": "t", "npc": int(m.group(4)), "zone": AREA_OF.get(m.group(5), m.group(5)), "bonus": 0, "name": m.group(3)})
            m = re.match(r"- Learned (\w+) Fishing \(up to (\d+)\) from the trainer (.+?) \[(\d+)\] in (.+)$", s)
            if m:
                r["journey"].append({"kind": "r", "id": int(m.group(2)), "how": "t", "npc": int(m.group(4)), "zone": AREA_OF.get(m.group(5), m.group(5)), "bonus": 0, "name": m.group(3)})
        elif section == "zones":
            m = re.match(r"(.+?)(?: \[(\d+)\])?, (?:OneCast lists \d+|no level known)$", s)
            if m:
                key = int(m.group(2)) if m.group(2) else AREA_OF.get(m.group(1), m.group(1))
                current = {"casts": 0, "catches": 0, "getaways": 0, "steps": {}, "items": {}}
                r["zones"][key] = current
                continue
            m = re.match(r"skill (\d+)-\d+: (\d+) caught(?:, (\d+) got away)?$", s)
            if m and current is not None:
                c, a = int(m.group(2)), int(m.group(3) or 0)
                current["steps"][int(m.group(1))] = [c, a]
                current["catches"] += c
                current["getaways"] += a
        elif section == "camp":
            m = re.match(r"(.+?) \((.+?)\): (\d+) caught", s)
            if m:
                key = CAMP_KEY.get(m.group(1), m.group(1))
                camp = {"catches": int(m.group(3)), "items": {}}
                r["camp"][key] = camp
                continue
            if camp is not None:
                for _, item, count in re.findall(r"(.+?) \((\d+)\) x(\d+)", s):
                    camp["items"][int(item)] = int(count)
        elif section == "containers":
            m = re.match(r"(.+?) \((\d+)\), opened (\d+): (.+)$", s)
            if m:
                box = {"opened": int(m.group(3)), "items": {}}
                for _, item, count in re.findall(r"(.+?) \((\d+)\) x(\d+)", m.group(4)):
                    box["items"][int(item)] = int(count)
                r["containers"][int(m.group(2))] = box
    return r

def read_lines(lines, source, problems, author=None):
    """The reports in some text. In comments pasted from CurseForge, who posted each line is a name,
    then "2 hours ago" (or "Just now") under it; elsewhere `author` posted it all."""
    lines = [l.rstrip() for l in lines if l.strip()]
    comments, current = [], (author, [])  # (who, their lines)
    for l in lines:
        if AGO.match(l.strip()) and current[1]:
            name = current[1].pop().strip()
            comments.append(current)
            current = (name, [])
        else:
            current[1].append(l)
    comments.append(current)
    reports = []
    for who, said in comments:
        # A comment can hold several reports: each starts at its "OneCast x data report", or at its
        # code when that was pasted alone.
        blocks, coded = [], False
        for l in said:
            header, code = HEADER.match(l), CODE_START in l
            if header or (code and (coded or not blocks)):
                blocks.append([])
                coded = False
            coded = coded or code
            if blocks:
                blocks[-1].append(l)
        for block in blocks:
            code, started = find_code("\n".join(block))
            plain = parse_text(block, source, who)
            if code:
                r = parse_code(code, source, who)
                r["plain"] = contribution(plain)
            else:
                r = plain
                if started:
                    problems.append(f"{source}: a report code from {who or 'someone'} didn't add up (cut short or changed in pasting); "
                                    + ("only its readable part was used, which has no catch counts" if has_data(r) else "skipped"))
            if has_data(r):
                reports.append(r)
    return reports

def has_data(r):
    return any(r[k] for k in ("zones", "camp", "containers", "journey", "drops", "lures", "foods", "messages"))

def read_pastes(problems):
    reports = []
    for path in sorted(glob.glob(os.path.join(ROOT, "reports", "*.txt"))):
        lines = open(path, encoding="utf-8").read().splitlines()
        reports += read_lines(lines, os.path.basename(path), problems)
    return reports

# --- Reports on GitHub -------------------------------------------------------------------------
GITHUB = "https://api.github.com/repos/rynmon/OneCast/"
BEFORE_LEDGER = "2026-11-24"  # reports from before this are in the atlas, but not in the ledger

def fetch(path, **query):
    """Every page of a GitHub list. The repository is public: no sign-in needed."""
    found, page = [], 1
    while True:
        url = GITHUB + path + "?" + urllib.parse.urlencode({**query, "per_page": 100, "page": page})
        request = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json", "User-Agent": "atlas-script"})
        with urllib.request.urlopen(request, timeout=30) as answer:
            batch = json.load(answer)
        found += batch
        if len(batch) < 100:
            return found
        page += 1

def read_github(problems, rebuild):
    """Reports from the data report form, and from any other issue or comment that holds one."""
    try:
        posts = [i for i in fetch("issues", state="all") if "pull_request" not in i] + fetch("issues/comments")
    except (OSError, ValueError) as why:
        problems.append(f"GitHub's reports couldn't be fetched ({why}): only reports/ was read")
        return []
    reports = []
    for post in posts:
        if not rebuild and post["created_at"] < BEFORE_LEDGER:
            continue
        number = re.search(r"/(\d+)(?:#|$)", post["html_url"])
        source = "GitHub #" + number.group(1) if number else "GitHub"
        reports += read_lines((post.get("body") or "").splitlines(), source, problems, (post.get("user") or {}).get("login"))
    return reports

# --- Merging ---------------------------------------------------------------------------------
def who_of(r):
    """Which character a report is from: its code's ID, else its commenter, else (pasted without
    a name) the report's own content, so the same report pasted twice is still one character."""
    if r["id"]:
        return "id:" + r["id"]
    if r["author"]:
        return "name:" + r["author"]
    body = json.dumps(contribution(r), sort_keys=True)
    return "text:" + hashlib.sha1(body.encode("utf-8")).hexdigest()[:16]

def merge(reports):
    """The newest report per character: by code ID, else by commenter. Newest: the latest date,
    then the higher Fishing, then the one higher up the page."""
    newest = {}
    for order, r in enumerate(reports):
        who = who_of(r)
        # CurseForge lists the newest comment first, and a character's skill only rises.
        key = (r["date"], r.get("rank", 0), -order)
        if who not in newest or key > newest[who][0]:
            newest[who] = (key, r)
    return [r for _, r in newest.values()]

def empty_atlas():
    zones = defaultdict(lambda: {"reports": 0, "catches": 0, "getaways": 0, "steps": defaultdict(lambda: [0, 0]), "items": defaultdict(int)})
    camp = defaultdict(lambda: {"reports": 0, "catches": 0, "items": defaultdict(int)})
    containers = defaultdict(lambda: {"opened": 0, "items": defaultdict(int)})
    return zones, camp, containers

def build(chosen):
    zones, camp, containers = empty_atlas()
    trainers = defaultdict(set)
    for r in chosen:
        for key, z in r["zones"].items():
            a = zones[key]
            a["reports"] += 1
            a["catches"] += z["catches"]
            a["getaways"] += z["getaways"]
            for step, (c, g) in z["steps"].items():
                a["steps"][step][0] += c
                a["steps"][step][1] += g
            for item, n in z["items"].items():
                a["items"][item] += n
        for key, b in r["camp"].items():
            camp[key]["reports"] += 1
            camp[key]["catches"] += b["catches"]
            for item, n in b["items"].items():
                camp[key]["items"][item] += n
        for item, box in r["containers"].items():
            containers[item]["opened"] += box["opened"]
            for i, n in box["items"].items():
                containers[item]["items"][i] += n
        for j in r["journey"]:
            if j["how"] == "t":
                trainers[(j["kind"], j["id"])].add((j["npc"], zone_name(j["zone"])))
    return zones, camp, containers, trainers

def judge(key, a):
    """What a zone's catches and getaways say of its level, against what OneCast lists."""
    steps = a["steps"]
    away = [s for s, (c, g) in steps.items() if g > 0]
    low = max(away) + STEP if away else None  # no fish get away from here up, at the least
    clean = sum(c for s, (c, g) in steps.items() if low is not None and s >= low)
    listed = LISTED.get(zone_name(key))
    above = sum(g for s, (c, g) in steps.items() if listed is not None and s >= listed)
    level, verdict = None, "too little to tell yet"
    if listed is not None:
        if low is not None and low > listed and above >= 2:
            level, verdict = low, f"Forever's is higher: fish got away at {low - STEP}-{low - 1}, above the {listed} listed"
        elif low == listed:
            verdict = f"confirmed at {listed}"
        elif low is not None and low < listed:
            verdict = f"consistent with {listed} (fish got away up to {low - 1})"
        elif low is None and a["catches"] > 0:
            verdict = f"no getaways in {a['catches']} catches"
    elif low is not None and clean >= 10:
        level, verdict = low, f"measured: {low} (getaways up to {low - 1}, none in {clean} catches from {low} up)"
    elif low is not None:
        verdict = f"at least {low} (fish got away up to {low - 1})"
    return {"low": low, "clean": clean, "listed": listed, "level": level, "verdict": verdict}

# --- Adding to the atlas already there -------------------------------------------------------
LEDGER = os.path.join(ROOT, "tools", "atlas-ledger.json")

def jkey(k):
    """A zone key for JSON: area IDs and zone names apart."""
    return ("i:" + str(k)) if isinstance(k, int) else ("s:" + k)

def unjkey(k):
    return int(k[2:]) if k.startswith("i:") else k[2:]

def contribution(r):
    """What one report adds to the atlas, as plain JSON."""
    return {
        "zones": {jkey(k): {"catches": z["catches"], "getaways": z["getaways"],
                            "steps": {str(s): list(cg) for s, cg in sorted(z["steps"].items())},
                            "items": {str(i): n for i, n in sorted(z["items"].items())}}
                  for k, z in sorted(r["zones"].items(), key=lambda kv: jkey(kv[0]))},
        "camp": {k: {"catches": b["catches"], "items": {str(i): n for i, n in sorted(b["items"].items())}}
                 for k, b in sorted(r["camp"].items())},
        "containers": {str(i): {"opened": b["opened"], "items": {str(x): n for x, n in sorted(b["items"].items())}}
                       for i, b in sorted(r["containers"].items())},
    }

def entry(r):
    return {"date": r["date"], "rank": r.get("rank", 0), "source": r["source"], "author": r["author"],
            "contribution": contribution(r)}

def parse_atlas():
    """AtlasData.lua back into numbers: players, and zones, camp and containers as build() makes
    them. Reads the file as write() lays it out."""
    text = read("AtlasData.lua")
    zones, camp, containers = empty_atlas()
    m = re.search(r"players = (\d+)", text)
    players = int(m.group(1)) if m else 0
    section = None
    for line in text.splitlines():
        s = line.strip()
        if s in ("zones = {", "camp = {", "containers = {"):
            section = s.split()[0]
            continue
        m = re.match(r'\[(?:(\d+)|"((?:[^"\\]|\\.)*)")\] = \{ (.*) \},(?: --.*)?$', s)
        if not (m and section):
            continue
        key = int(m.group(1)) if m.group(1) else m.group(2).replace('\\"', '"')
        body = m.group(3)
        def num(field):
            f = re.search(r"\b" + field + r" = (\d+)", body)
            return int(f.group(1)) if f else 0
        items_at = body.find("items = {")
        items = dict((int(i), int(n)) for i, n in re.findall(r"\[(\d+)\] = (\d+)", body[items_at:])) if items_at >= 0 else {}
        if section == "zones":
            z = zones[key]
            z["reports"], z["catches"], z["getaways"] = num("reports"), num("catches"), num("getaways")
            steps_part = body[body.find("steps = {"):items_at if items_at >= 0 else len(body)]
            for st, c, g in re.findall(r"\[(\d+)\] = \{ (\d+), (\d+) \}", steps_part):
                z["steps"][int(st)] = [int(c), int(g)]
            for i, n in items.items():
                z["items"][i] = n
        elif section == "camp":
            camp[key]["reports"], camp[key]["catches"] = num("reports"), num("catches")
            for i, n in items.items():
                camp[key]["items"][i] = n
        elif section == "containers":
            containers[key]["opened"] = num("opened")
            for i, n in items.items():
                containers[key]["items"][i] = n
    return players, zones, camp, containers

def apply(zones, camp, containers, contrib, sign):
    """Add (sign 1) or take away (sign -1) what one report contributed."""
    for jk, z in contrib["zones"].items():
        a = zones[unjkey(jk)]
        a["reports"] += sign
        a["catches"] += sign * z["catches"]
        a["getaways"] += sign * z["getaways"]
        for st, (c, g) in z["steps"].items():
            a["steps"][int(st)][0] += sign * c
            a["steps"][int(st)][1] += sign * g
        for i, n in z["items"].items():
            a["items"][int(i)] += sign * n
    for k, b in contrib["camp"].items():
        camp[k]["reports"] += sign
        camp[k]["catches"] += sign * b["catches"]
        for i, n in b["items"].items():
            camp[k]["items"][int(i)] += sign * n
    for k, b in contrib["containers"].items():
        containers[int(k)]["opened"] += sign * b["opened"]
        for i, n in b["items"].items():
            containers[int(k)]["items"][int(i)] += sign * n
    # What's left at nothing (a replaced report's zone no one else reported) goes.
    for key in [k for k, a in zones.items() if a["reports"] <= 0]:
        del zones[key]
    for a in zones.values():
        for st in [st for st, (c, g) in a["steps"].items() if c <= 0 and g <= 0]:
            del a["steps"][st]
        for i in [i for i, n in a["items"].items() if n <= 0]:
            del a["items"][i]
    for key in [k for k, b in camp.items() if b["reports"] <= 0]:
        del camp[key]
    for key in [k for k, b in containers.items() if b["opened"] <= 0]:
        del containers[key]

def load_ledger():
    if os.path.exists(LEDGER):
        return json.load(open(LEDGER, encoding="utf-8"))
    return {"characters": {}}

def save_ledger(ledger):
    open(LEDGER, "w", encoding="utf-8", newline="\n").write(json.dumps(ledger, indent=1, sort_keys=True, ensure_ascii=False) + "\n")

# --- Writing ---------------------------------------------------------------------------------
def lua_key(k):
    return f"[{k}]" if isinstance(k, int) else '["' + k.replace('"', '\\"') + '"]'

def lua_map(d):
    return "{ " + ", ".join(f"[{k}] = {v}" for k, v in sorted(d.items()) if v) + " }"

def write(players, zones, camp, containers):
    today = datetime.date.today().isoformat()
    out = [
        "-- The Forever fishing atlas: generated by tools/atlas.py from players' data reports.",
        "-- Don't edit by hand: paste new reports into reports/ and run the script again (it adds them).",
        "-- zones: [area ID or name] = { reports, catches, getaways, low (none get away from here up),",
        "--   level (set only where Forever's data overrules the listed one), steps, items }.",
        "",
        "local _, ns = ...",
        "",
        "ns.ATLAS = {",
        f'\tgenerated = "{today}",',
        f"\tplayers = {players},",
        "\tzones = {",
    ]
    for key in sorted(zones, key=lambda k: zone_name(k)):
        a = zones[key]
        j = judge(key, a)
        steps = "{ " + ", ".join(f"[{s}] = {{ {c}, {g} }}" for s, (c, g) in sorted(a["steps"].items())) + " }"
        fields = [f"reports = {a['reports']}", f"catches = {a['catches']}", f"getaways = {a['getaways']}"]
        if j["low"] is not None:
            fields.append(f"low = {j['low']}")
        if j["level"] is not None:
            fields.append(f"level = {j['level']}")
        fields.append(f"steps = {steps}")
        if a["items"]:
            fields.append(f"items = {lua_map(a['items'])}")
        out.append(f"\t\t{lua_key(key)} = {{ {', '.join(fields)} }}, -- {zone_name(key)}: {j['verdict']}")
    out.append("\t},")
    out.append("\tcamp = {")
    for key, b in sorted(camp.items()):
        out.append(f'\t\t{lua_key(key)} = {{ reports = {b["reports"]}, catches = {b["catches"]}, items = {lua_map(b["items"])} }},')
    out.append("\t},")
    out.append("\tcontainers = {")
    for item, box in sorted(containers.items()):
        out.append(f"\t\t[{item}] = {{ opened = {box['opened']}, items = {lua_map(box['items'])} }},")
    out.append("\t},")
    out.append("}")
    open(os.path.join(ROOT, "AtlasData.lua"), "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")

def new_finds(chosen):
    """What the reports found that OneCast may not know, for the summary: camp items' drops, lures,
    foods, fishing messages, and zones that came by name, with no area ID."""
    def zone(k):
        return zone_name(k)
    lines, seen = [], defaultdict(int)
    for r in chosen:
        for d in r["drops"]:
            seen[f"Item {d['item']} dropped from {'npc ' + str(d['npc']) if d['npc'] else 'a chest or object' if d['object'] else 'somewhere'} in {zone(d['zone'])}"] += d["count"]
        for l in r["lures"]:
            seen[f"Lure: {l['name'] or 'no name'} ({l['item']}), +{l['bonus']} Fishing (enchant {l['enchant']}, spell {l['spell']}), in {zone(l['zone'])}"] += 1
        for f in r["foods"]:
            seen[f"Fishing food: {f['name'] or 'no name'} ({f['item']}), +{f['bonus']} Fishing (spell {f['spell']}), in {zone(f['zone'])}"] += 1
        for m in r["messages"]:
            seen[f"Unrecognised message ({r.get('locale', '?')}{', ' + m['id'] if m['id'] else ''}): {m['text']}"] += m["count"]
        for k in r["zones"]:
            if not isinstance(k, int):
                seen[f"Zone with no area ID: {k} ({r.get('locale') or '?'})"] += 1
    for what, n in sorted(seen.items()):
        lines.append(f"- {what}" + (f" x{n}" if n > 1 else ""))
    return lines

def summary(chosen, zones, camp, containers, trainers, problems, players, run_note):
    """chosen: the reports this run put into the atlas (added or replacing), for the credits."""
    sources = ", ".join(sorted({r["source"] for r in chosen})) or "none"
    lines = [f"# Atlas summary, {datetime.date.today().isoformat()}", "",
             f"{players} players in the atlas. This run: {run_note} (from {sources}).", ""]
    if problems:
        lines += ["## Problems", ""] + [f"- {p}" for p in problems] + [""]
    lines += ["## Zones", "", "| Zone | Listed | Reports | Catches | Getaways | Verdict |", "|---|---|---|---|---|---|"]
    for key in sorted(zones, key=lambda k: zone_name(k)):
        a, j = zones[key], judge(key, zones[key])
        lines.append(f"| {zone_name(key)} | {j['listed'] or '-'} | {a['reports']} | {a['catches']} | {a['getaways']} | {j['verdict']} |")
    lines += ["", "## Trainers seen", ""]
    for (kind, ident), seen in sorted(trainers.items()):
        lines.append(f"- {'rank up to ' + str(ident) if kind == 'r' else 'spell ' + str(ident)}: " + "; ".join(f"npc {n} in {z}" for n, z in sorted(seen, key=str)))
    lines += ["", "## New finds in this run", ""] + (new_finds(chosen) or ["None."])
    lines += ["", "## Draft changelog credits", ""]
    for r in sorted(chosen, key=lambda r: (r["author"] or "")):
        if r["author"]:
            zs = ", ".join(sorted({zone_name(k) for k in r["zones"]}))[:200]
            lines.append(f'- Reported by {r["author"]}: {zs or "camp, containers or trainers"}')
    os.makedirs(os.path.join(ROOT, "reports"), exist_ok=True)
    open(os.path.join(ROOT, "reports", "summary.md"), "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")

def main():
    rebuild = "--rebuild" in sys.argv[1:]
    problems = []
    reports = read_pastes(problems)
    if "--offline" not in sys.argv[1:]:
        reports += read_github(problems, rebuild)
    chosen = merge(reports)
    _, _, _, trainers = build(chosen)
    if rebuild:
        # From reports/ alone: every comment must be pasted there.
        zones, camp, containers, _ = build(chosen)
        players = len(chosen)
        ledger = {"characters": {who_of(r): entry(r) for r in chosen}}
        folded, run_note = chosen, f"rebuilt from {len(chosen)} players' newest reports"
    else:
        # On top of the atlas already there.
        players, zones, camp, containers = parse_atlas()
        ledger = load_ledger()
        folded, added, replaced, skipped = [], 0, 0, 0
        for r in chosen:
            who, new = who_of(r), entry(r)
            if who not in ledger["characters"]:
                # In already by its readable part alone, when its code couldn't be read: the same report.
                for other, had in list(ledger["characters"].items()):
                    if not other.startswith("id:") and r.get("plain") and had["contribution"] == r["plain"]:
                        ledger["characters"][who] = ledger["characters"].pop(other)
                        break
            old = ledger["characters"].get(who)
            if old is not None:
                # Already in: skip it unless it's this character's newer report.
                if (new["date"], new["rank"]) < (old["date"], old["rank"]) or new["contribution"] == old["contribution"]:
                    skipped += 1
                    continue
                apply(zones, camp, containers, old["contribution"], -1)
                replaced += 1
            else:
                players += 1
                added += 1
            apply(zones, camp, containers, new["contribution"], 1)
            ledger["characters"][who] = new
            folded.append(r)
        run_note = f"{added} added, {replaced} replaced by a newer report, {skipped} already in"
    write(players, zones, camp, containers)
    save_ledger(ledger)
    summary(folded, zones, camp, containers, trainers, problems, players, run_note)
    print(f"{len(reports)} reports read. {run_note}. {players} players and {len(zones)} zones in the atlas.")
    for p in problems:
        print("problem:", p)
    changed = [(zone_name(k), judge(k, a)) for k, a in zones.items() if judge(k, a)["level"]]
    for name, j in changed:
        print(f"level from Forever's data: {name} -> {j['level']} ({j['verdict']})")
    print("Wrote AtlasData.lua and reports/summary.md.")

if __name__ == "__main__":
    main()

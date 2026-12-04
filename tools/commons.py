#!/usr/bin/env python3
"""Fetch pictures from Wikimedia Commons, sorted by licence.

    python3 tools/commons.py <category-or-file-url-or-name> [more...] [options]

Examples:
    python3 tools/commons.py "Category:Bildung_ist_ein_Recht,_kein_Privileg_protest_Berlin_2026-11-20"
    python3 tools/commons.py https://commons.wikimedia.org/wiki/Category:Demonstrations_and_protests --depth 1 --max 300
    python3 tools/commons.py "https://commons.wikimedia.org/wiki/Category:X#/media/File:Some_picture.jpg"
    python3 tools/commons.py "Category:Night in Berlin" --only free --list-only

Options:
    --out DIR       where to write (default: photo_inbox/, which git ignores)
    --depth N       also go N levels into subcategories (default 0: only the files directly in it)
    --max N         stop after N files (default 500)
    --width PX      download width: 960, 1280, 1920 or 3840 (default 1920); 0 = the original file
    --only GROUPS   comma list of licence groups to download (free,credit,sharealike,check)
    --list-only     write the licence list and contact sheet, download nothing

Output, per run, in OUT/<name>/:
    free/        public domain and CC0: usable as they are (the project's rule today)
    credit/      CC BY: usable with the author's name in CREDITS.md
    sharealike/  CC BY-SA: credit, and an edited version must stay CC BY-SA
    check/       anything else (GFDL only, non-commercial, unclear): look before using
    licences.csv every file with author, licence, licence link and source page
    index.html   contact sheet grouped by licence, open it in a browser

Commons asks scripts to be gentle, so this one asks for 50 files per request
and pauses between downloads. A category of a few hundred files takes minutes.
"""

import csv
import html
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
import urllib.error

API = "https://commons.wikimedia.org/w/api.php"
UA = "CommonsLicenceSorter/0.1 (small personal script; python-urllib)"
GROUPS = ["free", "credit", "sharealike", "check"]
GROUP_NOTE = {
	"free": "Public domain / CC0: no conditions",
	"credit": "CC BY: credit the author",
	"sharealike": "CC BY-SA: credit, and edits stay CC BY-SA",
	"check": "Other: check before using",
}


def get(url, tries=6):
	wait = 5
	for i in range(tries):
		req = urllib.request.Request(url, headers={"User-Agent": UA})
		try:
			with urllib.request.urlopen(req, timeout=60) as r:
				return r.read()
		except urllib.error.HTTPError as e:
			if e.code in (429, 503) and i < tries - 1:
				print(f"  busy ({e.code}), waiting {wait}s", file=sys.stderr)
				time.sleep(wait)
				wait *= 2
				continue
			raise
		except urllib.error.URLError:
			if i < tries - 1:
				time.sleep(wait)
				wait *= 2
				continue
			raise


def api(**params):
	params.update(format="json", formatversion="2", maxlag="5")
	for i in range(6):
		data = json.loads(get(API + "?" + urllib.parse.urlencode(params)))
		if "error" in data and data["error"].get("code") == "maxlag":
			time.sleep(5 * (i + 1))
			continue
		if "error" in data:
			raise RuntimeError(data["error"])
		time.sleep(1)
		return data
	raise RuntimeError("Commons stayed busy")


def title_from(arg):
	"""Accept a page title or any commons.wikimedia.org URL (including #/media/File:... links)."""
	arg = arg.strip()
	if "#/media/" in arg:
		arg = arg.split("#/media/", 1)[1]
	elif "/wiki/" in arg:
		arg = arg.split("/wiki/", 1)[1]
	arg = urllib.parse.unquote(arg).replace("_", " ")
	if not (arg.startswith("Category:") or arg.startswith("File:")):
		arg = "Category:" + arg
	return arg


def category_files(cat, depth, limit, seen_cats=None):
	seen_cats = seen_cats if seen_cats is not None else set()
	if cat in seen_cats:
		return []
	seen_cats.add(cat)
	files, subcats = [], []
	cont = {}
	while True:
		data = api(action="query", list="categorymembers", cmtitle=cat, cmtype="file|subcat",
				cmlimit="500", **cont)
		for m in data["query"]["categorymembers"]:
			if m["ns"] == 6:
				files.append(m["title"])
			elif m["ns"] == 14:
				subcats.append(m["title"])
		if len(files) >= limit or "continue" not in data:
			break
		cont = data["continue"]
	print(f"{cat}: {len(files)} files, {len(subcats)} subcategories", file=sys.stderr)
	if depth > 0:
		for sc in subcats:
			if len(files) >= limit:
				break
			files += category_files(sc, depth - 1, limit - len(files), seen_cats)
	return files[:limit]


def strip_tags(s):
	return html.unescape(re.sub(r"<[^>]+>", "", s or "")).strip()


def group_of(lic):
	l = lic.lower()
	if "nc" in l.split("-") or "noncommercial" in l or " nd" in l or "-nd" in l:
		return "check"
	if l.startswith("cc0") or "public domain" in l or l.startswith("pd") or l == "no restrictions":
		return "free"
	if "by-sa" in l or "by sa" in l:
		return "sharealike"
	if l.startswith("cc by") or l.startswith("cc-by") or l.startswith("attribution"):
		return "credit"
	return "check"


def file_info(titles, width):
	out = []
	for i in range(0, len(titles), 50):
		batch = titles[i:i + 50]
		params = dict(action="query", prop="imageinfo", titles="|".join(batch),
				iiprop="url|size|mime|extmetadata",
				iiextmetadatafilter="LicenseShortName|LicenseUrl|Artist|Credit|ImageDescription|DateTimeOriginal|UsageTerms")
		if width:
			params["iiurlwidth"] = str(width)
		data = api(**params)
		for p in data["query"]["pages"]:
			if "imageinfo" not in p:
				continue
			ii = p["imageinfo"][0]
			if not ii.get("mime", "").startswith("image/"):
				continue
			md = ii.get("extmetadata", {})
			m = lambda k: strip_tags(md.get(k, {}).get("value", ""))
			lic = m("LicenseShortName") or m("UsageTerms") or "unknown"
			out.append({
				"file": p["title"][5:],
				"group": group_of(lic),
				"licence": lic,
				"licence_url": m("LicenseUrl"),
				"author": m("Artist")[:200],
				"credit": m("Credit")[:200],
				"date": m("DateTimeOriginal")[:20],
				"size": f'{ii.get("width")}x{ii.get("height")}',
				"description": m("ImageDescription")[:300],
				"page": ii.get("descriptionurl", ""),
				"download": ii.get("thumburl") if width and ii.get("thumburl") else ii["url"],
				"thumb": "",
			})
		print(f"  licences read: {min(i + 50, len(titles))}/{len(titles)}", file=sys.stderr)
	return out


def safe_name(name):
	return re.sub(r'[\\/:*?"<>|]', "_", name)


def contact_sheet(rows, path, title):
	parts = [f"<!DOCTYPE html><meta charset=utf-8><title>{html.escape(title)}</title>",
		"<style>body{font:14px sans-serif;background:#16181c;color:#ddd;margin:20px}"
		"h2{margin-top:30px}.g{display:flex;flex-wrap:wrap;gap:10px}"
		".c{width:240px;background:#22252b;padding:6px;font-size:12px}"
		".c img{width:240px;height:160px;object-fit:cover;display:block}a{color:#e8b765}</style>",
		f"<h1>{html.escape(title)}</h1>"]
	for g in GROUPS:
		rs = [r for r in rows if r["group"] == g]
		if not rs:
			continue
		parts.append(f"<h2>{GROUP_NOTE[g]} ({len(rs)})</h2><div class=g>")
		for r in rs:
			src = html.escape(r["thumb"] or r["download"])
			parts.append(f'<div class=c><a href="{html.escape(r["page"])}"><img loading=lazy src="{src}"></a>'
				f'{html.escape(r["file"])}<br><b>{html.escape(r["licence"])}</b> · {html.escape(r["author"][:60])}</div>')
		parts.append("</div>")
	with open(path, "w", encoding="utf-8") as f:
		f.write("\n".join(parts))


def main():
	args = sys.argv[1:]
	opts = {"out": "photo_inbox", "depth": "0", "max": "500", "width": "1920", "only": ",".join(GROUPS)}
	targets, list_only = [], False
	i = 0
	while i < len(args):
		a = args[i]
		if a == "--list-only":
			list_only = True
		elif a.startswith("--") and a[2:] in opts:
			opts[a[2:]] = args[i + 1]
			i += 1
		else:
			targets.append(a)
		i += 1
	if not targets:
		print(__doc__)
		sys.exit(1)
	width, limit, depth = int(opts["width"]), int(opts["max"]), int(opts["depth"])
	only = set(opts["only"].split(","))

	for t in targets:
		title = title_from(t)
		files = [title] if title.startswith("File:") else category_files(title, depth, limit)
		rows = file_info(files, width)
		folder = os.path.join(opts["out"], safe_name(title.split(":", 1)[1])[:80])
		os.makedirs(folder, exist_ok=True)
		if not list_only:
			for n, r in enumerate(rows, 1):
				if r["group"] not in only:
					continue
				d = os.path.join(folder, r["group"])
				os.makedirs(d, exist_ok=True)
				name = safe_name(r["file"])
				if width and not name.lower().endswith((".jpg", ".jpeg", ".png")):
					name += ".jpg"
				path = os.path.join(d, name)
				if not os.path.exists(path):
					try:
						data = get(r["download"])
						with open(path, "wb") as f:
							f.write(data)
						time.sleep(1)
					except Exception as e:
						print(f"  failed: {r['file']}: {e}", file=sys.stderr)
						continue
				r["thumb"] = os.path.relpath(path, folder)
				print(f"  [{n}/{len(rows)}] {r['group']}: {r['file']}", file=sys.stderr)
		keys = ["group", "file", "licence", "author", "credit", "date", "size", "licence_url", "page", "description"]
		with open(os.path.join(folder, "licences.csv"), "w", newline="", encoding="utf-8") as f:
			w = csv.DictWriter(f, fieldnames=keys, extrasaction="ignore")
			w.writeheader()
			for g in GROUPS:
				w.writerows(r for r in rows if r["group"] == g)
		contact_sheet(rows, os.path.join(folder, "index.html"), title)
		counts = {g: sum(1 for r in rows if r["group"] == g) for g in GROUPS}
		print(f"{title}: {len(rows)} pictures -> {folder}  " + ", ".join(f"{g} {c}" for g, c in counts.items()))


if __name__ == "__main__":
	main()

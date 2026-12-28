#!/usr/bin/env python3
"""Web search (via ddgr) and URL content fetcher for isra."""

import argparse
import concurrent.futures
import html.parser
import ipaddress
import json
import re
import shutil
import socket
import subprocess
import sys
import urllib.error
import urllib.parse
import urllib.request

USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) isra/1.0"
MAX_FETCH_BYTES = 1024 * 1024
SEARCH_TIMEOUT_SECS = 15
FETCH_TIMEOUT_SECS = 12

SKIP_TAGS = frozenset({"script", "style", "noscript",
                      "svg", "nav", "footer", "header"})
BLOCK_TAGS = frozenset({
    "article", "blockquote", "br", "div", "h1", "h2", "h3", "h4", "h5", "h6",
    "hr", "li", "p", "pre", "section", "tr",
})


class TextExtractor(html.parser.HTMLParser):
    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self._skip = 0
        self._in_title = False
        self._title: list[str] = []
        self._text: list[str] = []

    def handle_starttag(self, tag: str, attrs) -> None:
        if tag in SKIP_TAGS:
            self._skip += 1
        elif not self._skip:
            if tag == "title":
                self._in_title = True
            elif tag in BLOCK_TAGS:
                self._text.append("\n")

    def handle_startendtag(self, tag: str, attrs) -> None:
        if not self._skip and tag in BLOCK_TAGS:
            self._text.append("\n")

    def handle_endtag(self, tag: str) -> None:
        if tag in SKIP_TAGS and self._skip:
            self._skip -= 1
        elif not self._skip:
            if tag == "title":
                self._in_title = False
            elif tag in BLOCK_TAGS:
                self._text.append("\n")

    def handle_data(self, data: str) -> None:
        if not self._skip:
            (self._title if self._in_title else self._text).append(data)

    @property
    def title(self) -> str:
        return re.sub(r"\s+", " ", "".join(self._title)).strip()

    @property
    def text(self) -> str:
        lines = [re.sub(r"[ \t\r\f\v]+", " ", ln).strip()
                 for ln in "".join(self._text).splitlines()]
        return re.sub(r"\n{3,}", "\n\n", "\n".join(lines)).strip()


def validate_public_url(url: str) -> str:
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme.lower() not in ("http", "https"):
        raise ValueError(
            f"Unsupported URL scheme: {parsed.scheme or '(none)'}")
    if not parsed.hostname:
        raise ValueError("URL is missing a hostname")

    port = parsed.port or (443 if parsed.scheme.lower() == "https" else 80)
    try:
        addrs = socket.getaddrinfo(
            parsed.hostname, port, type=socket.SOCK_STREAM)
    except socket.gaierror as exc:
        raise ValueError(
            f"DNS resolution failed for {parsed.hostname}: {exc}") from exc

    for *_, sockaddr in addrs:
        ip = ipaddress.ip_address(sockaddr[0].split("%", 1)[0])
        if not ip.is_global:
            raise ValueError(
                f"Blocked non-public address {ip} for {parsed.hostname}")
    return url


class SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        validate_public_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def cmd_search(query: str, limit: int, read: int = 0) -> dict:
    if not query.strip():
        raise ValueError("Query cannot be empty")
    if shutil.which("ddgr") is None:
        raise RuntimeError("ddgr is not installed (install package 'ddgr')")

    limit = max(1, min(10, limit))
    try:
        proc = subprocess.run(
            ["ddgr", "--json", "--np", "-n", str(limit), "--", query],
            capture_output=True, text=True, timeout=SEARCH_TIMEOUT_SECS,
        )
    except subprocess.TimeoutExpired as exc:
        raise RuntimeError(
            f"ddgr timed out after {SEARCH_TIMEOUT_SECS}s") from exc

    if proc.returncode != 0:
        msg = (proc.stderr or proc.stdout or "").strip()
        raise RuntimeError(msg or f"ddgr exited with status {proc.returncode}")

    stdout = proc.stdout.strip()
    raw = json.loads(stdout) if stdout else []
    if not isinstance(raw, list):
        raise RuntimeError("Unexpected ddgr output format")

    results = [
        {"title": it.get("title", ""), "url": it.get(
            "url", ""), "snippet": it.get("abstract", "")}
        for it in raw if isinstance(it, dict)
    ]
    top = results[:max(0, min(3, read))]
    if top:
        with concurrent.futures.ThreadPoolExecutor(len(top)) as pool:
            for item, page in zip(top, pool.map(_read_page, (r["url"] for r in top))):
                item.update(page)
    return {"ok": True, "query": query, "results": results}


def _read_page(url: str) -> dict:
    try:
        return {"content": cmd_fetch(url, 3500)["content"]}
    except Exception as exc:
        return {"error": str(exc)}


def cmd_fetch(url: str, max_chars: int) -> dict:
    max_chars = max(500, min(30000, max_chars))
    validate_public_url(url)
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    opener = urllib.request.build_opener(SafeRedirectHandler())
    try:
        with opener.open(req, timeout=FETCH_TIMEOUT_SECS) as resp:
            final_url = resp.geturl()
            raw_bytes = resp.read(MAX_FETCH_BYTES)
            charset = resp.headers.get_content_charset() or "utf-8"
    except urllib.error.HTTPError as exc:
        raise RuntimeError(f"HTTP {exc.code}: {exc.reason}") from exc
    except urllib.error.URLError as exc:
        raise RuntimeError(f"Request failed: {exc.reason}") from exc

    parser = TextExtractor()
    parser.feed(raw_bytes.decode(charset, errors="replace"))
    parser.close()
    content = parser.text
    truncated = len(content) > max_chars
    return {
        "ok": True,
        "url": final_url,
        "title": parser.title,
        "content": content[:max_chars] if truncated else content,
        "truncated": truncated,
    }


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Web search and fetch helper for isra")
    sub = parser.add_subparsers(dest="command", required=True)

    sp = sub.add_parser("search")
    sp.add_argument("query")
    sp.add_argument("--limit", type=int, default=5)
    sp.add_argument("--read", type=int, default=0)

    fp = sub.add_parser("fetch")
    fp.add_argument("url")
    fp.add_argument("--max-chars", type=int, default=12000)

    args = parser.parse_args()
    try:
        payload = cmd_search(args.query, args.limit, args.read) if args.command == "search" else cmd_fetch(
            args.url, args.max_chars)
    except Exception as exc:
        payload = {"ok": False, "error": str(exc)}
    print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))


if __name__ == "__main__":
    main()

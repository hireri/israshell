#!/usr/bin/env python3
"""Web search (via ddgr) and URL content fetcher for IsraShell."""

import argparse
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

USER_AGENT = "Mozilla/5.0 (X11; Linux x86_64) IsraShell/1.0"
MAX_FETCH_BYTES = 1024 * 1024
SEARCH_TIMEOUT_SECS = 15
FETCH_TIMEOUT_SECS = 12

SKIP_TAGS = frozenset({"script", "style", "noscript", "svg", "nav", "footer", "header"})
BLOCK_TAGS = frozenset(
    {
        "address",
        "article",
        "aside",
        "blockquote",
        "br",
        "dd",
        "div",
        "dl",
        "dt",
        "figcaption",
        "figure",
        "h1",
        "h2",
        "h3",
        "h4",
        "h5",
        "h6",
        "hr",
        "li",
        "main",
        "p",
        "pre",
        "section",
        "table",
        "td",
        "th",
        "tr",
        "ul",
        "ol",
    }
)


def emit_json(payload: dict) -> None:
    print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))


def clamp(value: int, low: int, high: int) -> int:
    return max(low, min(high, value))


class JsonArgumentParser(argparse.ArgumentParser):
    """ArgumentParser that reports argument errors as JSON on stdout and exits 0."""

    def error(self, message: str) -> None:
        emit_json({"ok": False, "error": message})
        sys.exit(0)


class TextExtractor(html.parser.HTMLParser):
    """Extract document title and visible text while skipping boilerplate tags."""

    def __init__(self) -> None:
        super().__init__(convert_charrefs=True)
        self._skip_stack: list[str] = []
        self._in_title = False
        self._title_parts: list[str] = []
        self._text_parts: list[str] = []

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        tag_l = tag.lower()
        if tag_l in SKIP_TAGS:
            self._skip_stack.append(tag_l)
            return
        if self._skip_stack:
            return
        if tag_l == "title":
            self._in_title = True
        elif tag_l in BLOCK_TAGS:
            self._text_parts.append("\n")

    def handle_startendtag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        tag_l = tag.lower()
        if not self._skip_stack and tag_l in BLOCK_TAGS:
            self._text_parts.append("\n")

    def handle_endtag(self, tag: str) -> None:
        tag_l = tag.lower()
        if self._skip_stack and tag_l in SKIP_TAGS:
            # Pop back to the nearest matching skip tag so unclosed inner tags recover.
            for idx in range(len(self._skip_stack) - 1, -1, -1):
                if self._skip_stack[idx] == tag_l:
                    del self._skip_stack[idx:]
                    break
            return
        if self._skip_stack:
            return
        if tag_l == "title":
            self._in_title = False
        elif tag_l in BLOCK_TAGS:
            self._text_parts.append("\n")

    def handle_data(self, data: str) -> None:
        if self._skip_stack:
            return
        if self._in_title:
            self._title_parts.append(data)
        else:
            self._text_parts.append(data)

    @property
    def title(self) -> str:
        raw = "".join(self._title_parts)
        return re.sub(r"\s+", " ", raw).strip()

    @property
    def text(self) -> str:
        raw = "".join(self._text_parts)
        lines = [re.sub(r"[ \t\r\f\v]+", " ", line).strip() for line in raw.splitlines()]
        collapsed = "\n".join(lines)
        collapsed = re.sub(r"\n{3,}", "\n\n", collapsed)
        return collapsed.strip()


def validate_public_url(url: str) -> str:
    """Validate HTTP(S) URL scheme and block private/reserved/loopback IP targets."""
    parsed = urllib.parse.urlparse(url)
    if parsed.scheme.lower() not in ("http", "https"):
        raise ValueError(f"Unsupported URL scheme: {parsed.scheme or '(none)'}")
    hostname = parsed.hostname
    if not hostname:
        raise ValueError("URL is missing a hostname")

    port = parsed.port or (443 if parsed.scheme.lower() == "https" else 80)
    try:
        addr_info = socket.getaddrinfo(hostname, port, type=socket.SOCK_STREAM)
    except socket.gaierror as exc:
        raise ValueError(f"DNS resolution failed for {hostname}: {exc}") from exc

    if not addr_info:
        raise ValueError(f"No addresses resolved for {hostname}")

    for _, _, _, _, sockaddr in addr_info:
        ip_str = sockaddr[0].split("%", 1)[0]
        ip = ipaddress.ip_address(ip_str)
        if (
            ip.is_loopback
            or ip.is_private
            or ip.is_link_local
            or ip.is_multicast
            or ip.is_reserved
            or ip.is_unspecified
        ):
            raise ValueError(f"Blocked non-public address {ip} for {hostname}")

    return url


class SafeRedirectHandler(urllib.request.HTTPRedirectHandler):
    """Redirect handler that validates redirect targets against SSRF rules."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        validate_public_url(newurl)
        return super().redirect_request(req, fp, code, msg, headers, newurl)


def cmd_search(query: str, limit: int) -> None:
    """Run a web search using ddgr and print normalized JSON results."""
    limit = clamp(limit, 1, 10)
    if not query.strip():
        emit_json({"ok": False, "error": "Query cannot be empty"})
        return

    if shutil.which("ddgr") is None:
        emit_json({"ok": False, "error": "ddgr is not installed (install package 'ddgr')"})
        return

    try:
        proc = subprocess.run(
            ["ddgr", "--json", "--np", "-n", str(limit), "--", query],
            capture_output=True,
            text=True,
            timeout=SEARCH_TIMEOUT_SECS,
        )
    except subprocess.TimeoutExpired:
        emit_json({"ok": False, "error": f"ddgr timed out after {SEARCH_TIMEOUT_SECS}s"})
        return
    except OSError as exc:
        emit_json({"ok": False, "error": f"Failed to execute ddgr: {exc}"})
        return

    if proc.returncode != 0:
        err_msg = (proc.stderr or proc.stdout or "").strip() or f"ddgr exited with status {proc.returncode}"
        emit_json({"ok": False, "error": err_msg})
        return

    stdout = proc.stdout.strip()
    if not stdout:
        emit_json({"ok": True, "query": query, "results": []})
        return

    try:
        raw_results = json.loads(stdout)
    except json.JSONDecodeError as exc:
        emit_json({"ok": False, "error": f"Failed to parse ddgr JSON output: {exc}"})
        return

    if not isinstance(raw_results, list):
        emit_json({"ok": False, "error": "Unexpected ddgr output format (expected JSON array)"})
        return

    results = [
        {
            "title": item.get("title", "") if isinstance(item, dict) else "",
            "url": item.get("url", "") if isinstance(item, dict) else "",
            "snippet": item.get("abstract", "") if isinstance(item, dict) else "",
        }
        for item in raw_results
    ]
    emit_json({"ok": True, "query": query, "results": results})


def cmd_fetch(url: str, max_chars: int) -> None:
    """Fetch an HTTP(S) URL and extract readable text as JSON."""
    max_chars = clamp(max_chars, 500, 30000)

    try:
        validate_public_url(url)
        req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        opener = urllib.request.build_opener(SafeRedirectHandler())
        with opener.open(req, timeout=FETCH_TIMEOUT_SECS) as resp:
            final_url = resp.geturl()
            raw_bytes = resp.read(MAX_FETCH_BYTES)
            charset = resp.headers.get_content_charset() or "utf-8"
    except urllib.error.HTTPError as exc:
        emit_json({"ok": False, "error": f"HTTP {exc.code}: {exc.reason}"})
        return
    except urllib.error.URLError as exc:
        emit_json({"ok": False, "error": f"Request failed: {exc.reason}"})
        return
    except (ValueError, TimeoutError, OSError) as exc:
        emit_json({"ok": False, "error": str(exc)})
        return

    html_text = raw_bytes.decode(charset, errors="replace")
    parser = TextExtractor()
    parser.feed(html_text)
    parser.close()

    content = parser.text
    truncated = len(content) > max_chars
    if truncated:
        content = content[:max_chars]

    emit_json(
        {
            "ok": True,
            "url": final_url,
            "title": parser.title,
            "content": content,
            "truncated": truncated,
        }
    )


def main() -> None:
    parser = JsonArgumentParser(description="Web search and fetch helper for IsraShell")
    subparsers = parser.add_subparsers(dest="command", required=True)

    search_parser = subparsers.add_parser("search", help="Search the web via ddgr")
    search_parser.add_argument("query", help="Search query")
    search_parser.add_argument("--limit", type=int, default=5, help="Max results (1..10)")

    fetch_parser = subparsers.add_parser("fetch", help="Fetch and extract text from a URL")
    fetch_parser.add_argument("url", help="HTTP/HTTPS URL to fetch")
    fetch_parser.add_argument("--max-chars", type=int, default=12000, help="Max content length (500..30000)")

    args = parser.parse_args()
    if args.command == "search":
        cmd_search(args.query, args.limit)
    elif args.command == "fetch":
        cmd_fetch(args.url, args.max_chars)


if __name__ == "__main__":
    main()

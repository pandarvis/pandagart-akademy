"""Serve the Godot Web export for a solo test over the local network."""

import argparse
from functools import partial
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from io import BytesIO
from pathlib import Path
from urllib.parse import urlsplit


def preview_page(export_dir: Path) -> bytes:
    html = (export_dir / "index.html").read_text(encoding="utf-8")
    engine = "const engine = new Engine(GODOT_CONFIG);"
    checks = "threads: GODOT_THREADS_ENABLED,\n\t});"
    if not all(token in html for token in (engine, checks, "const GODOT_THREADS_ENABLED = false;")):
        raise ValueError("Export the Godot Web preset with the default HTML shell and threads disabled.")

    # HTTP is a development fallback. Let the browser enforce its usual rules for
    # secure APIs, and use the silent driver when AudioWorklet is unavailable.
    html = html.replace(engine, 'if (!window.isSecureContext) GODOT_CONFIG.args.push("--audio-driver", "Dummy");\n' + engine)
    html = html.replace(checks, checks[:-1] + '.filter(feature => window.isSecureContext || !feature.startsWith("Secure Context"));')
    return html.encode("utf-8")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bind", default="127.0.0.1", help="PC address on the local network")
    parser.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()
    export_dir = Path(__file__).resolve().parent.parent / "build" / "web"
    try:
        html = preview_page(export_dir)
    except (OSError, ValueError) as error:
        parser.error(str(error))

    class PreviewHandler(SimpleHTTPRequestHandler):
        def send_head(self):
            if urlsplit(self.path).path not in {"/", "/index.html", "/apercu.html"}:
                return super().send_head()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(html)))
            self.end_headers()
            return BytesIO(html)

    handler = partial(PreviewHandler, directory=export_dir)
    with ThreadingHTTPServer((args.bind, args.port), handler) as server:
        print(f"Pandagart preview: http://{args.bind}:{server.server_port}/", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()

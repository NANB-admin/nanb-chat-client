"""Gives every long-cached file of a Flutter web build a content-versioned name.

Flutter names its big files the same in every build (main.dart.js, canvaskit/,
our nanb_mls.js + CoreCrypto wasm). Served with a one-year `immutable` cache,
a browser that had them kept running OLD code under a NEW flutter_bootstrap.js
after a deploy -> black screen at chat.nanb.link (Firefox honours `immutable`
strictly). After this runs, those files carry their content hash (canvaskit:
the engine revision) in the name, so a deploy changes their URLs and only the
small no-cache entry files (index.html, flutter_bootstrap.js) decide which
version loads.

Usage (after `flutter build web --release --no-web-resources-cdn`):
    python -I tool/web_cache_bust.py build/web
Run it ONCE per build; a second run fails loudly instead of double-renaming.
Deploy steps: nanb-server/deploy/web-client.md section 3.
"""

import hashlib
import re
import shutil
import sys
from pathlib import Path


def fail(message: str) -> None:
    sys.exit(f"web_cache_bust: {message}")


def short_hash(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()[:12]


def read(path: Path) -> str:
    # Bytes in, bytes out: keeps the build's own line endings untouched.
    return path.read_bytes().decode("utf-8")


def write(path: Path, text: str) -> None:
    path.write_bytes(text.encode("utf-8"))


def replace_once(text: str, old: str, new: str, where: str) -> str:
    count = text.count(old)
    if count != 1:
        fail(f"expected exactly one {old!r} in {where}, found {count}")
    return text.replace(old, new)


VERSIONED = re.compile(
    r"^(main\.dart\.[0-9a-f]{12}\.js|nanb_mls\.[0-9a-f]{12}\.js"
    r"|core-crypto-ffi_bg\.[0-9a-f]{12}\.wasm|canvaskit-[0-9a-f]{12})$"
)


def remove_previous_output(web: Path) -> None:
    # `flutter build web` overwrites but never deletes, so an earlier run's
    # versioned files are still here; they would collide or be uploaded again.
    for path in web.iterdir():
        if VERSIONED.match(path.name):
            shutil.rmtree(path) if path.is_dir() else path.unlink()


def version_canvaskit(web: Path, bootstrap: str) -> str:
    match = re.search(r'"engineRevision":"([0-9a-f]+)"', bootstrap)
    if not match:
        fail("no engineRevision in flutter_bootstrap.js")
    source = web / "canvaskit"
    if not source.is_dir():
        fail("build/web/canvaskit is missing (already versioned?)")
    folder = f"canvaskit-{match.group(1)[:12]}"
    source.rename(web / folder)
    return replace_once(
        bootstrap,
        "_flutter.loader.load({",
        f'_flutter.loader.load({{\n  config: {{ canvasKitBaseUrl: "{folder}/" }},',
        "flutter_bootstrap.js",
    )


def version_main_js(web: Path, bootstrap: str) -> str:
    if any(web.glob("main.dart.js_*.part.js")):
        fail("deferred parts (main.dart.js_N.part.js) are not handled")
    main_js = web / "main.dart.js"
    if not main_js.is_file():
        fail("main.dart.js is missing (already versioned?)")
    name = f"main.dart.{short_hash(main_js.read_bytes())}.js"
    main_js.rename(web / name)
    return replace_once(
        bootstrap, '"mainJsPath":"main.dart.js"', f'"mainJsPath":"{name}"',
        "flutter_bootstrap.js",
    )


def version_mls(web: Path, index: str) -> str:
    wasm = web / "core-crypto-ffi_bg.wasm"
    glue = web / "nanb_mls.js"
    if not wasm.is_file() or not glue.is_file():
        fail("nanb_mls.js / core-crypto-ffi_bg.wasm missing (already versioned?)")
    wasm_name = f"core-crypto-ffi_bg.{short_hash(wasm.read_bytes())}.wasm"
    wasm.rename(web / wasm_name)

    code = read(glue)
    if "core-crypto-ffi_bg.wasm" not in code:
        fail("nanb_mls.js no longer names core-crypto-ffi_bg.wasm")
    code = code.replace("core-crypto-ffi_bg.wasm", wasm_name)
    glue_name = f"nanb_mls.{short_hash(code.encode('utf-8'))}.js"
    write(web / glue_name, code)
    glue.unlink()
    return replace_once(index, 'src="nanb_mls.js"', f'src="{glue_name}"', "index.html")


def main() -> None:
    if len(sys.argv) != 2:
        fail("usage: web_cache_bust.py <flutter web build dir>")
    web = Path(sys.argv[1])
    bootstrap_path = web / "flutter_bootstrap.js"
    index_path = web / "index.html"
    bootstrap = read(bootstrap_path)
    index = read(index_path)
    if '"mainJsPath":"main.dart.js"' not in bootstrap:
        fail("this build is already versioned; rebuild before running again")
    remove_previous_output(web)

    bootstrap = version_canvaskit(web, bootstrap)
    bootstrap = version_main_js(web, bootstrap)
    index = version_mls(web, index)

    write(bootstrap_path, bootstrap)
    write(index_path, index)
    for path in sorted(web.iterdir()):
        if VERSIONED.match(path.name):
            print(path.name)


if __name__ == "__main__":
    main()

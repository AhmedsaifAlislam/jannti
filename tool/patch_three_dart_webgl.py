#!/usr/bin/env python3
"""Apply the WebGL 2 nullable-uniform compatibility patch to the pinned pub package.

The upstream package currently calls dart:web_gl's non-nullable
getUniformLocation binding. WebGL 2 can legally return null for uniforms in
uniform blocks. On dart2js the generated non-null assertion then throws before
the renderer can finish its first frame.

This script patches only the resolved pub-cache copy used by the web preview;
it does not alter the upstream package or the Android runtime.
"""
from __future__ import annotations

import os
from pathlib import Path
import sys

PACKAGE_VERSION = "0.0.17"
PACKAGE_NAME = "three_dart_flutterflow"
UNIFORMS = Path("lib/three3d/renderers/webgl/web_gl_uniforms.dart")
JSM_PACKAGE_NAME = "three_dart_jsm_flutterflow"
JSM_PACKAGE_VERSION = "0.0.11"
GLTF_LOADER = Path("lib/three_dart_jsm/loaders/gltf/gltf_loader.dart")
GLTF_PARSER = Path("lib/three_dart_jsm/loaders/gltf/gltf_parser.dart")
OLD_NODE_REF = '    if (cache["refs"][index] <= 1) return object;'
OLD_MARK_DEFS_CALL = "return ext._markDefs != null && ext._markDefs() != null;"
NEW_MARK_DEFS_CALL = """try {
          return ext._markDefs();
        } on NoSuchMethodError {
          // JavaScript treats an absent optional extension hook as undefined;
          // Dart dynamic dispatch throws instead, so preserve the optional hook.
          return null;
        }"""

NEW_NODE_REF = """    // _markDefs is disabled in this package build, so refs may be absent.
    // Treat an untracked node as a single reference instead of null-asserting.
    final refs = cache["refs"];
    if (refs == null || refs[index] == null || refs[index] <= 1) return object;"""
OLD_PARSE_CALL = "    parser.parse(onLoad, onError);"
NEW_PARSE_CALL = """    // GLTFParser.parse is async. Forward its asynchronous failures to the
    // loader's onError callback instead of leaving the returned Future
    // unobserved (which otherwise makes callers wait until their timeout).
    parser.parse(onLoad, onError).then<void>((_) {}, onError: (Object error, StackTrace stackTrace) {
      if (onError != null) {
        onError(error);
      } else {
        print('THREE.GLTFLoader: asynchronous parse failed: $error\\n$stackTrace');
      }
    });"""

PROGRAM = Path("lib/three3d/renderers/webgl/web_gl_program.dart")

IMPORT_LINE = (
    "import 'uniform_location_stub.dart' "
    "if (dart.library.html) 'uniform_location_web.dart' as uniform_location;"
)
OLD_LOCATION = "      var addr = gl.getUniformLocation(program.program, info.name);"
NEW_LOCATION = (
    "      final dynamic addr = uniform_location.getUniformLocation("
    "gl, program.program, info.name);\n"
    "      // WebGL 2 uniform-block members have no ordinary uniform location.\n"
    "      if (addr == null) continue;"
)
OLD_LINK = "    gl.linkProgram(program);"
NEW_LINK = """    gl.linkProgram(program);

    // Do not let a failed link masquerade as a missing uniform later.
    if (gl.getProgramParameter(program, gl.LINK_STATUS) != true) {
      final programLog = gl.getProgramInfoLog(program)?.trim();
      final vertexLog = gl.getShaderInfoLog(glVertexShader.shader)?.trim();
      final fragmentLog = gl.getShaderInfoLog(glFragmentShader.shader)?.trim();

      gl.deleteShader(glVertexShader.shader);
      gl.deleteShader(glFragmentShader.shader);
      gl.deleteProgram(program);

      throw StateError(
        'three.WebGLProgram: link failed. '
        'programLog: $programLog; vertexLog: $vertexLog; '
        'fragmentLog: $fragmentLog',
      );
    }"""

STUB = """// Native platforms keep using the package's existing typed GL binding.
dynamic getUniformLocation(dynamic gl, dynamic program, String name) {
  return gl.getUniformLocation(program, name);
}
"""

WEB = """import 'dart:js_util' as js_util;

// Bypass dart:web_gl's non-nullable return assertion. WebGL 2 returns null
// for uniforms that belong to a uniform block.
dynamic getUniformLocation(dynamic gl, dynamic program, String name) {
  // The renderer receives OpenGLContextWeb, not the raw browser context.
  // Its actual dart:web_gl RenderingContext is held in the public `gl` field.
  return js_util.callMethod<Object?>(
    gl.gl,
    'getUniformLocation',
    <Object?>[program, name],
  );
}
"""


def locate_package() -> Path:
    cache = Path(os.environ.get("PUB_CACHE", Path.home() / ".pub-cache"))
    candidates = [
        cache / "hosted" / "pub.dev" / f"{PACKAGE_NAME}-{PACKAGE_VERSION}",
        cache / "hosted" / "pub.dartlang.org" / f"{PACKAGE_NAME}-{PACKAGE_VERSION}",
    ]
    for candidate in candidates:
        if (candidate / UNIFORMS).is_file() and (candidate / PROGRAM).is_file():
            return candidate
    # Some CI environments use a custom hosted-cache layout.
    matches = list(cache.glob(f"hosted/*/{PACKAGE_NAME}-{PACKAGE_VERSION}"))
    for candidate in matches:
        if (candidate / UNIFORMS).is_file() and (candidate / PROGRAM).is_file():
            return candidate
    raise FileNotFoundError(
        f"Could not find {PACKAGE_NAME} {PACKAGE_VERSION} in {cache}. "
        "Run flutter pub get before this patch step."
    )


def patch_file(path: Path, old: str, new: str, label: str) -> None:
    content = path.read_text(encoding="utf-8")
    if new in content:
        print(f"already patched: {label}")
        return
    if old not in content:
        raise RuntimeError(
            f"Unexpected {label} source in {path}; refusing an unsafe partial patch."
        )
    path.write_text(content.replace(old, new, 1), encoding="utf-8")
    print(f"patched: {label}")


def main() -> int:
    package = locate_package()
    uniforms_path = package / UNIFORMS
    program_path = package / PROGRAM

    uniforms = uniforms_path.read_text(encoding="utf-8")
    if IMPORT_LINE not in uniforms:
        marker = (
            "import 'package:three_dart_flutterflow/"
            "three3d/renderers/webgl/index.dart';"
        )
        if marker not in uniforms:
            raise RuntimeError("Could not locate the WebGL uniforms import anchor.")
        uniforms = uniforms.replace(marker, marker + "\n" + IMPORT_LINE, 1)
        uniforms_path.write_text(uniforms, encoding="utf-8")

    (uniforms_path.parent / "uniform_location_stub.dart").write_text(
        STUB, encoding="utf-8"
    )
    (uniforms_path.parent / "uniform_location_web.dart").write_text(
        WEB, encoding="utf-8"
    )

    patch_file(uniforms_path, OLD_LOCATION, NEW_LOCATION, "nullable uniform lookup")
    patch_file(program_path, OLD_LINK, NEW_LINK, "program link-status guard")
    jsm_cache = Path(os.environ.get("PUB_CACHE", Path.home() / ".pub-cache"))
    jsm_candidates = [
        jsm_cache / "hosted" / "pub.dev" / f"{JSM_PACKAGE_NAME}-{JSM_PACKAGE_VERSION}",
        jsm_cache / "hosted" / "pub.dartlang.org" / f"{JSM_PACKAGE_NAME}-{JSM_PACKAGE_VERSION}",
    ]
    jsm_package = next((p for p in jsm_candidates if (p / GLTF_LOADER).is_file()), None)
    if jsm_package is None:
        matches = list(jsm_cache.glob(f"hosted/*/{JSM_PACKAGE_NAME}-{JSM_PACKAGE_VERSION}"))
        jsm_package = next((p for p in matches if (p / GLTF_LOADER).is_file()), None)
    if jsm_package is None:
        raise FileNotFoundError(
            f"Could not find {JSM_PACKAGE_NAME} {JSM_PACKAGE_VERSION} in {jsm_cache}."
        )
    patch_file(
        jsm_package / GLTF_PARSER,
        OLD_MARK_DEFS_CALL,
        NEW_MARK_DEFS_CALL,
        "optional GLTF extension mark-defs hook",
    )
    patch_file(
        jsm_package / GLTF_PARSER,
        OLD_NODE_REF,
        NEW_NODE_REF,
        "null-safe GLTF node reference cache",
    )
    patch_file(
        jsm_package / GLTF_LOADER,
        OLD_PARSE_CALL,
        NEW_PARSE_CALL,
        "forward asynchronous GLTF parse errors",
    )
    print(f"WebGL and GLTF diagnostics patches applied to {package} and {jsm_package}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(f"WebGL compatibility patch failed: {error}", file=sys.stderr)
        raise SystemExit(1)

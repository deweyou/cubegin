# Player geometry

[![English](https://img.shields.io/badge/English-blue)](README.md) [![中文](https://img.shields.io/badge/%E4%B8%AD%E6%96%87-blue)](README_ZH.md)

`models.json` contains immutable geometry and primitive move permutations extracted
from Cubegin `79a1e4c4c5239fbcda8cccf313a81b8d7d430a97`,
`packages/player/src/puzzles`. It is declarative data, not a JavaScript runtime.

Cube geometry is generated from lattice coordinates. The default orbit for 2×2
through 7×7 is 42° yaw and 30° pitch, which keeps the two visible side faces
close in width. Pyraminx, Skewb, Megaminx and FTO geometry follows the legacy
static polyhedron adapters. The first three
reference cubing.js PuzzleGeometry (MPL-2.0 OR GPL-3.0-or-later; GPL option).
Square-1 caps and side walls share the cut-face vertices. Stickers are inset a uniform distance from the wedge edges. Clock includes physical hands, pins and case.

Rust owns move tracking, cumulative quaternion poses, Square-1 wedge exchange,
Clock orientation and interpolation. JSON output schema is versioned by
`schemaVersion: 1`. Native products can render piece geometry with their own GPU
backend, or use deterministic SVG frames. No JavaScript adapter runs in native SDKs.

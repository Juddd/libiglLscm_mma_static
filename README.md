# IsothermalPlot

[English](README.md) · [简体中文](README.zh-CN.md)

`IsothermalPlot` extends Wolfram Language's built-in `Plot3D` and
`ParametricPlot3D` with an approximate isothermal coordinate grid for regular
parameterized surfaces.

It supports the same calls used by the original local `MyFun` integration:

```wl
$Path = Prepend[$Path, "/path/to/IsothermalPlot"];
Needs["IsothermalPlot`"];

ParametricPlot3D[#, {u, 0, 2 Pi}, {v, 0, Pi},
   Mesh -> {"isothermal", 24}, PlotPoints -> 100, MeshStyle -> Thick] & /@
  {{Sin[v] Cos[u], Sin[v] Sin[u], Cos[v]},
   {3 Sin[v] Cos[u], 2 Sin[v] Sin[u], Cos[v]}}

Plot3D[#, {x, -2, 2}, {y, -2, 2}, Mesh -> {"isothermal", 24},
   BoxRatios -> Automatic, Boxed -> False, AxesOrigin -> {0, 0, 0},
   PlotPoints -> 100, MeshStyle -> Thick] & /@
  {Sin[x + y^2], x + y^2, x^2 + y^2}
```

The resulting sphere, triaxial ellipsoid, and three graph surfaces are shown
below.

![Isothermal mesh examples](examples/isothermal-showcase.png)

`Mesh -> "isothermal"` uses the default density 18. A single integer uses one
shared parameter-domain step, so `Mesh -> {"isothermal", 24}` needs no second
density value. `ParametricPlot3D` is supported with the same syntax. Its surface
expression can be either a coordinate triple or a user-defined function that
returns three coordinates, such as `inverseStere[u, v]`.

For a single periodic parameter, the package recognizes matching samples on
opposite edges and aligns the grid across the seam. A parameter boundary
that collapses to a point is drawn without mesh in the last sampling strip.
Two periodic parameters, as in a full torus, require a doubly periodic map
and currently produce a diagnostic.

Loading the package adds a rule to the two built-in symbols in the current
kernel. Ordinary plots use the original Wolfram Language definitions, and
Notebook symbol-shadowing warnings remain active. After updating from a version
that exported its own plot symbols, restart the kernel to refresh syntax
coloring. Use the bare plot names in existing notebooks.

## What is in this repository

The repository contains the LibraryLink wrapper, a minimal self-contained LSCM
implementation, the Wolfram package, and the licenses for the adapted
implementation. It does not require a checkout of libigl and does not commit a
prebuilt shared library.

Eigen is header-only. CMake first uses a local `Eigen3` installation. If none
is found, it downloads the pinned Eigen 3.4.0 source archive. No Eigen or libigl
runtime `.so`/`.dll` is loaded at runtime.

## Build

Requirements are CMake 3.16 or newer, a C++17 compiler, and Wolfram
Mathematica with its LibraryLink C header files.

Linux, with Mathematica installed in the default location:

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
```

For another Mathematica installation, pass its root:

```bash
cmake -S . -B build \
  -DWOLFRAM_INSTALLATION_DIR=/path/to/Wolfram \
  -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
```

To use a preinstalled Eigen instead of the download, pass
`-DEigen3_DIR=/path/to/eigen3/share/eigen3/cmake`.

The resulting LibraryLink module is written to
`LibraryResources/$SystemID/`. The Wolfram package selects `.so`, `.dylib`,
or `.dll` from `$OperatingSystem` and `$SystemID` automatically.

## Algorithm and attribution

The native routine solves the pinned least-squares conformal map problem used
by libigl's `igl::lscm`. The implementation keeps the cotangent Laplacian,
boundary vector-area matrix, and sparse constrained solve needed by this
wrapper. The original libigl code and copyright notices are covered by the
Mozilla Public License 2.0. Eigen is also distributed under MPL-2.0. See the
files under `licenses/`.

The wrapper exports `lscm_mma` through Wolfram LibraryLink. The Wolfram layer
samples the surface on a regular parameter grid, computes the UV map, and
passes UV coordinate functions to `MeshFunctions`.

packageFile = FileNameJoin[{DirectoryName[DirectoryName[$InputFileName]], "IsothermalPlot.wl"}];
plotSymbols = {System`Plot3D, System`ParametricPlot3D};
nativeAttributes = Attributes /@ plotSymbols;
nativeRules = DownValues /@ plotSymbols;
nativeOptions = Options /@ plotSymbols;

assert[condition_, label_] := If[!TrueQ[condition], Print["FAIL: ", label]; Exit[1]];

Get[packageFile];
assert[Context[Plot3D] === "System`" && Context[ParametricPlot3D] === "System`" &&
  Names["IsothermalPlot`Plot3D"] === {} && Names["IsothermalPlot`ParametricPlot3D"] === {},
  "plot names resolve to the system symbols without package shadowing"];

installedRules = DownValues /@ plotSymbols;
assert[(Rest /@ installedRules) === nativeRules, "native rules retain their order"];
assert[(Attributes /@ plotSymbols) === nativeAttributes && (Options /@ plotSymbols) === nativeOptions,
  "native attributes and options are preserved"];

(* Simulate updating an already-running kernel that loaded the old wrappers. *)
Quiet[Scan[Symbol, {"IsothermalPlot`Plot3D", "IsothermalPlot`ParametricPlot3D"}]];
Get[packageFile];
assert[(DownValues /@ plotSymbols) === installedRules &&
  Names["IsothermalPlot`Plot3D"] === {} && Names["IsothermalPlot`ParametricPlot3D"] === {},
  "reloading removes old symbols and installs only one dispatch per plot"];

assert[Head[Plot3D[x + y, {x, -1, 1}, {y, -1, 1}, Mesh -> None]] === Graphics3D,
  "ordinary Plot3D remains available"];
assert[Head[ParametricPlot3D[{t, t^2, t^3}, {t, -1, 1}]] === Graphics3D,
  "ordinary ParametricPlot3D curves remain available"];

meshLineCount[graphic_] := If[Head[graphic] === Graphics3D, Count[graphic, _Line, Infinity], 0];
heightDefault = Check[Plot3D[x + y^2, {x, -2, 2}, {y, -2, 2}, Mesh -> "isothermal"], $Failed];
heightDense = Check[Plot3D[x + y^2, {x, -2, 2}, {y, -2, 2}, Mesh -> {"isothermal", 24}], $Failed];
meshSpec = {"isothermal", 24};
u = 7;
v = -9;
parametricDefault = Check[ParametricPlot3D[{u, v, u + v^2}, {u, -2, 2}, {v, -2, 2}, Mesh -> "isothermal"], $Failed];
parametricDense = Check[ParametricPlot3D[{u, v, u + v^2}, {u, -2, 2}, {v, -2, 2}, {Mesh -> meshSpec}], $Failed];
assert[meshLineCount[heightDense] > meshLineCount[heightDefault] > 0, "Plot3D increases the rendered mesh density"];
assert[meshLineCount[parametricDense] > meshLineCount[parametricDefault] > 0,
  "ParametricPlot3D increases the mesh density while localizing its iterators"];


Clear[inverseStere, u, v, r];
inverseStere[u_, v_] := Module[{radiusSquared = u^2 + v^2},
  {2 u/(1 + radiusSquared), 2 v/(1 + radiusSquared), (radiusSquared - 1)/(1 + radiusSquared)}
];
r = 2;
stereographic = Check[
  ParametricPlot3D[inverseStere[u, v], {u, -r, r}, {v, -r, r}, PlotPoints -> 100,
    Mesh -> {"isothermal", 24}],
  $Failed
];
assert[Head[stereographic] === Graphics3D && meshLineCount[stereographic] > 0,
  "function-valued parametric surfaces support isothermal mesh"];

spherical = Check[
  ParametricPlot3D[{Sin[v] Cos[u], Sin[v] Sin[u], Cos[v]}, {u, 0, 2 Pi}, {v, 0, Pi},
    Mesh -> {"isothermal", 24}],
  $Failed
];
assert[Head[spherical] === Graphics3D && meshLineCount[spherical] > 0,
  "isothermal mesh handles the collapsed boundary rows at the spherical poles"];

reversedSpherical = Check[
  ParametricPlot3D[{Sin[u] Cos[v], Sin[u] Sin[v], Cos[u]}, {u, 0, Pi}, {v, 0, 2 Pi},
    Mesh -> {"isothermal", 24}],
  $Failed
];
assert[Head[reversedSpherical] === Graphics3D && meshLineCount[reversedSpherical] > 0,
  "isothermal mesh handles collapsed rows in either parameter direction"];

seamAssert[condition_, label_] := assert[condition, label];
periodicTestSurface[theta_, phi_] := With[{angle = theta + Sin[phi]/3, radius = Sin[phi] (1 + Cos[theta] Sin[phi]/6)},
  {3 radius Cos[angle], 2 radius Sin[angle], Cos[phi] + Sin[phi]^2 Sin[2 theta]/12}];
assertPeriodicSeam[meshRules_, givenFirst_, fixedRange_, otherSamples_, label_] := Module[
  {functions, levels, at, left, right, steps, delta, step, period},
  If[!ListQ[meshRules], seamAssert[False, label]; Return[]];
  functions = MeshFunctions /. meshRules;
  levels = Mesh /. meshRules;
  at[edge_, sample_] := With[{args = If[givenFirst, {edge, sample}, {sample, edge}]},
    (#[0., 0., 0., Sequence @@ args] &) /@ functions];
  left = at[First[fixedRange], #] & /@ otherSamples;
  right = at[Last[fixedRange], #] & /@ otherSamples;
  steps = Flatten[Differences /@ levels];
  If[steps === {}, seamAssert[False, label]; Return[]];
  step = First[steps];
  delta = First[right - left];
  period = Norm[delta];
  seamAssert[MatrixQ[right - left, NumericQ] && Max[Norm /@ ((# - delta) & /@ (right - left))] < 10^-8 &&
    period > 0. && Max[Abs[steps - step]] < 10^-8 && Min[Abs[delta]] < 10^-8 &&
    Abs[period/step - Round[period/step]] < 10^-8, label]
];
assertPeriodicSeam[IsothermalPlot`Private`isothermalPlotRules[{"isothermal", 24}, periodicTestSurface[u, v], {u, 0, 2 Pi}, {v, 0, Pi}, "Parametric"],
 True, {0., 2. Pi}, N[Subdivide[.3, 2.8, 24]], "isothermal joins the seam on an asymmetric closed surface"];
assertPeriodicSeam[IsothermalPlot`Private`isothermalPlotRules[{"isothermal", 24}, {2 Cos[v], 2 Sin[v], u}, {u, -1, 1}, {v, 0, 2 Pi}, "Parametric"],
 False, {0., 2. Pi}, N[Subdivide[-.9, .9, 24]], "isothermal joins the seam on a cylinder with swapped parameters"];
assertPeriodicSeam[IsothermalPlot`Private`isothermalPlotRules[{"isothermal", 24}, {Sin[v] Cos[u], Sin[v] Sin[u], Cos[v]}, {u, 0, 2 Pi}, {v, 0, Pi/2}, "Parametric"],
 True, {0., 2. Pi}, N[Subdivide[.2, 1.5, 24]], "isothermal joins the seam with one collapsed boundary"];

defaultPeriodicPlot = Check[
  ParametricPlot3D[{2 Cos[v], 2 Sin[v], u}, {u, -1, 1}, {v, 0, 2 Pi}, Mesh -> "isothermal"],
  $Failed
];
densePeriodicPlot = Check[
  ParametricPlot3D[{2 Cos[v], 2 Sin[v], u}, {u, -1, 1}, {v, 0, 2 Pi}, Mesh -> {"isothermal", 24}],
  $Failed
];
seamAssert[Head[defaultPeriodicPlot] === Graphics3D && Head[densePeriodicPlot] === Graphics3D &&
  Count[densePeriodicPlot, _Line, Infinity] > Count[defaultPeriodicPlot, _Line, Infinity] > 0,
  "periodic plots render with the requested mesh density"];


meshMethod = "isothermal";
namedMesh = Check[Plot3D[x + y, {x, -1, 1}, {y, -1, 1}, Mesh -> {meshMethod, 8}], $Failed];
assert[Head[namedMesh] === Graphics3D && Count[namedMesh, _Line, Infinity] > 0,
  "a symbol with the mesh method as its value works in a density list"];

meshEvaluations = 0;
evaluatedMesh = Check[Plot3D[x + y, {x, -1, 1}, {y, -1, 1}, Mesh -> {"isothermal", 7 + ++meshEvaluations}], $Failed];
assert[Head[evaluatedMesh] === Graphics3D && meshEvaluations === 1,
  "the effective mesh density is evaluated once"];

baseRules = Check[IsothermalPlot`Private`isothermalPlotRules[{"isothermal", 8}, {u, v, 0}, {u, -1, 1}, {v, -1, 1}, "Parametric"], $Failed];
Do[
  With[{scale = First[transform], offset = Last[transform]},
    transformedRules = Check[IsothermalPlot`Private`isothermalPlotRules[{"isothermal", 8}, scale {u, v, 0} + offset,
      {u, -1, 1}, {v, -1, 1}, "Parametric"], $Failed];
    assert[ListQ[transformedRules] && Max[Abs[Flatten[(Mesh /. transformedRules) - (Mesh /. baseRules)]]] < 10^-7,
      "scaling or translating a regular surface preserves the LSCM mesh levels"]
  ],
  {transform, {{10.^-16, {0, 0, 0}}, {1, {0, 0, 1.*^15}}}}
];

ringPlot = Check[
  ParametricPlot3D[{rho Cos[theta], rho Sin[theta], 0},
    {theta, 0, 2 Pi}, {rho, 1, 2}, Mesh -> {"isothermal", 24}],
  $Failed
];
assert[Head[ringPlot] === Graphics3D,
  "the periodic LSCM solver renders a planar annulus"];

Print["PASS"];

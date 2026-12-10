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

Print["PASS"];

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

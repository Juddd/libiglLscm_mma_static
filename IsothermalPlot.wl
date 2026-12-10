(* ::Package:: *)

(* Drop the old public wrappers when upgrading an already-loaded package. *)
If[Names["IsothermalPlot`Plot3D"] =!= {}, Remove["IsothermalPlot`Plot3D"]];
If[Names["IsothermalPlot`ParametricPlot3D"] =!= {}, Remove["IsothermalPlot`ParametricPlot3D"]];

BeginPackage["IsothermalPlot`"]

Begin["`Private`"]

solverLibraryName = "libiglLscm_mma_static" <> Switch[$OperatingSystem,
  "Windows", ".dll",
  "MacOSX", ".dylib",
  _, ".so"
];
solverPath = FileNameJoin[{DirectoryName[$InputFileName], "LibraryResources", $SystemID, solverLibraryName}];
CPLSCMFunctionCache = <||>;

CPLSCM::lib = "\:627e\:4e0d\:5230 libigl LSCM LibraryLink \:672c\:5730\:5e93\:ff1a`1`\:3002";
CPLSCM::vertices = "vertices \:5fc5\:987b\:662f\:81f3\:5c11\:5305\:542b 3 \:4e2a\:9876\:70b9\:7684 N\:00d73 \:6709\:9650\:5b9e\:6570\:77e9\:9635\:3002";
CPLSCM::faces = "faces \:5fc5\:987b\:662f\:975e\:7a7a\:7684 M\:00d73 \:6574\:6570\:77e9\:9635\:ff0c\:7d22\:5f15\:8303\:56f4\:5e94\:4e3a 1 \:5230\:9876\:70b9\:6570\:3002";
CPLSCM::pins = "pins \:5fc5\:987b\:662f\:4e92\:4e0d\:76f8\:540c\:7684\:9876\:70b9\:7d22\:5f15\:5217\:8868\:ff0c\:81f3\:5c11\:5305\:542b\:4e24\:4e2a\:8303\:56f4\:5185\:7684\:7d22\:5f15\:3002";
CPLSCM::pinUV = "pinUV \:5fc5\:987b\:662f\:4e0e pins \:7b49\:884c\:6570\:7684\:6709\:9650\:5b9e\:6570\:77e9\:9635\:ff0c\:4e14\:6709\:4e24\:5217\:3002";
CPLSCM::native = "libigl LSCM \:53c2\:6570\:5316\:5931\:8d25\:3002\:8bf7\:68c0\:67e5\:7f51\:683c\:662f\:5426\:4e3a\:6d41\:5f62\:4e14\:6ca1\:6709\:672a\:5f15\:7528\:9876\:70b9\:6216\:9000\:5316\:4e09\:89d2\:5f62\:3002";
CPLSCM::arg = "\:7528\:6cd5\:4e3a CPLSCM[vertices,faces,pins,pinUV]\:3002";

ensureCPLSCMFunction[] := Module[{key = "LSCM"},
  If[Head[Lookup[CPLSCMFunctionCache, key, None]] === LibraryFunction,
    Return[CPLSCMFunctionCache[key]]
  ];
  If[!FileExistsQ[solverPath],
    Message[CPLSCM::lib, solverPath];
    Return[$Failed]
  ];
  CPLSCMFunctionCache[key] = Quiet@Check[
    LibraryFunctionLoad[
      solverPath,
      "lscm_mma",
      {{Real, 2, "Constant"}, {Integer, 2, "Constant"}, {Integer, 1, "Constant"}, {Real, 2, "Constant"}},
      {Real, 2}
    ],
    $Failed
  ];
  If[Head[CPLSCMFunctionCache[key]] =!= LibraryFunction,
    Message[CPLSCM::native];
    Return[$Failed]
  ];
  CPLSCMFunctionCache[key]
];

CPLSCM[vertices_, faces_, pins_, pinUV_] := Module[{v, f, b, bc, fun, result},
  If[!MatrixQ[vertices, NumericQ] || Dimensions[vertices][[2]] =!= 3 || Length[vertices] < 3,
    Message[CPLSCM::vertices]; Return[$Failed]
  ];
  v = N[vertices];
  If[!FreeQ[v, Indeterminate | Infinity | -Infinity | ComplexInfinity | _DirectedInfinity],
    Message[CPLSCM::vertices]; Return[$Failed]
  ];
  If[!MatrixQ[faces, IntegerQ] || Dimensions[faces][[2]] =!= 3 || Length[faces] < 1 ||
      Min[faces] < 1 || Max[faces] > Length[v],
    Message[CPLSCM::faces]; Return[$Failed]
  ];
  If[!VectorQ[pins, IntegerQ] || Length[pins] < 2 || !DuplicateFreeQ[pins] ||
      Min[pins] < 1 || Max[pins] > Length[v],
    Message[CPLSCM::pins]; Return[$Failed]
  ];
  If[!MatrixQ[pinUV, NumericQ] || Dimensions[pinUV] =!= {Length[pins], 2},
    Message[CPLSCM::pinUV]; Return[$Failed]
  ];
  bc = N[pinUV];
  If[!FreeQ[bc, Indeterminate | Infinity | -Infinity | ComplexInfinity | _DirectedInfinity],
    Message[CPLSCM::pinUV]; Return[$Failed]
  ];
  {v, f, b, bc} = Developer`ToPackedArray /@ {v, faces, pins, bc};
  fun = ensureCPLSCMFunction[];
  If[fun === $Failed, Return[$Failed]];
  result = Quiet@Check[fun[v, f, b, bc], $Failed];
  If[result === $Failed || Dimensions[result] =!= {Length[v], 2},
    Message[CPLSCM::native]; Return[$Failed]
  ];
  result
];
CPLSCM[___] := (Message[CPLSCM::arg]; $Failed);

Options[IsothermalMesh] = {
  "SampleCount" -> 121,
  "InterpolationOrder" -> 1
};
SetAttributes[IsothermalMesh, HoldAll];

IsothermalMesh::arg = "\\:7528\\:6cd5\\:4e3a IsothermalMesh[height,{x,xmin,xmax},{y,ymin,ymax},opts]\\:3002";
IsothermalMesh::domain = "\\:53c2\\:6570\\:57df\\:5fc5\\:987b\\:662f\\:4e24\\:4e2a\\:6709\\:9650\\:5b9e\\:6570\\:7684\\:9012\\:589e\\:533a\\:95f4\\:ff0c\\:4e14\\:4e0a\\:4e0b\\:754c\\:4e0d\\:80fd\\:76f8\\:7b49\\:3002";
IsothermalMesh::sample = "\\:ff02SampleCount\\:ff02 \\:5fc5\\:987b\\:662f\\:81f3\\:5c11\\:4e3a 3 \\:7684\\:6b63\\:6574\\:6570\\:ff0c\\:6216\\:8005\\:662f\\:4e24\\:4e2a\\:8fd9\\:6837\\:7684\\:6574\\:6570\\:5217\\:8868\\:3002";
IsothermalMesh::density = "\\:ff02Density\\:ff02 \\:5fc5\\:987b\\:662f\\:6b63\\:6574\\:6570\\:ff0c\\:6216\\:8005\\:662f\\:4e24\\:4e2a\\:6b63\\:6574\\:6570\\:3002";
IsothermalMesh::order = "\\:ff02InterpolationOrder\\:ff02 \\:5fc5\\:987b\\:662f\\:6b63\\:6574\\:6570\\:ff0c\\:4e14\\:4e0d\\:80fd\\:8d85\\:8fc7\\:91c7\\:6837\\:7f51\\:683c\\:7684\\:6700\\:5c0f\\:8fb9\\:957f\\:3002";
IsothermalMesh::height = "height \\:5728\\:91c7\\:6837\\:53c2\\:6570\\:57df\\:4e0a\\:5fc5\\:987b\\:8fd4\\:56de\\:6709\\:9650\\:5b9e\\:6570\\:ff0c\\:4e0d\\:80fd\\:5305\\:542b\\:590d\\:6570\\:3001\\:65e0\\:7a77\\:6216\\:672a\\:5b9a\\:4e49\\:503c\\:3002";
IsothermalMesh::parametric = "ParametricPlot3D \\:7684\\:6bcf\\:4e2a\\:91c7\\:6837\\:503c\\:5fc5\\:987b\\:662f\\:7531 {u,v} \\:786e\\:5b9a\\:7684\\:6709\\:9650\\:5b9e\\:4e09\\:7ef4\\:5750\\:6807\\:3002";
IsothermalMesh::uv = "libigl LSCM \\:6ca1\\:6709\\:8fd4\\:56de\\:6709\\:6548\\:7684\\:65e0\\:7ffb\\:6298 UV \\:53c2\\:6570\\:5316\\:ff0c\\:8bf7\\:68c0\\:67e5\\:7f51\\:683c\\:62d3\\:6251\\:3001\\:91c7\\:6837\\:6570\\:6216\\:9000\\:5316\\:4e09\\:89d2\\:5f62\\:3002";

isothermalMeshFiniteRealQ[value_] :=
  TrueQ[
    NumericQ[value] &&
      Im[N[value]] == 0 &&
      Abs[N[value]] < Infinity
  ];

isothermalMeshSampleCount[value_] :=
  Which[
    IntegerQ[value] && value >= 3,
      {value, value},
    MatchQ[value, {_Integer, _Integer}] && Min[value] >= 3,
      value,
    True,
      $Failed
  ];

isothermalMeshDensity[value_] :=
  Which[
    IntegerQ[value] && value >= 1,
      {value, value},
    MatchQ[value, {_Integer, _Integer}] && Min[value] >= 1,
      value,
    True,
      $Failed
  ];

isothermalMeshLevels[values_, count_Integer] :=
  Most@Rest@Subdivide[Min[values], Max[values], count + 1];

isothermalMeshEqualStepLevels[uv_, count_Integer] := Module[{ranges, spans, step, lineCounts},
  ranges = MinMax /@ Transpose[uv];
  spans = (Last[#] - First[#] &) /@ ranges;
  step = Max[spans]/(count + 1);
  lineCounts = (Clip[Floor[#/step], {1, count}] &) /@ spans;
  MapThread[Function[{range, lineCount}, Mean[range] + step (Range[lineCount] - (lineCount + 1)/2)],
    {ranges, lineCounts}]
];

isothermalMeshBuildFaces[{nx_Integer, ny_Integer}] :=
  Module[{indices, lowerLeft, lowerRight, upperRight, upperLeft},
    indices = ArrayReshape[Range[nx ny], {nx, ny}];
    lowerLeft = Flatten[indices[[1 ;; -2, 1 ;; -2]]];
    lowerRight = Flatten[indices[[2 ;;, 1 ;; -2]]];
    upperRight = Flatten[indices[[2 ;;, 2 ;;]]];
    upperLeft = Flatten[indices[[1 ;; -2, 2 ;;]]];
    Developer`ToPackedArray@Join[
      Transpose[{lowerLeft, lowerRight, upperRight}],
      Transpose[{lowerLeft, upperRight, upperLeft}]
    ]
  ];

isothermalMeshSolverData[vertices_, {nx_Integer, ny_Integer}] := Module[
  {indexMap = Range[nx ny], scale, tolerance, lines, uniqueIndices, compactMap,
   faces, compactFaces, validFaces},
  scale = Max[1., Max[Norm /@ vertices]];
  tolerance = 100 $MachineEpsilon scale;
  lines = Join[
    Table[(i - 1) ny + Range[ny], {i, nx}],
    Table[Range[j, nx ny, ny], {j, ny}]
  ];
  Do[
    If[Max[Norm /@ ((# - First[vertices[[line]]]) & /@ vertices[[line]])] <= tolerance,
      indexMap[[line]] = First[line]
    ],
    {line, lines}
  ];
  uniqueIndices = DeleteDuplicates[indexMap];
  compactMap = AssociationThread[uniqueIndices, Range[Length[uniqueIndices]]];
  indexMap = Lookup[compactMap, indexMap];
  faces = isothermalMeshBuildFaces[{nx, ny}];
  compactFaces = indexMap[[#]] & /@ faces;
  validFaces = Select[compactFaces, DuplicateFreeQ];
  <|
    "Vertices" -> vertices[[uniqueIndices]],
    "Faces" -> validFaces,
    "IndexMap" -> indexMap,
    "PinIndices" -> indexMap[[{1, nx ny}]]
  |>
];

isothermalMeshSignedAreas[uv_, faces_] :=
  Module[{faceUV = (uv[[#]] & /@ faces)},
    (faceUV[[All, 2, 1]] - faceUV[[All, 1, 1]]) (faceUV[[All, 3, 2]] - faceUV[[All, 1, 2]]) -
      (faceUV[[All, 2, 2]] - faceUV[[All, 1, 2]]) (faceUV[[All, 3, 1]] - faceUV[[All, 1, 1]])
  ];

isothermalMeshObjectFromVertices[
  vertices_,
  sampleCount_,
  domain_,
  interpolationOrder_,
  coordinateMode_
] := Module[
  {solverData, faces, solverUV, uv, signedAreas, nonzeroAreas, xiGrid, etaGrid, xi, eta,
   xiLevels, etaLevels, assoc},
  solverData = isothermalMeshSolverData[vertices, sampleCount];
  faces = solverData["Faces"];
  solverUV = CPLSCM[solverData["Vertices"], faces, solverData["PinIndices"], {{0., 0.}, {1., 1.}}];
  If[solverUV === $Failed || !MatrixQ[solverUV, isothermalMeshFiniteRealQ],
    Message[IsothermalMesh::uv];
    Return[$Failed]
  ];
  signedAreas = isothermalMeshSignedAreas[solverUV, faces];
  nonzeroAreas = Select[signedAreas, Abs[#] > 100 $MachineEpsilon &];
  Which[
    nonzeroAreas =!= {} && Min[nonzeroAreas] > 0.,
      Null,
    nonzeroAreas =!= {} && Max[nonzeroAreas] < 0.,
      solverUV[[All, 1]] = -solverUV[[All, 1]],
    True,
      Message[IsothermalMesh::uv];
      Return[$Failed]
  ];
  uv = solverUV[[solverData["IndexMap"]]];
  xiGrid = Partition[uv[[All, 1]], sampleCount[[2]]];
  etaGrid = Partition[uv[[All, 2]], sampleCount[[2]]];
  xi = ListInterpolation[xiGrid, domain, InterpolationOrder -> interpolationOrder];
  eta = ListInterpolation[etaGrid, domain, InterpolationOrder -> interpolationOrder];
  xiLevels = isothermalMeshLevels[uv[[All, 1]], 18];
  etaLevels = isothermalMeshLevels[uv[[All, 2]], 18];
  assoc = <|
    "UV" -> uv,
    "Xi" -> xi,
    "Eta" -> eta,
    "XiLevels" -> xiLevels,
    "EtaLevels" -> etaLevels,
    "Domain" -> domain,
    "SampleCount" -> sampleCount,
    "Density" -> {18, 18},
    "InterpolationOrder" -> interpolationOrder,
    "CoordinateMode" -> coordinateMode
  |>;
  isothermalMeshObject[assoc]
];

IsothermalMesh[
  height_,
  {x_Symbol, xmin_?NumericQ, xmax_?NumericQ},
  {y_Symbol, ymin_?NumericQ, ymax_?NumericQ},
  OptionsPattern[]
] := Module[
  {
    sampleCount, interpolationOrder, xs, ys, heightFunction, heightValues, vertices
  },
  If[SameQ[x, y],
    Message[IsothermalMesh::arg];
    Return[$Failed]
  ];
  If[
    !And @@ (isothermalMeshFiniteRealQ /@ {xmin, xmax, ymin, ymax}) ||
      !(xmin < xmax && ymin < ymax),
    Message[IsothermalMesh::domain];
    Return[$Failed]
  ];
  sampleCount = isothermalMeshSampleCount[OptionValue["SampleCount"]];
  If[sampleCount === $Failed,
    Message[IsothermalMesh::sample];
    Return[$Failed]
  ];
  interpolationOrder = OptionValue["InterpolationOrder"];
  If[
    !IntegerQ[interpolationOrder] ||
      interpolationOrder < 1 ||
      interpolationOrder > Min[sampleCount - 1],
    Message[IsothermalMesh::order];
    Return[$Failed]
  ];
  {xs, ys} = N /@ {
      Subdivide[xmin, xmax, sampleCount[[1]] - 1],
      Subdivide[ymin, ymax, sampleCount[[2]] - 1]
    };
  heightFunction = Function[{x, y}, height];
  heightValues = Quiet@Check[
    Table[
      N[heightFunction[xx, yy]],
      {xx, xs},
      {yy, ys}
    ],
    $Failed
  ];
  If[
    heightValues === $Failed ||
      !MatrixQ[heightValues, isothermalMeshFiniteRealQ],
    Message[IsothermalMesh::height];
    Return[$Failed]
  ];
  vertices = Developer`ToPackedArray @ Flatten[
      Table[{xs[[i]], ys[[j]], heightValues[[i, j]]},
        {i, Length[xs]},
        {j, Length[ys]}],
      1
    ];
  isothermalMeshObjectFromVertices[
    vertices,
    sampleCount,
    {{xmin, xmax}, {ymin, ymax}},
    interpolationOrder,
    "Cartesian"
  ]
];

IsothermalMesh[___] := (Message[IsothermalMesh::arg]; $Failed);

Options[isothermalMeshParametric] = Options[IsothermalMesh];
SetAttributes[isothermalMeshParametric, HoldAll];

isothermalMeshParametric[
  parametric_,
  {u_Symbol, umin_?NumericQ, umax_?NumericQ},
  {v_Symbol, vmin_?NumericQ, vmax_?NumericQ},
  OptionsPattern[]
] := Module[
  {sampleCount, interpolationOrder, us, vs, parametricFunction, vertices},
  If[SameQ[u, v],
    Message[IsothermalMesh::arg];
    Return[$Failed]
  ];
  If[
    !And @@ (isothermalMeshFiniteRealQ /@ {umin, umax, vmin, vmax}) ||
      !(umin < umax && vmin < vmax),
    Message[IsothermalMesh::domain];
    Return[$Failed]
  ];
  sampleCount = isothermalMeshSampleCount[OptionValue["SampleCount"]];
  If[sampleCount === $Failed,
    Message[IsothermalMesh::sample];
    Return[$Failed]
  ];
  interpolationOrder = OptionValue["InterpolationOrder"];
  If[
    !IntegerQ[interpolationOrder] ||
      interpolationOrder < 1 ||
      interpolationOrder > Min[sampleCount - 1],
    Message[IsothermalMesh::order];
    Return[$Failed]
  ];
  {us, vs} = N /@ {
      Subdivide[umin, umax, sampleCount[[1]] - 1],
      Subdivide[vmin, vmax, sampleCount[[2]] - 1]
    };
  parametricFunction = Function[{u, v}, parametric];
  vertices = Quiet@Check[
    Developer`ToPackedArray @ Flatten[
      Table[N[parametricFunction[uu, vv]],
        {uu, us},
        {vv, vs}],
      1
    ],
    $Failed
  ];
  If[!isothermalMeshParametricSamplesQ[vertices, sampleCount],
    Message[IsothermalMesh::parametric];
    Return[$Failed]
  ];
  isothermalMeshObjectFromVertices[
    vertices,
    sampleCount,
    {{umin, umax}, {vmin, vmax}},
    interpolationOrder,
    "Parametric"
  ]
];

isothermalMeshParametric[___] := (Message[IsothermalMesh::arg]; $Failed);

isothermalMeshParametricSamplesQ[vertices_, sampleCount_] :=
  vertices =!= $Failed &&
    Dimensions[vertices] === {Times @@ sampleCount, 3} &&
    MatrixQ[vertices, isothermalMeshFiniteRealQ];

isothermalMeshMeshRuleList[object_isothermalMeshObject, densityValue_] :=
  Module[{density = isothermalMeshDensity[densityValue], levels, functions},
    If[density === $Failed,
      Message[IsothermalMesh::density];
      Return[{Mesh -> $Failed}]
    ];
    levels = Which[
      IntegerQ[densityValue],
        isothermalMeshEqualStepLevels[object[[1, "UV"]], densityValue],
      density === object[[1, "Density"]],
        {object[[1, "XiLevels"]], object[[1, "EtaLevels"]]},
      True, {
        isothermalMeshLevels[object[[1, "UV", All, 1]], density[[1]]],
        isothermalMeshLevels[object[[1, "UV", All, 2]], density[[2]]]
      }
    ];
    functions = If[object[[1, "CoordinateMode"]] === "Parametric",
      {
        Function[{xx, yy, zz, uu, vv}, object[[1, "Xi"]][uu, vv]],
        Function[{xx, yy, zz, uu, vv}, object[[1, "Eta"]][uu, vv]]
      },
      {
        Function[{xx, yy, zz}, object[[1, "Xi"]][xx, yy]],
        Function[{xx, yy, zz}, object[[1, "Eta"]][xx, yy]]
      }
    ];
    {
      Mesh -> levels,
      MeshFunctions -> functions
    }
  ];

SetAttributes[isothermalPlotRules, HoldAll];
isothermalPlotRules[spec_, function_, firstRange_, secondRange_, coordinateMode_] := Module[{density, object},
  density = If[StringQ[spec], 18, spec[[2]]];
  If[isothermalMeshDensity[density] === $Failed, Message[IsothermalMesh::density]; Return[$Failed]];
  object = If[coordinateMode === "Cartesian",
    IsothermalMesh[function, firstRange, secondRange],
    isothermalMeshParametric[function, firstRange, secondRange]
  ];
  If[object === $Failed, Return[$Failed]];
  isothermalMeshMeshRuleList[object, density]
];

(* Inspect the effective Mesh value without evaluating ordinary plot options. *)
isothermalHeldMeshSpecQ[held_] := Module[{spec = held},
  spec = Replace[spec, HoldComplete[value_Symbol] :> Replace[HoldComplete[value], OwnValues[value], {1}]];
  MatchQ[spec, HoldComplete["isothermal" | {"isothermal", _}]]
];

SetAttributes[isothermalPlotDispatch, HoldAll];
isothermalPlotDispatch[plot_Symbol, coordinateMode_, function_, firstRange_, secondRange_, spec_, options___] :=
  Module[{meshSpec = spec, meshRules, remainingOptions},
    meshRules = isothermalPlotRules[meshSpec, function, firstRange, secondRange, coordinateMode];
    If[meshRules === $Failed, Return[$Failed]];
    remainingOptions = DeleteCases[Flatten[{options}], (Rule | RuleDelayed)[Mesh | MeshFunctions, _]];
    plot[function, firstRange, secondRange, Evaluate[Sequence @@ Join[remainingOptions, meshRules]]]
  ];

isothermalPlotInstall[plot_Symbol, coordinateMode_, functionPattern_] :=
  Module[{attributes = Attributes[plot], nativeRules, dispatchRule},
    (* Reading Attributes first loads the native definitions on a fresh kernel. *)
    nativeRules = Select[DownValues[plot], FreeQ[#, isothermalPlotDispatch] &];
    dispatchRule = HoldPattern[
      plot[function : functionPattern, firstRange : {_Symbol, _, _}, secondRange : {_Symbol, _, _},
        options : OptionsPattern[plot]] /;
          isothermalHeldMeshSpecQ[OptionValue[plot, Unevaluated[{options}], Mesh, HoldComplete]]
    ] :> isothermalPlotDispatch[plot, coordinateMode, function, firstRange, secondRange,
      OptionValue[plot, Unevaluated[{options}], Mesh], options];
    AbortProtect[
      Unprotect[plot];
      (* The native catch-all must follow the special mesh rule. *)
      DownValues[plot] = Prepend[nativeRules, dispatchRule];
      If[MemberQ[attributes, Protected], Protect[plot]]
    ]
  ];

isothermalPlotInstall[System`Plot3D, "Cartesian", _];
isothermalPlotInstall[System`ParametricPlot3D, "Parametric", _];

End[]
EndPackage[]

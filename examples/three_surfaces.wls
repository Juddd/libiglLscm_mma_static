packageDirectory = DirectoryName[DirectoryName[$InputFileName]];
$Path = Prepend[$Path, packageDirectory];
Needs["IsothermalPlot`"];

Plot3D[x + y^2, {x, -2, 2}, {y, -2, 2}, Mesh -> {"isothermal", 24},
  BoxRatios -> Automatic, Boxed -> False, AxesOrigin -> {0, 0, 0}, PlotPoints -> 100]

Plot3D[x^2 + y^2, {x, -2, 2}, {y, -2, 2}, Mesh -> {"isothermal", 24},
  BoxRatios -> Automatic, Boxed -> False, AxesOrigin -> {0, 0, 0}, PlotPoints -> 100]

Plot3D[Sin[x + y^2], {x, -2, 2}, {y, -2, 2}, Mesh -> {"isothermal", 24},
  BoxRatios -> Automatic, Boxed -> False, AxesOrigin -> {0, 0, 0}, PlotPoints -> 100]

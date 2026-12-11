# IsothermalPlot

[English](README.md) · **简体中文**

`IsothermalPlot` 为 Wolfram Language 的 `Plot3D` 和 `ParametricPlot3D` 提供
`Mesh -> "isothermal"`，用于在规则参数化曲面上绘制近似等温坐标网格。

## 使用示例

先完成 LibraryLink 模块的 CMake 构建，再在 Mathematica 中加载包：

```wl
$Path = Prepend[$Path, "/path/to/IsothermalPlot"];
Needs["IsothermalPlot`"];
```

然后可以直接绘制球面、三轴椭球面以及三个图形曲面：

```wl
ParametricPlot3D[#, {u, 0, 2 Pi}, {v, 0, Pi},
   Mesh -> {"isothermal", 24}, PlotPoints -> 100, MeshStyle -> Thick] & /@
  {{Sin[v] Cos[u], Sin[v] Sin[u], Cos[v]},
   {3 Sin[v] Cos[u], 2 Sin[v] Sin[u], Cos[v]}}

Plot3D[#, {x, -2, 2}, {y, -2, 2}, Mesh -> {"isothermal", 24},
   BoxRatios -> Automatic, Boxed -> False, AxesOrigin -> {0, 0, 0},
   PlotPoints -> 100, MeshStyle -> Thick] & /@
  {Sin[x + y^2], x + y^2, x^2 + y^2}
```

下面是球面、三轴椭球面以及三个图形曲面的实际效果。

![等温网格示例](examples/isothermal-showcase.png)

`Mesh -> "isothermal"` 使用默认密度 18。指定一个整数时，程序在计算得到的
参数域中使用统一步长，因此 `Mesh -> {"isothermal", 24}` 不需要再提供第二个
密度值。`ParametricPlot3D` 支持相同的语法。曲面表达式既可以直接写成坐标三元组，
也可以调用返回三个坐标的自定义函数，例如 `inverseStere[u, v]`。

当某一参数方向的首尾边逐点重合时，包自动使网格跨接缝对齐。
若参数边界收拢为一点，紧邻该点的一条采样带只画曲面。
完整环面等具有两个周期方向的输入目前会给出诊断。

加载包会在当前内核中为两个系统内置绘图符号添加一条规则。普通绘图使用
Wolfram Language 原有的定义，Notebook 的符号遮蔽提示照常工作。从导出同名符号的
旧版升级后，重启内核可刷新语法着色。已有 Notebook 可以直接使用两个绘图函数名。

## 项目内容

仓库包含 LibraryLink 封装、运行 LSCM 所需的精简自包含实现、Wolfram 包以及
相关许可证文件。项目不需要完整的 libigl 源码树，也不提交预编译的共享库。

Eigen 是只包含头文件的库。CMake 会先查找本机的 `Eigen3`。如果找不到，CMake
会下载固定版本 Eigen 3.4.0。运行时不会加载 Eigen 或 libigl 的 `.so`、`.dll`
文件。

## 构建

构建要求为 CMake 3.16 或更新版本、支持 C++17 的编译器，以及带有 LibraryLink
C 头文件的 Wolfram Mathematica。

如果 Mathematica 安装在默认位置，可以在 Linux 上执行：

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
```

如果 Mathematica 安装在其他位置，请指定安装目录：

```bash
cmake -S . -B build \
  -DWOLFRAM_INSTALLATION_DIR=/path/to/Wolfram \
  -DCMAKE_BUILD_TYPE=Release
cmake --build build --parallel
```

如果希望使用本机已经安装的 Eigen，而不是自动下载，可以指定：

```bash
-DEigen3_DIR=/path/to/eigen3/share/eigen3/cmake
```

生成的 LibraryLink 模块会写入 `LibraryResources/$SystemID/`。Wolfram 包会根据
`$OperatingSystem` 和 `$SystemID` 自动选择 `.so`、`.dylib` 或 `.dll`。

## 算法与许可

原生程序求解的是 libigl `igl::lscm` 所使用的带固定点最小二乘共形映射问题。
当前实现保留了本封装所需的余切 Laplace 矩阵、边界向量面积矩阵和稀疏约束求解。
改编代码及其版权声明遵循 Mozilla Public License 2.0。Eigen 同样遵循 MPL-2.0。
完整许可和归属信息请查看 `licenses/` 目录。

原生封装通过 Wolfram LibraryLink 导出 `lscm_mma`。Wolfram 层在规则参数网格上
采样曲面，计算 UV 映射，并将 UV 坐标函数传递给 `MeshFunctions`。

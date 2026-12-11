/*
 * LSCM implementation adapted from the libigl LSCM formulation.
 *
 * The original libigl source is distributed under the Mozilla Public License
 * Version 2.0. See licenses/MPL-2.0.txt and licenses/libigl-MPL2.txt.
 * This file contains the minimal implementation required by this wrapper.
 */

#include "WolframLibrary.h"
#include "periodic_lscm.h"

#include <Eigen/Dense>
#include <Eigen/Sparse>
#include <Eigen/SparseCholesky>

#include <algorithm>
#include <cmath>
#include <limits>
#include <map>
#include <new>
#include <unordered_set>
#include <utility>
#include <vector>

namespace {

using SparseMatrix = Eigen::SparseMatrix<double>;
using Triplet = Eigen::Triplet<double>;

int read_real_matrix(
    WolframLibraryData libData,
    MTensor tensor,
    mint minimum_rows,
    mint expected_columns,
    Eigen::MatrixXd* result) {
  if (tensor == nullptr || libData->MTensor_getType(tensor) != MType_Real ||
      libData->MTensor_getRank(tensor) != 2) {
    return LIBRARY_TYPE_ERROR;
  }

  mint const* dimensions = libData->MTensor_getDimensions(tensor);
  if (dimensions == nullptr || dimensions[0] < minimum_rows ||
      dimensions[1] != expected_columns ||
      dimensions[0] > std::numeric_limits<int>::max()) {
    return LIBRARY_DIMENSION_ERROR;
  }

  double const* values = libData->MTensor_getRealData(tensor);
  if (values == nullptr) {
    return LIBRARY_FUNCTION_ERROR;
  }

  result->resize(static_cast<Eigen::Index>(dimensions[0]),
                 static_cast<Eigen::Index>(dimensions[1]));
  for (mint row = 0; row < dimensions[0]; ++row) {
    for (mint column = 0; column < dimensions[1]; ++column) {
      double const value = values[row * dimensions[1] + column];
      if (!std::isfinite(value)) {
        return LIBRARY_NUMERICAL_ERROR;
      }
      (*result)(row, column) = value;
    }
  }
  return LIBRARY_NO_ERROR;
}

int read_faces(
    WolframLibraryData libData,
    MTensor tensor,
    mint vertex_count,
    Eigen::MatrixXi* result) {
  if (tensor == nullptr || libData->MTensor_getType(tensor) != MType_Integer ||
      libData->MTensor_getRank(tensor) != 2) {
    return LIBRARY_TYPE_ERROR;
  }

  mint const* dimensions = libData->MTensor_getDimensions(tensor);
  if (dimensions == nullptr || dimensions[0] < 1 || dimensions[1] != 3 ||
      dimensions[0] > std::numeric_limits<int>::max()) {
    return LIBRARY_DIMENSION_ERROR;
  }

  mint const* values = libData->MTensor_getIntegerData(tensor);
  if (values == nullptr) {
    return LIBRARY_FUNCTION_ERROR;
  }

  result->resize(static_cast<Eigen::Index>(dimensions[0]), 3);
  for (mint row = 0; row < dimensions[0]; ++row) {
    for (mint column = 0; column < 3; ++column) {
      mint const index = values[row * 3 + column];
      if (index < 1 || index > vertex_count) {
        return LIBRARY_DIMENSION_ERROR;
      }
      (*result)(row, column) = static_cast<int>(index - 1);
    }
  }
  return LIBRARY_NO_ERROR;
}

int read_pins(
    WolframLibraryData libData,
    MTensor tensor,
    mint vertex_count,
    Eigen::VectorXi* result) {
  if (tensor == nullptr || libData->MTensor_getType(tensor) != MType_Integer ||
      libData->MTensor_getRank(tensor) != 1) {
    return LIBRARY_TYPE_ERROR;
  }

  mint const* dimensions = libData->MTensor_getDimensions(tensor);
  if (dimensions == nullptr || dimensions[0] < 2 ||
      dimensions[0] > std::numeric_limits<int>::max()) {
    return LIBRARY_DIMENSION_ERROR;
  }

  mint const* values = libData->MTensor_getIntegerData(tensor);
  if (values == nullptr) {
    return LIBRARY_FUNCTION_ERROR;
  }

  std::unordered_set<mint> unique_indices;
  result->resize(static_cast<Eigen::Index>(dimensions[0]));
  for (mint row = 0; row < dimensions[0]; ++row) {
    mint const index = values[row];
    if (index < 1 || index > vertex_count ||
        !unique_indices.insert(index).second) {
      return LIBRARY_DIMENSION_ERROR;
    }
    (*result)(row) = static_cast<int>(index - 1);
  }
  return LIBRARY_NO_ERROR;
}

bool add_triangle_cotangents(
    Eigen::MatrixXd const& vertices,
    Eigen::MatrixXi const& faces,
    SparseMatrix* laplacian) {
  int const vertex_count = static_cast<int>(vertices.rows());
  std::vector<Triplet> terms;
  terms.reserve(static_cast<std::size_t>(faces.rows()) * 12);

  for (Eigen::Index face = 0; face < faces.rows(); ++face) {
    int const a = faces(face, 0);
    int const b = faces(face, 1);
    int const c = faces(face, 2);

    Eigen::Vector3d const ab = vertices.row(b) - vertices.row(a);
    Eigen::Vector3d const ac = vertices.row(c) - vertices.row(a);
    Eigen::Vector3d const bc = vertices.row(c) - vertices.row(b);

    double const double_area = ab.cross(ac).norm();
    if (!(double_area > 0.0) || !std::isfinite(double_area)) {
      return false;
    }

    double const l2_ab = ab.squaredNorm();
    double const l2_ac = ac.squaredNorm();
    double const l2_bc = bc.squaredNorm();

    // Each value is one half of the cotangent at the opposite vertex.
    double const cot_a = (l2_ab + l2_ac - l2_bc) / (4.0 * double_area);
    double const cot_b = (l2_bc + l2_ab - l2_ac) / (4.0 * double_area);
    double const cot_c = (l2_ac + l2_bc - l2_ab) / (4.0 * double_area);

    auto add_edge = [&terms](int first, int second, double weight) {
      terms.emplace_back(first, second, weight);
      terms.emplace_back(second, first, weight);
      terms.emplace_back(first, first, -weight);
      terms.emplace_back(second, second, -weight);
    };
    add_edge(b, c, cot_a);
    add_edge(c, a, cot_b);
    add_edge(a, b, cot_c);

  }

  laplacian->resize(vertex_count, vertex_count);
  laplacian->setFromTriplets(terms.begin(), terms.end());
  return true;
}

bool add_boundary_vector_area(
    Eigen::MatrixXi const& faces,
    int vertex_count,
    double factor,
    std::vector<Triplet>* terms) {
  // boundary_facets in libigl keeps the orientation of an edge that occurs
  // exactly once. Reproduce that convention without importing the rest of
  // libigl.
  std::map<std::pair<int, int>, std::vector<std::pair<int, int>>> occurrences;
  for (Eigen::Index face = 0; face < faces.rows(); ++face) {
    int const v0 = faces(face, 0);
    int const v1 = faces(face, 1);
    int const v2 = faces(face, 2);
    for (auto edge : {std::pair<int, int>{v1, v2},
                      std::pair<int, int>{v2, v0},
                      std::pair<int, int>{v0, v1}}) {
      std::pair<int, int> key{std::min(edge.first, edge.second),
                              std::max(edge.first, edge.second)};
      occurrences[key].push_back(edge);
    }
  }

  for (auto const& [key, edge_list] : occurrences) {
    if (edge_list.size() != 1) {
      continue;
    }
    int const i = edge_list.front().first;
    int const j = edge_list.front().second;
    terms->emplace_back(i + vertex_count, j, factor * -0.25);
    terms->emplace_back(j, i + vertex_count, factor * -0.25);
    terms->emplace_back(i, j + vertex_count, factor * 0.25);
    terms->emplace_back(j + vertex_count, i, factor * 0.25);
  }
  return true;
}

SparseMatrix sparse_submatrix(
    SparseMatrix const& matrix,
    Eigen::VectorXi const& rows,
    Eigen::VectorXi const& columns) {
  std::vector<int> row_map(static_cast<std::size_t>(matrix.rows()), -1);
  std::vector<int> column_map(static_cast<std::size_t>(matrix.cols()), -1);
  for (Eigen::Index i = 0; i < rows.size(); ++i) {
    row_map[static_cast<std::size_t>(rows(i))] = static_cast<int>(i);
  }
  for (Eigen::Index i = 0; i < columns.size(); ++i) {
    column_map[static_cast<std::size_t>(columns(i))] = static_cast<int>(i);
  }
  std::vector<Triplet> terms;
  for (int column = 0; column < matrix.outerSize(); ++column) {
    int const mapped_column = column_map[static_cast<std::size_t>(column)];
    if (mapped_column < 0) {
      continue;
    }
    for (SparseMatrix::InnerIterator it(matrix, column); it; ++it) {
      int const mapped_row = row_map[static_cast<std::size_t>(it.row())];
      if (mapped_row >= 0) {
        terms.emplace_back(mapped_row, mapped_column, it.value());
      }
    }
  }
  SparseMatrix result(rows.size(), columns.size());
  result.setFromTriplets(terms.begin(), terms.end());
  return result;
}

bool build_lscm_hessian(Eigen::MatrixXd const& vertices,
                        Eigen::MatrixXi const& faces,
                        SparseMatrix* hessian) {
  SparseMatrix laplacian;
  if (!add_triangle_cotangents(vertices, faces, &laplacian)) {
    return false;
  }

  int const vertex_count = static_cast<int>(vertices.rows());
  std::vector<Triplet> q_terms;
  q_terms.reserve(static_cast<std::size_t>(laplacian.nonZeros()) * 2 +
                  static_cast<std::size_t>(faces.rows()) * 4);
  for (int column = 0; column < laplacian.outerSize(); ++column) {
    for (SparseMatrix::InnerIterator it(laplacian, column); it; ++it) {
      q_terms.emplace_back(it.row(), it.col(), -it.value());
      q_terms.emplace_back(vertex_count + it.row(),
                           vertex_count + it.col(), -it.value());
    }
  }
  // Q = -diag(L,L) - 2 A, where A is the boundary vector-area matrix.
  if (!add_boundary_vector_area(faces, vertex_count, -2.0, &q_terms)) {
    return false;
  }

  hessian->resize(2 * vertex_count, 2 * vertex_count);
  hessian->setFromTriplets(q_terms.begin(), q_terms.end());
  return true;
}

bool solve_lscm(
    Eigen::MatrixXd const& vertices,
    Eigen::MatrixXi const& faces,
    Eigen::VectorXi const& pins,
    Eigen::MatrixXd const& pin_uv,
    Eigen::MatrixXd* uv) {
  if (vertices.rows() > std::numeric_limits<int>::max() / 2 ||
      pins.size() < 2 || pin_uv.rows() != pins.size() ||
      pin_uv.cols() != 2) {
    return false;
  }

  const int vertex_count = static_cast<int>(vertices.rows());
  SparseMatrix q;
  if (!build_lscm_hessian(vertices, faces, &q)) {
    return false;
  }

  Eigen::VectorXi known(2 * pins.size());
  Eigen::VectorXd values(2 * pins.size());
  for (Eigen::Index index = 0; index < pins.size(); ++index) {
    known(index) = pins(index);
    known(pins.size() + index) = vertex_count + pins(index);
    values(index) = pin_uv(index, 0);
    values(pins.size() + index) = pin_uv(index, 1);
  }

  std::vector<int> is_known(static_cast<std::size_t>(2 * vertex_count), 0);
  for (Eigen::Index index = 0; index < known.size(); ++index) {
    is_known[static_cast<std::size_t>(known(index))] = 1;
  }

  Eigen::VectorXi unknown(2 * vertex_count - known.size());
  Eigen::Index unknown_index = 0;
  for (int index = 0; index < 2 * vertex_count; ++index) {
    if (!is_known[static_cast<std::size_t>(index)]) {
      unknown(unknown_index++) = index;
    }
  }

  Eigen::VectorXd solution(2 * vertex_count);
  for (Eigen::Index index = 0; index < known.size(); ++index) {
    solution(known(index)) = values(index);
  }
  if (unknown.size() > 0) {
    SparseMatrix const reduced = sparse_submatrix(q, unknown, unknown);
    SparseMatrix const coupling = sparse_submatrix(q, unknown, known);
    Eigen::SimplicialLLT<SparseMatrix> factorization(0.5 * reduced);
    if (factorization.info() != Eigen::Success) {
      return false;
    }
    Eigen::VectorXd const free_uv = factorization.solve(-0.5 * (coupling * values));
    if (factorization.info() != Eigen::Success || !free_uv.allFinite()) {
      return false;
    }
    for (Eigen::Index index = 0; index < unknown.size(); ++index) {
      solution(unknown(index)) = free_uv(index);
    }
  }

  uv->resize(vertex_count, 2);
  uv->col(0) = solution.head(vertex_count);
  uv->col(1) = solution.tail(vertex_count);
  return true;
}

int write_uv_tensor(
    WolframLibraryData libData,
    Eigen::MatrixXd const& uv,
    MTensor* output) {
  mint dimensions[2] = {static_cast<mint>(uv.rows()), 2};
  int const error = libData->MTensor_new(MType_Real, 2, dimensions, output);
  if (error != LIBRARY_NO_ERROR) {
    return error;
  }

  double* values = libData->MTensor_getRealData(*output);
  if (values == nullptr) {
    libData->MTensor_free(*output);
    return LIBRARY_MEMORY_ERROR;
  }

  for (Eigen::Index row = 0; row < uv.rows(); ++row) {
    values[row * 2] = uv(row, 0);
    values[row * 2 + 1] = uv(row, 1);
  }
  return LIBRARY_NO_ERROR;
}

}  // namespace

extern "C" {

DLLEXPORT mint WolframLibrary_getVersion(void) { return WolframLibraryVersion; }

DLLEXPORT int WolframLibrary_initialize(WolframLibraryData) {
  return LIBRARY_NO_ERROR;
}

DLLEXPORT void WolframLibrary_uninitialize(WolframLibraryData) {}

DLLEXPORT int lscm_mma(WolframLibraryData libData,
                       mint argument_count,
                       MArgument* arguments,
                       MArgument result) {
  if (argument_count != 4) {
    return LIBRARY_FUNCTION_ERROR;
  }

  try {
    Eigen::MatrixXd vertices;
    int error = read_real_matrix(
        libData, MArgument_getMTensor(arguments[0]), 3, 3, &vertices);
    if (error != LIBRARY_NO_ERROR) {
      return error;
    }

    Eigen::MatrixXi faces;
    error = read_faces(libData,
                       MArgument_getMTensor(arguments[1]),
                       static_cast<mint>(vertices.rows()),
                       &faces);
    if (error != LIBRARY_NO_ERROR) {
      return error;
    }

    Eigen::VectorXi pins;
    error = read_pins(libData,
                      MArgument_getMTensor(arguments[2]),
                      static_cast<mint>(vertices.rows()),
                      &pins);
    if (error != LIBRARY_NO_ERROR) {
      return error;
    }

    Eigen::MatrixXd pin_uv;
    error = read_real_matrix(
        libData,
        MArgument_getMTensor(arguments[3]),
        static_cast<mint>(pins.size()),
        2,
        &pin_uv);
    if (error != LIBRARY_NO_ERROR || pin_uv.rows() != pins.size()) {
      return error == LIBRARY_NO_ERROR ? LIBRARY_DIMENSION_ERROR : error;
    }

    Eigen::MatrixXd uv;
    if (!solve_lscm(vertices, faces, pins, pin_uv, &uv)) {
      return LIBRARY_NUMERICAL_ERROR;
    }

    MTensor output = nullptr;
    error = write_uv_tensor(libData, uv, &output);
    if (error != LIBRARY_NO_ERROR) {
      return error;
    }
    MArgument_setMTensor(result, output);
    return LIBRARY_NO_ERROR;
  } catch (std::bad_alloc const&) {
    return LIBRARY_MEMORY_ERROR;
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }
}


DLLEXPORT int lscm_periodic_mma(WolframLibraryData libData,
                                mint argument_count,
                                MArgument* arguments,
                                MArgument result) {
  if (argument_count != 3) {
    return LIBRARY_FUNCTION_ERROR;
  }
  try {
    Eigen::MatrixXd vertices;
    int error = read_real_matrix(
        libData, MArgument_getMTensor(arguments[0]), 8, 3, &vertices);
    if (error != LIBRARY_NO_ERROR) {
      return error;
    }
    const mint row_size = MArgument_getInteger(arguments[2]);
    if (row_size < 2 || row_size > vertices.rows() / 4 ||
        vertices.rows() % row_size != 0 ||
        vertices.rows() > std::numeric_limits<int>::max() / 2) {
      return LIBRARY_DIMENSION_ERROR;
    }
    Eigen::MatrixXi faces;
    error = read_faces(libData, MArgument_getMTensor(arguments[1]),
                       static_cast<mint>(vertices.rows()), &faces);
    if (error != LIBRARY_NO_ERROR) {
      return error;
    }
    Eigen::SparseMatrix<double> hessian;
    if (!build_lscm_hessian(vertices, faces, &hessian)) {
      return LIBRARY_NUMERICAL_ERROR;
    }
    Eigen::MatrixXd uv;
    if (!solve_periodic_lscm(hessian, static_cast<int>(row_size), &uv)) {
      return LIBRARY_NUMERICAL_ERROR;
    }
    MTensor output = nullptr;
    error = write_uv_tensor(libData, uv, &output);
    if (error == LIBRARY_NO_ERROR) {
      MArgument_setMTensor(result, output);
    }
    return error;
  } catch (std::bad_alloc const&) {
    return LIBRARY_MEMORY_ERROR;
  } catch (...) {
    return LIBRARY_FUNCTION_ERROR;
  }
}

}  // extern "C"

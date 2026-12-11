#pragma once

#include <Eigen/Dense>
#include <Eigen/Sparse>
#include <Eigen/SparseCholesky>

#include <algorithm>
#include <cmath>
#include <vector>

namespace {

// The last parameter row duplicates the first, with a unit shift in eta.
// Fix one vertex to remove the two translation null modes.
bool solve_periodic_lscm(Eigen::SparseMatrix<double> const& hessian,
                         int row_size,
                         Eigen::MatrixXd* uv) {
  using Sparse = Eigen::SparseMatrix<double>;
  const int vertex_count = static_cast<int>(hessian.rows() / 2);
  const int unique_count = vertex_count - row_size;
  const int free_count = 2 * (unique_count - 1);
  std::vector<Eigen::Triplet<double>> entries;
  entries.reserve(2 * vertex_count);
  Eigen::VectorXd shift = Eigen::VectorXd::Zero(2 * vertex_count);
  shift.tail(row_size).setOnes();
  for (int vertex = 0; vertex < vertex_count; ++vertex) {
    const int representative = vertex < unique_count ? vertex : vertex - unique_count;
    if (representative != 0) {
      entries.emplace_back(vertex, representative - 1, 1.);
      entries.emplace_back(vertex_count + vertex, unique_count + representative - 2, 1.);
    }
  }
  Sparse reduction(2 * vertex_count, free_count);
  reduction.setFromTriplets(entries.begin(), entries.end());
  Sparse reduced_hessian = reduction.transpose() * hessian * reduction;
  // Periodic charts can be poorly scaled on a thin annulus.  Round-off may
  // turn an otherwise positive semidefinite reduced Hessian into a matrix
  // that LLT rejects.  A scale-aware diagonal regularization only fixes the
  // numerical gauge and is negligible relative to the LSCM energy.
  double diagonal_scale = 0.0;
  for (int column = 0; column < reduced_hessian.outerSize(); ++column) {
    for (Sparse::InnerIterator it(reduced_hessian, column); it; ++it) {
      if (it.row() == it.col()) {
        diagonal_scale = std::max(diagonal_scale, std::abs(it.value()));
      }
    }
  }
  if (!(diagonal_scale > 0.0) || !std::isfinite(diagonal_scale)) {
    return false;
  }
  reduced_hessian.diagonal().array() += diagonal_scale * 1.0e-12;
  Eigen::SimplicialLLT<Sparse> factorization(reduced_hessian);
  if (factorization.info() != Eigen::Success) {
    return false;
  }
  const Eigen::VectorXd free_uv = factorization.solve(-(reduction.transpose() * (hessian * shift)));
  if (factorization.info() != Eigen::Success || !free_uv.allFinite()) {
    return false;
  }
  const Eigen::VectorXd solution = reduction * free_uv + shift;
  uv->resize(vertex_count, 2);
  uv->col(0) = solution.head(vertex_count);
  uv->col(1) = solution.tail(vertex_count);
  return true;
}

}  // namespace

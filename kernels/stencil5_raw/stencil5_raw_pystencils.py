"""pystencils-sfg generator script for the five-point stencil over a row-major rows x cols grid.

Run by CMake (see cmake/pystencils.cmake and kernels/CMakeLists.txt), which compiles the
two generated files, stencil5_raw_pystencils.hpp and stencil5_raw_pystencils.cpp, into
kernels_pystencils. The generated header declares

    namespace psb_generated
    {
        void stencil5_raw(double *dst, const double *src, std::size_t rows, std::size_t cols,
                          double c_center, double c_neighbor);
    }

and kernels/stencil5_raw/pystencils.cpp, the hand-written wrapper, calls it. Keep the two in sync.

The only script option is --target, see kernels/pystencils_common.py, which also holds the
configuration shared by all kernels.

Contract implemented (see kernels/stencil5_raw/stencil5_raw.hpp): every interior point
(1 <= i < rows - 1, 1 <= j < cols - 1) gets
c_center * src(i, j) + c_neighbor * ((src(i - 1, j) + src(i + 1, j)) + (src(i, j - 1) + src(i, j + 1))),
nothing else is written; one ghost layer (ghost_layers=1) keeps the kernel off the boundary.
"""

import sys
from pathlib import Path

# The shared module lives in the parent directory (kernels/).
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import pystencils as ps
import pystencils_common as common
from pystencilssfg import SourceFileGenerator

PROG = Path(__file__).name

# keep_unknown_argv: the options that CMake passes through SCRIPT_ARGS end up in
# sfg.context.argv, with pystencils-sfg's own options already stripped.
with SourceFileGenerator(common.make_sfg_config(), keep_unknown_argv=True) as sfg:
    args = common.parse_args(PROG, sfg.context.argv)
    target = common.resolve_target(PROG, args.target)
    print(f"{PROG}: pystencils target {target}", file=sys.stderr)

    # Coordinate 0 is the row, coordinate 1 the column (contiguous): src[di, dj] is the
    # neighbour di rows and dj columns away.
    src, dst = ps.fields("src, dst: double[2D]")
    c_center_symbol = ps.TypedSymbol("c_center", "double")
    c_neighbor_symbol = ps.TypedSymbol("c_neighbor", "double")
    assignment = ps.Assignment(
        dst[0, 0],
        c_center_symbol * src[0, 0]
        + c_neighbor_symbol * ((src[-1, 0] + src[1, 0]) + (src[0, -1] + src[0, 1])),
    )

    # The vectorizer emits a SIMD loop over each row segment and a scalar remainder loop.
    stencil5_kernel = sfg.kernels.create(
        assignment, "stencil5_raw_kernel", common.make_kernel_config(target, ghost_layers=1)
    )

    # Same parameters as kernels::stencil5_raw, see common.ContiguousArray.
    dst_ptr = sfg.var("dst", "double *")
    src_ptr = sfg.var("src", "const double *")
    rows = sfg.var("rows", common.SIZE_T())
    cols = sfg.var("cols", common.SIZE_T())
    c_center = common.kernel_scalar_param(stencil5_kernel, "c_center")
    c_neighbor = common.kernel_scalar_param(stencil5_kernel, "c_neighbor")

    sfg.function("stencil5_raw").params(dst_ptr, src_ptr, rows, cols, c_center, c_neighbor)(
        sfg.map_field(dst, common.ContiguousArray(dst_ptr, rows, cols)),
        sfg.map_field(src, common.ContiguousArray(src_ptr, rows, cols)),
        sfg.call(stencil5_kernel),
    )

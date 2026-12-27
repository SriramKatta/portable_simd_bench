"""pystencils-sfg generator script for the STREAM triad kernel, dst[i] = a[i] + scalar * b[i] over double.

Run by CMake (see cmake/pystencils.cmake and kernels/CMakeLists.txt), which compiles the
two generated files, triad_pystencils.hpp and triad_pystencils.cpp, into kernels_pystencils.
The generated header declares

    namespace psb_generated
    {
        void triad(double *dst, const double *a, const double *b, double scalar, std::size_t n);
    }

and kernels/stream/triad/pystencils.cpp, the hand-written wrapper, calls it. Keep the two in sync.

The scalar is a typed pystencils symbol of type double and a by-value parameter of the generated function.

The only script option is --target, see kernels/pystencils_common.py, which also holds the
configuration shared by all kernels.

Contract implemented (see kernels/stream/triad/triad.hpp): dst[i] = a[i] + scalar * b[i] for every element of [0, n), with no
alignment assumption on any pointer and any n, including 0.
"""

import sys
from pathlib import Path

# The shared module lives two directories up (kernels/).
sys.path.insert(0, str(Path(__file__).resolve().parents[2]))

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

    a, b, dst = ps.fields("a, b, dst: double[1D]")
    scalar_symbol = ps.TypedSymbol("scalar", "double")
    assignment = ps.Assignment(dst(0), a(0) + scalar_symbol * b(0))

    # The vectorizer emits a SIMD loop over the largest multiple of the vector width and
    # a scalar loop for the remainder.
    triad_kernel = sfg.kernels.create(assignment, "triad_kernel", common.make_kernel_config(target))

    # Same (pointers..., n) parameters as kernels::triad, see common.ContiguousArray.
    dst_ptr = sfg.var("dst", "double *")
    a_ptr = sfg.var("a", "const double *")
    b_ptr = sfg.var("b", "const double *")
    scalar = common.kernel_scalar_param(triad_kernel, "scalar")
    n = sfg.var("n", common.SIZE_T())

    sfg.function("triad").params(dst_ptr, a_ptr, b_ptr, scalar, n)(
        sfg.map_field(dst, common.ContiguousArray(dst_ptr, n)),
        sfg.map_field(a, common.ContiguousArray(a_ptr, n)),
        sfg.map_field(b, common.ContiguousArray(b_ptr, n)),
        sfg.call(triad_kernel),
    )

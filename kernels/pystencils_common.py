"""Code shared by the pystencils-sfg generator scripts, kernels/<kernel>/<kernel>_pystencils.py.

Each script puts this directory on sys.path and imports the module. It holds the namespace of
the generated code, the --target option with its resolution to a pystencils SIMD target, and
the pystencils-sfg and kernel configurations, so that the scripts differ only in the kernel.
Changing this file regenerates every kernel (kernels/CMakeLists.txt lists it as a dependency).

The only script option is --target, the pystencils SIMD target (default CurrentCPU, the most
capable vector CPU target of the machine the generator runs on). The target must match what
PSB_ARCH_FLAGS enables, because the generated intrinsics are compiled with those flags.
"""

import argparse
import sys

import pystencils as ps
from pystencilssfg import SfgConfig
from pystencilssfg.lang import AugExpr, SupportsFieldExtraction, cpptype

# Namespace of the generated code. It must differ from the backend tag
# backends::pystencils and from the repository's namespace kernels (pystencils-sfg puts
# the kernels themselves into <outer namespace>::kernels).
OUTER_NAMESPACE = "psb_generated"

# std::size_t for the element count. pystencils' own type parser only knows the C types
# (int64, uint64_t, ...), so the C++ type is declared through pystencils-sfg.
SIZE_T = cpptype("std::size_t", "<cstddef>")


class ContiguousArray(SupportsFieldExtraction):
    """A raw pointer to a contiguous row-major array and its extents, mapped onto a pystencils field.

    Passed to sfg.map_field(), it supplies the field's base pointer, its size in each
    coordinate (the extents, outermost first) and its strides (row-major: the product of the
    inner extents, 1 for the last coordinate), so the generated function can take the same
    (pointers..., extents) parameters as every other backend. ContiguousArray(ptr, n) is a 1-D
    array, ContiguousArray(ptr, rows, cols) a 2-D grid. This is the field-extraction protocol
    that pystencils-sfg's own std::span and std::mdspan mappings implement.
    """

    def __init__(self, ptr, *extents):
        self._ptr = ptr
        self._extents = extents

    def _extract_ptr(self) -> AugExpr:
        return self._ptr

    def _extract_size(self, coordinate: int) -> AugExpr | None:
        return self._extents[coordinate] if coordinate < len(self._extents) else None

    def _extract_stride(self, coordinate: int) -> AugExpr | None:
        if coordinate >= len(self._extents):
            return None
        inner = self._extents[coordinate + 1 :]
        if not inner:
            return AugExpr.format("1")
        return AugExpr.format(" * ".join(["{}"] * len(inner)), *inner)


def kernel_scalar_param(kernel, name):
    """Return the scalar parameter `name` of a kernel handle, for use in sfg.function().params().

    It must be the kernel's own parameter object: pystencils-sfg 0.3 matches function
    parameters to kernel parameters by identity, so a separately created sfg.var(name, ...)
    is reported as an extraneous free variable. pystencils makes the parameter const;
    top-level const on a by-value parameter does not change the function type.
    """
    matches = [p for p in kernel.scalar_parameters if p.name == name]
    if len(matches) != 1:
        raise ValueError(f"kernel has {len(matches)} scalar parameters named '{name}', expected 1")
    return matches[0]


# Targets worth offering. CurrentCPU is resolved below; the others are pystencils.Target members.
TARGETS = ("CurrentCPU", "X86_SSE", "X86_AVX", "X86_AVX512", "ARM_NEON")


def parse_args(prog, argv):
    parser = argparse.ArgumentParser(
        prog=prog,
        description="Generator script for a pystencils STREAM kernel.",
    )
    parser.add_argument(
        "--target",
        choices=TARGETS,
        default="CurrentCPU",
        help="pystencils SIMD target (default: %(default)s)",
    )
    return parser.parse_args(argv)


def resolve_target(prog, name):
    """Return a concrete vector CPU target; never silently fall back to scalar code."""
    if name == "CurrentCPU":
        target = ps.Target.auto_cpu()
    else:
        target = ps.Target[name]
    if not target.is_vector_cpu():
        sys.exit(
            f"{prog}: target '{name}' resolved to {target}, which is not a vector "
            "CPU target. For CurrentCPU pystencils needs py-cpuinfo; otherwise pass an explicit "
            "target with -DPSB_PYSTENCILS_TARGET=..."
        )
    return target


def make_sfg_config():
    sfg_config = SfgConfig()
    sfg_config.outer_namespace = OUTER_NAMESPACE
    return sfg_config


def make_kernel_config(target, ghost_layers=0):
    """ghost_layers: boundary layers the kernel skips in every coordinate (0: the whole field,
    1: the interior of a stencil with neighbours at distance 1)."""
    cfg = ps.CreateKernelConfig(
        target=target,
        ghost_layers=ghost_layers,
    )
    cfg.cpu.openmp.enable = False
    cfg.cpu.vectorize.enable = True
    # The innermost coordinate is contiguous, so its stride is 1. Without this assumption pystencils emits
    # strided (gather/scatter) accesses instead of packed loads and stores.
    cfg.cpu.vectorize.assume_inner_stride_one = True
    # The contract has no alignment requirement and nothing speculative is wanted.
    cfg.cpu.vectorize.assume_aligned = False
    cfg.cpu.vectorize.use_nontemporal_stores = False
    return cfg

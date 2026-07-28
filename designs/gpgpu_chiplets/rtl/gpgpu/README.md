# Generated Ventus SystemVerilog

This tree is generated from the Ventus Chisel sources and the authoritative
`ventus/src/top/parameters.scala`. Do not edit generated `.sv` files manually.

Functional partitions:

- `top/`: top-level GPU integration modules.
- `scheduler/cta/`: CTA allocation and scheduling.
- `pipeline/`: SIMT execution pipeline and control.
- `cache/l1/`: L1 instruction/data/shared-memory hierarchy.
- `cache/l2/`: L2 cache hierarchy and arbitration.
- `memory/sram/`: generated SRAM templates and arrays.
- `compute/fpu/`: floating-point implementation dependencies.
- `support/chisel/`: generated Chisel queues and arbiters.

Compile from this directory with `filelist.f`. Exact source, parameter,
generation and verification evidence plus per-partition filelists are under
`manifests/`. Cocotb is not part of this flow; the generated tree is checked
with Verilator and its C++ model backend.

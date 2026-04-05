# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Vortex is a full-stack open-source RISC-V GPGPU supporting OpenCL 1.2. It includes:
- Hardware RTL implementation (synthesizable for FPGAs)
- Multiple simulation backends (C++ simulator, RTL simulator)
- Runtime libraries and kernel support
- Comprehensive test suite

The project supports RISC-V RV32IMAF and RV64IMAFD ISAs with GPGPU extensions.

## Build System

Vortex uses a custom configure script with Make. **All builds must be done from a separate build directory**, not the source directory.

### Initial Setup

```bash
# From vortex root
mkdir build && cd build

# Configure (choose 32-bit or 64-bit)
../configure --xlen=32 --tooldir=$HOME/tools
# or for 64-bit:
../configure --xlen=64 --tooldir=$HOME/tools

# Install prebuilt toolchain (first time only)
./ci/toolchain_install.sh --all

# Source environment (REQUIRED every session)
source ./ci/toolchain_env.sh
```

### Building

```bash
# From build directory
make -s              # Build everything
make -C hw           # Build hardware only
make -C sim          # Build simulators only
make -C tests        # Build tests only
```

After modifying source-tree Makefiles or adding new directories, re-run configure without arguments to propagate changes to the build folder:

```bash
../configure
```

## Running Tests

All test execution is done from the build directory using `ci/blackbox.sh`:

```bash
# Basic usage
./ci/blackbox.sh --driver=simx --app=vecadd

# With GPU configuration
./ci/blackbox.sh --cores=2 --warps=4 --threads=4 --driver=simx --app=sgemm

# With arguments passed to the app
./ci/blackbox.sh --driver=simx --app=sgemm --args="-n10"

# With L2/L3 caches enabled
./ci/blackbox.sh --l2cache --l3cache --cores=4 --driver=simx --app=vecadd

# With debug output
./ci/blackbox.sh --app=demo --debug=3
```

Available drivers: `simx` (default, C++ simulator), `rtlsim` (Verilator RTL), `opae` (Intel FPGA), `xrt` (Xilinx FPGA).

Apps are searched under `tests/regression/` and `tests/opencl/`. Common apps: `vecadd`, `sgemm`, `demo`, `basic`, `dogfood`.

### Running Regression Suites

```bash
make -C tests/regression run-simx
make -C tests/regression run-rtlsim
make -C tests/opencl run-simx
make -C tests/opencl run-rtlsim
```

### Building and Running a Single Test

```bash
make -C tests/regression/<test-name>
./ci/blackbox.sh --driver=simx --app=<test-name>
```

## Architecture

### Hardware Hierarchy

Vortex has a configurable multi-level hierarchy:

```
GPU → Clusters → Sockets → Cores → Warps → Threads
```

- **Threads**: Smallest unit of computation (hardware threads)
- **Warps**: Group of threads executing in lockstep (SIMT)
- **Cores**: Contains multiple warps, has its own instruction/data caches and local memory
- **Sockets**: Groups cores sharing a lower-level cache
- **Clusters**: Groups of sockets sharing an L2 cache
- **GPU**: Top level, clusters share L3 cache

Configured via `hw/VX_config.toml` (default values) and overridden at runtime via blackbox.sh arguments (`--clusters`, `--cores`, `--warps`, `--threads`).

### Memory Hierarchy

- **Local Memory (LMEM)**: Per-core scratchpad (shared memory in OpenCL)
- **L1**: Per-core instruction cache (ICache) and data cache (DCache)
- **L2**: Per-cluster shared cache
- **L3**: Global shared cache across all clusters

### Key RTL Files

- `hw/rtl/Vortex.sv`: Top-level GPU module
- `hw/rtl/VX_cluster.sv`: Cluster implementation
- `hw/rtl/VX_socket.sv`: Socket implementation
- `hw/rtl/core/`: Core pipeline stages
- `hw/rtl/cache/`: Cache implementations
- `hw/rtl/fpu/`: Floating-point unit
- `hw/rtl/tcu/`: Tensor compute unit
- `hw/rtl/VX_define.vh`: Global macro definitions
- `hw/rtl/VX_gpu_pkg.sv`: GPU-wide package types

### Simulation Architecture

Each simulator in `sim/` implements the same driver interface as `runtime/`:

- **simx**: C++ cycle-approximate model (fastest, best for early development)
- **rtlsim**: Verilator-based RTL simulation (cycle-accurate)
- **opaesim**: OPAE simulation for Intel FPGA
- **xrtsim**: XRT simulation for Xilinx FPGA

The runtime in `runtime/` mirrors this structure with matching subdirectories.

### Kernel/Runtime Interface

- `kernel/`: GPU-side code (kernel library, startup code, system calls)
- `runtime/include/`: Host-side API headers (OpenCL-compatible)
- `runtime/common/`: Shared runtime utilities

## Creating New Tests

New regression tests belong in `tests/regression/<test-name>/` and need:
- `kernel.cpp`: GPU kernel code (runs on Vortex cores)
- `main.cpp`: Host CPU code (manages memory, launches kernels)
- `Makefile`: Build rules for both CPU and GPU binaries

After adding a new test directory, run `../configure` from the build directory, then build and test:

```bash
../configure
make -C tests/regression/<test-name>
./ci/blackbox.sh --driver=simx --app=<test-name>
```

## Code Style

### C++ (2-space indent, K&R braces)
- 2 spaces per indent level, no tabs
- Opening braces on same line as statement
- Spaces around binary operators, one space after keywords (`if`, `for`, `while`)
- Constructor initializer lists: each initializer on its own line, aligned under the colon
- Doxygen-style (`///`) for public API documentation
- Preprocessor directives shift left while nested code maintains indent

### Verilog/SystemVerilog
See `docs/coding_guidelines_verilog.md` for hardware-specific style rules.

A `.clang-format` file is present in the repo root for automated C++ formatting.

## Important Notes

- Always work from the **build directory**, not the source directory
- Source `./ci/toolchain_env.sh` at the start of every terminal session before using any toolchain commands
- blackbox.sh caches the last GPU configuration per driver in `blackbox.<driver>.cache`; it rebuilds the driver automatically when the config changes
- Performance counters can be enabled with `--perf=<class>` (1=pipeline, 2=memsys)
- Installation for use with external tools: `../configure --xlen=32 --tooldir=$HOME/tools --prefix=<install-path>` then `make install`

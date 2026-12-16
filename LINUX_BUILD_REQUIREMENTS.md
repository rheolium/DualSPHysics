# DualSPHysics Linux Build Requirements

## Pre-compiled Binary Requirements (ELF)

The pre-compiled Linux binaries (GenCase, PartVTK, IsoSurface, etc.) are:
- **Architecture:** ELF 64-bit LSB executable, x86-64
- **Kernel:** GNU/Linux 2.6.18+
- **Linker:** /lib64/ld-linux-x86-64.so.2
- **Compiler:** GCC 11 (for libraries)

### Shared Library Dependencies
```
libc.so.6          (glibc)
libm.so.6          (math library)
libpthread.so.0    (POSIX threads)
libdl.so.2         (dynamic linker)
libstdc++.so.6     (C++ standard library, GCC 11+)
libgcc_s.so.1      (GCC runtime)
libChronoEngine.so (provided in bin/linux/)
libdsphchrono.so   (provided in bin/linux/)
```

---

## Compilation Requirements

### Essential Build Tools
```bash
# Ubuntu/Debian
sudo apt-get update
sudo apt-get install -y \
    build-essential \
    cmake \
    g++ \
    make

# RHEL/CentOS/Rocky
sudo dnf groupinstall "Development Tools"
sudo dnf install cmake gcc-c++ make
```

### Required Libraries (CPU Build)
```bash
# Ubuntu/Debian
sudo apt-get install -y \
    libgomp1 \
    libomp-dev

# RHEL/CentOS/Rocky
sudo dnf install libgomp libgomp-devel
```

### Required Libraries (GPU Build - CUDA)
```bash
# NVIDIA CUDA Toolkit (choose version based on your GPU)
# CUDA 11.x or 12.x recommended

# Ubuntu/Debian - via NVIDIA repo
wget https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2204/x86_64/cuda-keyring_1.1-1_all.deb
sudo dpkg -i cuda-keyring_1.1-1_all.deb
sudo apt-get update
sudo apt-get install -y cuda-toolkit-12-4

# Or install specific components:
sudo apt-get install -y \
    cuda-nvcc-12-4 \
    cuda-cudart-dev-12-4 \
    cuda-crt-12-4
```

### OpenMP Support (Required for CPU parallelization)
```bash
# Ubuntu/Debian
sudo apt-get install -y libomp-dev

# RHEL/CentOS/Rocky
sudo dnf install libomp-devel
```

---

## Complete Package List

### Ubuntu/Debian (22.04 LTS recommended)
```bash
# All-in-one installation command
sudo apt-get update && sudo apt-get install -y \
    build-essential \
    cmake \
    g++ \
    make \
    git \
    libgomp1 \
    libomp-dev \
    libstdc++6 \
    cuda-toolkit-12-4
```

### RHEL/CentOS/Rocky Linux 8/9
```bash
# All-in-one installation command
sudo dnf groupinstall -y "Development Tools"
sudo dnf install -y \
    cmake \
    gcc-c++ \
    make \
    git \
    libgomp \
    libgomp-devel \
    libstdc++ \
    libstdc++-devel

# CUDA (from NVIDIA repo)
sudo dnf config-manager --add-repo https://developer.download.nvidia.com/compute/cuda/repos/rhel9/x86_64/cuda-rhel9.repo
sudo dnf install -y cuda-toolkit-12-4
```

---

## CMake Build Options

From `src/source/CMakeLists.txt`:

| Option | Default | Description |
|--------|---------|-------------|
| `ENABLE_CUDA` | ON | Enable GPU compilation |
| `ENABLE_CHRONO` | ON | Enable Chrono Engine library |
| `ENABLE_WAVEGEN` | ON | Enable WaveGen library |
| `ENABLE_MOORDYNPLUS` | ON | Enable MoorDynPlus library |

### Build Commands
```bash
cd src/source
mkdir build && cd build

# CPU only
cmake .. -DENABLE_CUDA=OFF
make -j$(nproc)

# CPU + GPU
cmake .. -DENABLE_CUDA=ON
make -j$(nproc)

# Minimal build (no optional libraries)
cmake .. -DENABLE_CUDA=OFF -DENABLE_CHRONO=OFF -DENABLE_WAVEGEN=OFF -DENABLE_MOORDYNPLUS=OFF
make -j$(nproc)
```

---

## CUDA Compatibility

| CUDA Version | Supported Compute Capabilities |
|--------------|-------------------------------|
| < 7.5 | sm_20 |
| 7.5 - 9.0 | sm_20, sm_30, sm_35, sm_37, sm_50, sm_52 |
| 9.1 - 10.x | sm_30, sm_35, sm_50, sm_52, sm_61, sm_70 |
| 11.x | sm_35, sm_50, sm_52, sm_61, sm_70, sm_75, sm_80 |
| 12.x+ | sm_61, sm_70, sm_75, sm_80, sm_86, sm_89, sm_90 |

The 12.x default does **not** include `sm_120` (RTX 50xx / Blackwell). For those GPUs use CUDA 12.8+ and pass the architecture explicitly:

```bash
cmake .. -DENABLE_CUDA=ON -DCMAKE_CUDA_ARCHITECTURES="61;70;75;80;86;89;90;120"
```

The executables are named `DualSPHysics6.0_linux64` (GPU) and `DualSPHysics6.0CPU_linux64` (CPU).

---

## Linked Static Libraries (Provided)

Located in `src/lib/linux_gcc/`:
- `libjwavegen_64.a` - WaveGen library
- `libChronoEngine.so` - Chrono Engine
- `libdsphchrono.so` - DualSPHysics Chrono interface

Note: MoorDynPlus is built from source via CMake subdirectory.

---

## Minimum System Requirements

- **OS:** Linux kernel 2.6.18+ (Ubuntu 18.04+, RHEL/CentOS 7+)
- **Architecture:** x86_64
- **Compiler:** GCC 7+ (GCC 11 recommended for library compatibility)
- **CMake:** 3.0+
- **CUDA:** 7.5+ for GPU builds (11.x/12.x recommended)
- **GPU:** NVIDIA GPU with compute capability 3.5+ (for CUDA 11+)

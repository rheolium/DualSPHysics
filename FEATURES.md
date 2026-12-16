# DualSPHysics Custom Features

These features are maintained on the rheolium fork, merged onto **DualSPHysics v6.0**. See [Notes for DualSPHysics v6](#notes-for-dualsphysics-v6) for case-file changes needed after moving from v5.4.

This document describes custom features added to DualSPHysics for specialized simulation applications.

---

## 1. Age-Dependent Curing Viscosity Model

### Overview

The curing viscosity model simulates materials (such as adhesives, resins, or polymers) that increase in viscosity over time after injection. This is essential for simulating dispensing processes where the material properties change as the material cures.

### Physics

Each particle stores its injection time, the simulation time when it entered the domain. The kinematic viscosity grows linearly with the particle's age, up to a cap:

```
age = current_time - injection_time
nu(age) = min(nu0 + CuringK * age, CuringNuMax)
```

`nu0` is the case's `Visco` value. For fluid-fluid pairs the two particles' viscosities are combined with a harmonic mean; for fluid-boundary pairs the fluid particle's viscosity is used.

### XML Configuration

The model is switched on by two keys in `<execution><parameters>`. It needs laminar viscosity (`ViscoTreatment` = `LAM`, or the old numeric `2`/`3`); artificial viscosity is rejected.

```xml
<parameter key="ViscoTreatment" value="LAM" />
<parameter key="Turbulence" value="SPS" comment="optional; numeric ViscoTreatment=2 implies SPS" />
<parameter key="Visco" value="0.003488" comment="Initial kinematic viscosity nu0 (m2/s)" />
<parameter key="CuringK" value="0.001395" comment="Viscosity increase rate (m2/s per s)" />
<parameter key="CuringNuMax" value="0.01744" comment="Maximum viscosity (m2/s)" />
```

### Parameters

| Parameter | Description |
|-----------|-------------|
| `Visco` | Initial kinematic viscosity `nu0` (m²/s) at age 0. |
| `CuringK` | Linear increase rate of viscosity with age (m²/s per second). |
| `CuringNuMax` | Upper limit of viscosity (m²/s). |

The model is active only when both `CuringK > 0` and `CuringNuMax > 0`. Otherwise the run uses constant `Visco`.

### Implementation Details

- Each particle stores an `InjectionTime` value, saved to the `.bi4` output as the `InjectionTime` array (use `PartVTK -vars:+InjectionTime`)
- For regular inlet zones, injection time is set when the particle is created
- For nozzle zones (see below), injection time is set when the particle first receives velocity
- The run log prints `CuringViscosity` settings in the configuration summary

### Source Files Modified

#### Core Viscosity Implementation
| File | Changes |
|------|---------|
| `src/source/JSphCpu.h` | Added `InjectionTime_c` array declaration |
| `src/source/JSphCpu.cpp` | InjectionTime array allocation, initialization, and cleanup |
| `src/source/JSphGpu.h` | Added `InjectionTime_c` (CPU) and `InjectionTime_g` (GPU) array declarations |
| `src/source/JSphGpu.cpp` | InjectionTime array allocation, GPU memory management, and host-device transfers |

#### Simulation Integration
| File | Changes |
|------|---------|
| `src/source/JSphCpuSingle.cpp` | InjectionTime initialization (`Memset`), sorting during cell division, saving to VTK output |
| `src/source/JSphGpuSingle.cpp` | InjectionTime initialization, GPU sorting during cell division, copying to host for VTK output |

#### GPU Kernels
| File | Changes |
|------|---------|
| `src/source/JSphGpu_ker.cu` | Age-dependent viscosity calculation in interaction kernels |
| `src/source/JSphGpu_ker.h` | Updated kernel function declarations with InjectionTime parameters |

#### Inlet/Outlet Integration
| File | Changes |
|------|---------|
| `src/source/JSphInOut.cpp` | Injection time initialization for new inlet particles |
| `src/source/JSphCpuSingle_InOut.cpp` | Pass InjectionTime to inlet compute functions, initial particle setup |
| `src/source/JSphGpuSingle_InOut.cpp` | Pass InjectionTime to GPU inlet compute functions, initial particle setup |
| `src/source/JSphGpu_InOut_iker.cu` | GPU kernels updated to set injection time for new particles |
| `src/source/JSphGpu_InOut_iker.h` | Updated kernel declarations with injection time parameters |

---

## 2. Moving Nozzle Inlet (Spatial Filtering)

### Overview

The moving nozzle feature enables simulation of robotic dispensing processes where material is injected through a nozzle that follows a programmed trajectory. Instead of creating multiple discrete inlet zones, a single large inlet zone covers the entire dispense area, but particles only receive velocity when they are within the nozzle's active region.

### Use Case

- Robot adhesive dispensing along a path
- 3D printing simulations
- Automated sealant application
- Any process where a moving dispenser follows a trajectory

### XML Configuration

The nozzle is configured within an inlet zone's `<imposevelocity>` section:

**Circle nozzle:**
```xml
<imposevelocity mode="0">
    <nozzle file="trajectory.csv" shape="circle" diameter="0.010"/>
</imposevelocity>
```

**Square nozzle:**
```xml
<imposevelocity mode="0">
    <nozzle file="trajectory.csv" shape="square" size="0.010"/>
</imposevelocity>
```

**Rectangle nozzle:**
```xml
<imposevelocity mode="0">
    <nozzle file="trajectory.csv" shape="rectangle" width="0.012" height="0.006"/>
</imposevelocity>
```

### Parameters

| Parameter | Description |
|-----------|-------------|
| `file` | Path to CSV trajectory file (relative to case directory) |
| `shape` | Nozzle shape: `circle`, `square`, or `rectangle` |
| `diameter` | Diameter for circle shape (meters) |
| `size` | Side length for square shape (meters) |
| `width` | Width (X-direction) for rectangle shape (meters) |
| `height` | Height (Y-direction) for rectangle shape (meters) |

### Trajectory File Format

The trajectory CSV file defines the nozzle position and velocity over time. Format is space-separated with 5 columns:

```
#time x y z velocity
0.0 0.00 0.00 0.145 0.955
0.5 0.10 0.00 0.145 1.000
1.0 0.10 0.05 0.145 0.800
1.5 0.10 0.05 0.145 0.000
2.0 0.15 0.05 0.145 0.900
```

| Column | Description |
|--------|-------------|
| time | Simulation time (seconds) |
| x | Nozzle X position (meters) |
| y | Nozzle Y position (meters) |
| z | Nozzle Z position (meters) |
| velocity | Injection velocity magnitude (m/s) |

**Notes:**
- Values are linearly interpolated between time points
- Setting `velocity=0` stops injection (useful for retractions or dwell times)
- The trajectory file must have at least 2 time points
- Position defines the nozzle center; filtering is done in the XY plane

### How It Works

1. A single inlet zone covers the entire potential dispense area
2. At each timestep, the nozzle position and velocity are interpolated from the trajectory
3. For each inlet particle, the distance from the nozzle center is calculated in the XY plane
4. Particles within the nozzle shape receive the specified velocity; others receive zero velocity
5. With curing viscosity enabled, injection time is only set when particles first receive velocity

### Shape Filtering

**Circle:** Particles where `sqrt(dx² + dy²) <= radius` receive velocity

**Square:** Particles where `|dx| <= half_size AND |dy| <= half_size` receive velocity

**Rectangle:** Particles where `|dx| <= half_width AND |dy| <= half_height` receive velocity

### Integration with Curing Viscosity

When both features are enabled:
- Inlet particles in nozzle zones are created with `injection_time = -1` (unset)
- When the nozzle reaches a particle and applies velocity, `injection_time` is set to the current simulation time
- This ensures particles only "start curing" when they actually receive material from the nozzle
- Particles the nozzle hasn't reached yet remain with `injection_time = -1` and don't age

### Example Setup

```xml
<inout>
    <inoutzone>
        <zone2d comment="Large zone covering entire dispense path">
            <particles mkfluid="0" direction="bottom" layers="4"/>
            <circle radius="0.10" point="0.05 0 0.15"/>
        </zone2d>
        <imposevelocity mode="0" comment="Fixed velocity mode">
            <nozzle file="robot_path.csv" shape="circle" diameter="0.008"/>
        </imposevelocity>
        <imposerhop mode="2"/>
        <imposezsurf mode="1" zbottom="0.10"/>
    </inoutzone>
</inout>
```

### Source Files Modified

#### Definitions and Enums
| File | Changes |
|------|---------|
| `src/source/JSphInOutDef.h` | Added `InVelP_Nozzle=0x23` velocity profile enum value; Added `TpInNozzleShape` enum (`InNozzle_Circle`, `InNozzle_Square`, `InNozzle_Rectangle`) |

#### Nozzle Velocity Core Implementation
| File | Changes |
|------|---------|
| `src/source/JSphInOutVel.h` | Added nozzle member variables (`NozzleTrajectory`, `NozzleShape`, `NozzleSize1/2`, `NozzleHalfSize1/2`, `CurrentNozzlePos`, `CurrentNozzleVel`); Added method declarations (`LoadNozzleTrajectory`, `UpdateNozzleData`, getters) |
| `src/source/JSphInOutVel.cpp` | XML parsing for `<nozzle>` element; `LoadNozzleTrajectory()` using JLinearValue for CSV loading; `UpdateNozzleData()` for trajectory interpolation; `UpdateSpecialVelCpu()` with nozzle shape filtering and injection time; `UpdateSpecialVelGpu()` calling GPU kernel; `GetConfig()` output for nozzle settings; `CalculateVelMinMax()` case for nozzle |

#### Zone Configuration
| File | Changes |
|------|---------|
| `src/source/JSphInOutZone.h` | Added `Use_NozzleProfile()` method; Updated `Use_SpecialProfile()` to include nozzle |
| `src/source/JSphInOutZone.cpp` | Velocity profile encoding mask updated to handle `InVelP_Nozzle`; Validation for nozzle with inlet-only mode |

#### Inlet/Outlet Management
| File | Changes |
|------|---------|
| `src/source/JSphInOut.h` | Added `GetNozzleZoneMask()` method declaration |
| `src/source/JSphInOut.cpp` | Implemented `GetNozzleZoneMask()` returning bitmask of nozzle zones; CPU particle creation sets `injectiontime=-1` for nozzle zones; GPU calls pass `nozzlezonemask` parameter |

#### GPU Kernels
| File | Changes |
|------|---------|
| `src/source/JSphGpu_InOut_iker.h` | Added `InOutUpdateNozzleVel()` declaration; Updated `InOutCreateNewInlet()` and `InOutFillCreate()` declarations with `nozzlezonemask` parameter |
| `src/source/JSphGpu_InOut_iker.cu` | Added `KerInOutUpdateNozzleVel` kernel with shape-based filtering and injection time; Added `InOutUpdateNozzleVel()` wrapper; Updated `KerInOutCreateNewInlet` and `KerInOutFillCreate` to set `injectiontime=-1` for nozzle zones using bitmask |

#### Simulation Integration
| File | Changes |
|------|---------|
| `src/source/JSphCpuSingle_InOut.cpp` | `InOutInit()` sets injection time for initial inlet particles based on nozzle zone mask |
| `src/source/JSphGpuSingle_InOut.cpp` | `InOutInit()` sets injection time for initial inlet particles based on nozzle zone mask; copies to GPU |

---

## 3. Inlet Zone Generator Tool

### Overview

The `generate_inlet_zone.py` script is a preprocessing tool that automatically generates an optimized inlet zone geometry from a nozzle trajectory file. Instead of manually creating a large circular or rectangular inlet zone, this tool computes a tight-fitting polygon that bounds exactly where the nozzle will dispense material.

### Benefits

- **Reduced particle count**: Fewer inactive inlet particles to manage
- **Faster simulation**: Less memory and computation for inlet zone
- **Automatic generation**: No manual geometry calculation needed

### Location

```
examples/main/02-BatteryPotting/generate_inlet_zone.py
```

### Requirements

- Python 3.6+
- `shapely` (recommended): `pip install shapely` - for tighter polygon fitting on concave paths
- `matplotlib` (optional): `pip install matplotlib` - for visualization

### Usage

```bash
python generate_inlet_zone.py --trajectory FILE --shape {circle,square,rectangle}
                              [--diameter D] [--size S] [--width W] [--height H]
                              [--buffer MARGIN] [--inlet-z Z] 
                              [--direction {bottom,top,left,right,front,back}]
                              [--mkfluid MK] [--simplify-tolerance TOL]
                              [--output FILE] [--visualize]
```

### Arguments

| Argument | Required | Description |
|----------|----------|-------------|
| `--trajectory`, `-t` | Yes | Path to trajectory CSV (space-separated: time x y z velocity) |
| `--shape`, `-s` | Yes | Nozzle shape: `circle`, `square`, or `rectangle` |
| `--diameter`, `-d` | For circle | Nozzle diameter (meters) |
| `--size` | For square | Nozzle side length (meters) |
| `--width` | For rectangle | Nozzle width in X (meters) |
| `--height` | For rectangle | Nozzle height in Y (meters) |
| `--buffer`, `-b` | No | Extra margin around path (default: 0.002 m) |
| `--inlet-z` | No | Override Z height for inlet plane (default: from trajectory) |
| `--direction` | No | Flow direction: bottom, top, left, right, front, back (default: bottom) |
| `--mkfluid` | No | mkfluid value for inlet particles (default: 10) |
| `--simplify-tolerance` | No | Polygon simplification tolerance (default: 0.001 m) |
| `--output`, `-o` | No | Output XML file (default: inlet_zone.xml) |
| `--visualize`, `-v` | No | Generate matplotlib visualization |

### Examples

**Basic usage - circular nozzle:**
```bash
python generate_inlet_zone.py --trajectory nozzle_trajectory.csv \
    --shape circle --diameter 0.020
```

**With buffer and visualization:**
```bash
python generate_inlet_zone.py --trajectory nozzle_trajectory.csv \
    --shape circle --diameter 0.020 --buffer 0.005 --visualize
```

**Rectangular nozzle with custom mkfluid:**
```bash
python generate_inlet_zone.py --trajectory nozzle_trajectory.csv \
    --shape rectangle --width 0.030 --height 0.015 \
    --mkfluid 5 --output my_inlet_zone.xml
```

### Output Format

The tool generates an XML file with two sections that must be added to your case definition:

**Part 1: Geometry Section** (add to `<geometry><commands><mainlist>`)
```xml
<!-- Domain extension markers at inlet polygon corners -->
<setmkbound mk="50" />
<drawpoint x="0.018" y="-0.032" z="0.15" />
<drawpoint x="0.122" y="-0.032" z="0.15" />
<drawpoint x="0.122" y="0.072" z="0.15" />
<drawpoint x="0.018" y="0.072" z="0.15" />

<!-- Inlet zone polygon -->
<setmkfluid mk="10" />
<drawpolygon>
    <point x="0.018" y="-0.02" z="0.145" />
    <point x="0.03" y="-0.032" z="0.145" />
    <!-- ... more points ... -->
</drawpolygon>
```

**Part 2: Inlet Zone** (add to `<special><inout>`)
```xml
<inoutzone>
    <refilling value="1" />
    <inputtreatment value="1" />
    <layers value="4" />
    <zone3d>
        <particles mkfluid="10" direction="bottom" />
    </zone3d>
    <imposevelocity mode="0">
        <nozzle file="nozzle_trajectory.csv" shape="circle" diameter="0.02" />
    </imposevelocity>
    <imposerhop mode="0" />
</inoutzone>
```

### Algorithm

The tool uses one of two algorithms depending on available dependencies:

**With Shapely (recommended):**
1. Creates a buffered shape (circle/square/rectangle) at each trajectory point
2. Unions all shapes together
3. Simplifies the resulting polygon to reduce point count
4. Handles concave paths correctly

**Without Shapely (fallback):**
1. Samples perimeter points around each nozzle position
2. Computes convex hull of all points
3. Results in a convex polygon (may be larger than necessary for concave paths)

### Integration Notes

1. **Domain extension markers**: The tool automatically includes boundary point markers at the polygon corners. These ensure the simulation domain includes the inlet zone.

2. **mkfluid conflicts**: Ensure the `--mkfluid` value doesn't conflict with other mk values in your case.

3. **Polygon vs Circle zone**: For simple rectangular trajectories, the polygon approach is more efficient. For complex curved paths, the area savings can be significant.

### Comparison Example

For a 4-position dispensing pattern (0.03 to 0.11 in X, -0.02 to 0.06 in Y):

| Zone Type | Dimensions | Area |
|-----------|------------|------|
| Circle (original) | r=0.07 m | ~0.0154 m² |
| Polygon (generated) | 104×104 mm | ~0.0108 m² |
| **Reduction** | | **~30%** |

---

## 4. Inlets with Variable Resolution (VRes)

### Overview

Upstream v6 runs each VRes subdomain as a separate simulation, and GenCase copies the whole `<inout>` block into every subdomain. Without this change every subdomain builds every inlet, so a run fails as soon as an inlet lies outside one of the subdomains.

### XML Configuration

Assign each `<inoutzone>` to the subdomain that owns it with the `vresid` attribute (the `NN` of the `_vresNN.xml` files GenCase writes; 0 is the coarsest subdomain):

```xml
<inoutzone vresid="0">
    ...
</inoutzone>
```

Without `vresid`, a zone goes to subdomain 0 and the run prints a warning. Without VRes the attribute is ignored.

### Rules

- An inlet/outlet zone must not overlap a VRes buffer. In a coarse subdomain it must lie outside the outer buffer box of every refined zone; in a refined subdomain it must lie inside that subdomain's inner box. The run stops at startup if a zone breaks this rule. The check is skipped, with a warning, for moving or rotated VRes zones.
- Inlet/outlet code never captures VRes buffer particles, and VRes never captures inlet/outlet particles.
- With curing viscosity, buffer particles take `InjectionTime` from the coupled subdomain as a kernel-weighted mean of its fluid particles, so particle age carries across resolutions. New buffer particles start at age 0 until that value is set, within the same step.

### Known Issues

- Upstream v6.0 CPU VRes runs can crash (segmentation fault) a few milliseconds into the run, with or without inlets; this happens with an unmodified upstream build too. Use the GPU executable for VRes.
- Walls inside a VRes buffer need mDBC (`Boundary=MDBC`, normals required). With DBC the run stops with "Boundary particles in the buffer region are not allowed".
- Wall particles can sit fully inside or fully outside the refined box; inside, fluid interacts with them at the fine resolution.
- GenCase writes its own `<simulationdomain>` inside `<parameters>` of each `_vresNN.xml`. A `<simulationdomain>` placed outside `<parameters>` in the `_Def.xml` is not used.

### Source Files Modified

| File | Changes |
|------|---------|
| `src/source/JSphInOut.h/.cpp`, `JSph.cpp` | `vresid` filtering of zones (`ZoneInVRes`); no inlet/outlet object in subdomains without zones |
| `src/source/DualSphDef.h` | `CODE_IsFluidVRes` macro |
| `src/source/JSphInOut.cpp`, `JSphGpu_InOut_iker.cu` | Inlet/outlet capture skips VRes particles |
| `src/source/JSphVRes.h/.cpp`, `JSphGpu_VRes_iker.cu` | VRes capture skips inlet/outlet particles; startup overlap check (`CheckInOutZones`) |
| `src/source/JSphGpu_VRes_iker.h/.cu`, `JSphGpuSingle_VRes.cpp` | GPU `InjectionTime` extrapolation and initial value for new buffer particles |
| `src/source/JSphCpu_VRes.h/.cpp`, `JSphCpuSingle_VRes.h/.cpp` | CPU `InjectionTime` extrapolation and initial value for new buffer particles |

---

## Combining Features

The nozzle, curing viscosity, and inlet zone generator are designed to work together for realistic dispensing simulations:

```xml
<!-- In <execution><parameters> -->
<parameter key="ViscoTreatment" value="LAM" />
<parameter key="Visco" value="0.001" />
<parameter key="CuringK" value="0.0005" />
<parameter key="CuringNuMax" value="0.05" />

<!-- ... -->

<inoutzone>
    <zone2d>
        <particles mkfluid="0" direction="bottom" layers="4"/>
        <circle radius="0.15" point="0.0 0 0.20"/>
    </zone2d>
    <imposevelocity mode="0">
        <nozzle file="dispense_path.csv" shape="circle" diameter="0.006"/>
    </imposevelocity>
    <!-- ... -->
</inoutzone>
```

This configuration will:
1. Create a large circular inlet zone
2. Move the nozzle along the path defined in `dispense_path.csv`
3. Only inject material within the 6mm diameter nozzle region
4. Track each particle's age from when it was actually dispensed
5. Increase viscosity linearly with age, from `Visco` up to `CuringNuMax`

**Tip:** Use `generate_inlet_zone.py` to create an optimized polygon zone instead of the large circle:
```bash
python generate_inlet_zone.py --trajectory dispense_path.csv \
    --shape circle --diameter 0.006 --buffer 0.002 --mkfluid 0
```
Then replace the `<circle>` zone definition with the generated `<drawpolygon>` and `<particles mkfluid>` elements.

---

## Verification

To verify the features are working correctly:

1. **Check VTK output** - The `InjectionTime` field should show:
   - `-1` for inlet particles not yet reached by the nozzle
   - Positive values (simulation time) for particles that have received velocity
   
2. **Check particle injection pattern** - Only particles within the nozzle diameter should have non-zero velocity

3. **Check viscosity evolution** - Particles dispensed earlier should have higher viscosity than recently dispensed particles

---

## Performance Considerations

- The nozzle feature adds minimal overhead - just a distance check per inlet particle per timestep
- The curing viscosity model adds one float per particle for storage and a min/multiply-add per interaction pair
- Both features are fully supported on CPU and GPU execution modes

---

## Notes for DualSPHysics v6

The fork was merged onto upstream DualSPHysics v6.0 in December 2026. Case files and scripts written for v5.4 need these changes:

| v5.4 | v6.0 |
|------|------|
| `DualSPHysics5.4_win64.exe` / `DualSPHysics5.4_linux64` | `DualSPHysics6.0_win64.exe` / `DualSPHysics6.0_linux64` (`...6.0CPU_...` for CPU) |
| `-dirdataout data` command-line option | Removed. Binary output always goes to `<dirout>/data` |
| `<parameter key="RhopOut" ...>` | Removed. Density limits are active whenever `RhopOutMin < RhopOutMax` |
| `<parameter key="PartsOutMax" ...>` | Removed (v6 has `WrnPartsOut` for warnings) |
| `DensityDT` = `1` (Molteni) or `2` (Fourtakas inner) | Removed. Use `NO` or `FO` (Fourtakas full, old `3`) |
| Numeric keys (`ViscoTreatment=2`, `Boundary=1`, `Kernel=2`, `Shifting=0`, ...) | Still accepted, with a deprecation warning. Old `ViscoTreatment=2` means `LAM` plus `Turbulence=SPS` |
| Unknown `<parameter>` keys | Rejected. New custom keys must be added to the whitelist in `JSph::LoadConfigParameters` (`CuringK` and `CuringNuMax` are already there) |

**GPU architectures (Windows build):** upstream v6 targets `sm_120` (RTX 50xx), which needs CUDA 12.8+. The fork's `DualSPHysics6Re.vcxproj` drops `sm_120` so it builds with CUDA 12.5. Add `compute_120,sm_120` back after upgrading CUDA. The Linux CMake build picks `61 70 75 80 86 89 90` for CUDA 12; for RTX 50xx machines pass `-DCMAKE_CUDA_ARCHITECTURES="...;120"` with CUDA 12.8+.


# DualSPHysics on Vast.ai - Quick Start Guide

## Part 1: Test Locally in WSL2 (Optional)

### Prerequisites

- Windows 10/11 with WSL2 enabled
- Docker Desktop installed with WSL2 backend
- NVIDIA GPU + driver 535+ (for GPU testing only)

### Step 1: Install NVIDIA Container Toolkit in WSL2

Open WSL terminal:

```bash
# Add NVIDIA package repository
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | sudo gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg

curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | \
  sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
  sudo tee /etc/apt/sources.list.d/nvidia-container-toolkit.list

sudo apt-get update
sudo apt-get install -y nvidia-container-toolkit

# Configure Docker to use NVIDIA runtime
sudo nvidia-ctk runtime configure --runtime=docker
sudo systemctl restart docker
```

### Step 2: Verify GPU Passthrough

```bash
docker run --rm --gpus all nvidia/cuda:12.2.0-base-ubuntu22.04 nvidia-smi
```

You should see your GPU listed. If this fails, check that:
- Docker Desktop has WSL2 integration enabled
- Your NVIDIA driver is updated (535+)

### Step 3: Test DualSPHysics Build Locally

```bash
# Pull a CUDA development image
docker run --gpus all -it nvidia/cuda:12.2.0-devel-ubuntu22.04 bash

# Inside the container, build DualSPHysics:
apt-get update && apt-get install -y git cmake build-essential
cd /opt
git clone https://github.com/rheolium/DualSPHysics.git   # fork with curing + nozzle features (v6.0)
cd DualSPHysics/src/source
cmake .   # RTX 50xx (Blackwell): needs CUDA 12.8+ and -DCMAKE_CUDA_ARCHITECTURES="89;90;120"
make -j$(nproc)

# Verify build
ls -la /opt/DualSPHysics/bin/linux/
```

---

## Part 2: Using Vast.ai with /workspace/ Persistence

### Step 1: Create Vast.ai Account

1. Go to https://vast.ai
2. Sign up and add credit ($10-20 is plenty for testing)

### Step 2: Find an H100 Instance

1. Go to https://cloud.vast.ai/create/
2. Filter by:
   - GPU: H100
   - CUDA version: 12.x
   - Disk space: 50GB+ (for build + results)
3. Sort by price ($/hr)
4. Select a machine with good reliability rating (>95%)

### Step 3: Configure Instance

1. Click "Rent" on your chosen instance
2. In the template selection:
   - Use image: `nvidia/cuda:12.2.0-devel-ubuntu22.04`
   - Or search for a pre-built template with CUDA dev tools
3. Set disk space to at least 50GB
4. Enable SSH access (recommended)

### Step 4: Connect to Instance

Option A - Web terminal:
- Click "Open" button next to your instance

Option B - SSH (recommended):
```bash
# Copy the SSH command from the instance details
ssh -p <port> root@<host> -L 8080:localhost:8080
```

### Step 5: Build DualSPHysics in /workspace/

**Important:** Everything in `/workspace/` persists when you stop the instance.

```bash
# Move to persistent storage
cd /workspace

# Clone and build DualSPHysics
git clone https://github.com/rheolium/DualSPHysics.git   # fork with curing + nozzle features (v6.0)
cd DualSPHysics/src/source

# Install build dependencies (if not in image)
apt-get update && apt-get install -y cmake build-essential

# Build
cmake .   # RTX 50xx (Blackwell): needs CUDA 12.8+ and -DCMAKE_CUDA_ARCHITECTURES="89;90;120"
make -j$(nproc)

# Verify
ls -la /workspace/DualSPHysics/bin/linux/
```

### Step 6: Run a Test Case

```bash
cd /workspace/DualSPHysics/examples/main/01_DamBreak

# Generate case files
/workspace/DualSPHysics/bin/linux/GenCase_linux64 CaseDambreak_Out/CaseDambreak CaseDambreak_Def CaseDambreak

# Run simulation (GPU)
/workspace/DualSPHysics/bin/linux/DualSPHysics6.0_linux64 CaseDambreak_Out/CaseDambreak CaseDambreak_Out -svres -gpu

# Check output
ls -la CaseDambreak_Out/
```

### Step 7: Stop Instance (Preserve Work)

When you're done for the day:

1. Go to https://cloud.vast.ai/instances/
2. Click the **Stop** button (pause icon) - NOT Destroy
3. Confirm stop

**What happens:**
- GPU is released (no GPU charges)
- Storage is kept (~$0.01-0.05/GB/month)
- All files in `/workspace/` are preserved

### Step 8: Resume Later

1. Go to https://cloud.vast.ai/instances/
2. Find your stopped instance
3. Click **Start**
4. Reconnect via SSH or web terminal
5. Your files are still in `/workspace/`

```bash
cd /workspace/DualSPHysics
# Continue where you left off!
```

---

## Part 3: Transfer Results to Local Machine

### Option A: SCP (SSH Copy)

```bash
# From your local WSL/terminal
scp -P <port> root@<host>:/workspace/DualSPHysics/examples/main/01_DamBreak/CaseDambreak_Out/*.vtk ./results/
```

### Option B: Compress First (Saves Egress)

On Vast.ai instance:
```bash
cd /workspace/DualSPHysics/examples/main/01_DamBreak
tar -czvf results.tar.gz CaseDambreak_Out/
```

Then download the compressed file:
```bash
scp -P <port> root@<host>:/workspace/DualSPHysics/examples/main/01_DamBreak/results.tar.gz ./
```

---

## Quick Reference

| Action | Command/Location |
|--------|------------------|
| Build location | `/workspace/DualSPHysics/` |
| Binaries | `/workspace/DualSPHysics/bin/linux/` |
| Examples | `/workspace/DualSPHysics/examples/` |
| Stop instance | Vast.ai console > Stop button |
| Resume instance | Vast.ai console > Start button |
| Destroy (delete all) | Vast.ai console > Destroy button |

## Cost Estimate

| Usage | Cost |
|-------|------|
| H100 runtime | ~$1.50-2.10/hr |
| Storage (stopped) | ~$0.01-0.05/GB/month |
| 50GB stored for 1 month | ~$0.50-2.50 |

---

## Troubleshooting

### "CUDA not found" during build
```bash
apt-get install -y nvidia-cuda-toolkit
# Or use a CUDA devel image
```

### "Permission denied" in /workspace
```bash
chmod -R 755 /workspace/DualSPHysics
```

### Instance won't start after stop
- The original machine may be rented by someone else
- Vast.ai will migrate your storage to a new machine
- This may take a few minutes

### Out of disk space
```bash
# Check usage
df -h

# Clean up old builds
cd /workspace/DualSPHysics/src/source
make clean
```

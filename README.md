# SuperAI Ubuntu 22.04 Autoinstall ISO

A customized Ubuntu 22.04 LTS ISO with automated installation and a hardware-aware first-boot wizard optimized for AI/ML workstations.

## Features

### 🚀 Automated Installation
- **Nocloud autoinstall seed** for unattended installation
- **Interactive storage configuration** - customize partitioning during install
- Preconfigured user account with sudo access
- SSH server enabled by default

### 🎯 Hardware-Aware First-Boot Wizard
The wizard automatically detects and configures your system based on hardware:

**Hardware Detection:**
- ✅ CPU (model, cores, threads)
- ✅ GPU (NVIDIA/AMD/Intel)
- ✅ RAM capacity
- ✅ Disk type (NVMe/SSD/HDD) and capacity
- ✅ Network interfaces and connectivity

**Automatic Installation Based on Hardware:**
- 🎮 **NVIDIA GPU detected** → NVIDIA drivers, CUDA toolkit, cuDNN
- 🐳 **Docker** with NVIDIA Container Toolkit (GPU support)
- 🐍 **Python ML Stack**: PyTorch, TensorFlow (GPU-accelerated when available)
- 🤖 **LLM Tools**: Ollama, LangChain, LlamaIndex, vector databases
- 👁️ **Vision Tools**: OpenCV, YOLO, Ultralytics
- 🔊 **Speech Tools**: Whisper, TTS, speech recognition
- 💻 **code-server**: VS Code in your browser (port 8080)
- 🛠️ **Dev Tools**: Node.js, Go, Rust, Docker, Git, tmux

### 📦 Included Components

**Core Files:**
- `build-autoinstall-22.04.sh` - ISO builder script
- `autoinstall/user-data` - Autoinstall configuration
- `autoinstall/meta-data` - Cloud-init metadata
- `first-boot-wizard.sh` - Hardware detection and setup wizard
- `packages-list.txt` - Package inventory
- `.github/workflows/build-iso.yml` - CI/CD workflow

## Quick Start

### Building the ISO

**Prerequisites:**
```bash
sudo apt-get update
sudo apt-get install -y wget xorriso genisoimage rsync
```

**Build:**
```bash
sudo ./build-autoinstall-22.04.sh
```

This will:
1. Download Ubuntu 22.04.3 server ISO (~2GB)
2. Extract and customize the ISO
3. Inject autoinstall configuration and first-boot wizard
4. Build `superai-ubuntu-22.04-autoinstall.iso`

**Expected build time:** 10-20 minutes (depending on download speed)

### Installing from ISO

**USB Boot:**
```bash
# Linux/macOS
sudo dd if=superai-ubuntu-22.04-autoinstall.iso of=/dev/sdX bs=4M status=progress

# Windows: Use Rufus, balenaEtcher, or similar tool
```

**VM Installation:**
```bash
# QEMU
qemu-system-x86_64 \
  -cdrom superai-ubuntu-22.04-autoinstall.iso \
  -m 4096 \
  -smp 2 \
  -boot d \
  -enable-kvm

# VirtualBox/VMware: Mount ISO as CD/DVD and boot
```

### Installation Process

1. **Boot from ISO** - System boots automatically
2. **Interactive Storage** - Customize disk partitioning as needed
3. **Automated Installation** - Other settings are preconfigured
4. **First Boot** - Hardware wizard runs automatically (requires internet)
5. **Reboot** - Required to activate GPU drivers
6. **Ready to Use!** - All tools installed and configured

## Default Credentials

⚠️ **Default credentials (MUST be changed immediately after first login):**
- **Username:** `superai`
- **Password:** `superai`

**Change password immediately:**
```bash
passwd
```

**code-server password:**
- Automatically generated during first-boot
- Saved to: `~/.config/code-server/password.txt`
- View with: `cat ~/.config/code-server/password.txt`

## Post-Installation

### Installed Services

**code-server (VS Code in browser):**
```bash
# Access at: http://localhost:8080 (only accessible via localhost)
# Password is auto-generated and saved to: ~/.config/code-server/password.txt
# View password: cat ~/.config/code-server/password.txt

# To access remotely, use SSH port forwarding:
ssh -L 8080:localhost:8080 superai@your-server-ip
# Then access: http://localhost:8080 on your local machine
```

**JupyterLab:**
```bash
/opt/superai/start-jupyter.sh
# Access at: http://localhost:8888
```

**Ollama (Local LLM):**
```bash
# Start service
systemctl start ollama

# Run a model
ollama run llama2
ollama run codellama
```

**Docker:**
```bash
# Check installation
docker --version

# Test GPU access (NVIDIA only)
docker run --rm --gpus all nvidia/cuda:12.3.0-base-ubuntu22.04 nvidia-smi
```

### Verify Installation

**Check GPU (NVIDIA):**
```bash
nvidia-smi
```

**Check Python packages:**
```bash
python3 -c "import torch; print(f'PyTorch: {torch.__version__}, CUDA: {torch.cuda.is_available()}')"
python3 -c "import tensorflow as tf; print(f'TensorFlow: {tf.__version__}, GPU: {tf.config.list_physical_devices(\"GPU\")}')"
```

**View setup summary:**
```bash
cat /opt/superai/README.txt
```

**Check installation logs:**
```bash
cat /var/log/superai-first-boot.log
```

## System Requirements

### Minimum Requirements
- **CPU:** 2 cores
- **RAM:** 4GB
- **Disk:** 25GB free space
- **Network:** Internet connection for first-boot wizard

### Recommended for AI/ML
- **CPU:** 8+ cores (16+ threads)
- **RAM:** 32GB+ (64GB for large models)
- **Disk:** 500GB+ NVMe SSD
- **GPU:** NVIDIA RTX 3060+ with 12GB+ VRAM
- **Network:** Gigabit ethernet

### Storage Recommendations

**For LLM Development:**
- Base system: ~20GB
- CUDA toolkit: ~5GB
- Python packages: ~10GB
- Models storage: 100GB-500GB
- Work data: 100GB+

**Total recommended:** 500GB-1TB

## Customization

### Modify Autoinstall Configuration

Edit `autoinstall/user-data` to customize:
- User credentials
- Package selection
- Network configuration
- Locale and keyboard

### Modify First-Boot Wizard

Edit `first-boot-wizard.sh` to:
- Add/remove packages
- Change installation logic
- Add custom configurations
- Modify service setup

### Rebuild ISO

After making changes:
```bash
sudo ./build-autoinstall-22.04.sh
```

## GitHub Actions Workflow

The repository includes a CI/CD workflow that:
- ✅ Builds ISO automatically on push to main
- ✅ Creates releases on version tags
- ✅ Uploads artifacts (ISO + checksums)
- ✅ Verifies ISO size (target: <1GB for artifacts)

**Create a release:**
```bash
git tag -a v1.0.0 -m "Release v1.0.0"
git push origin v1.0.0
```

## Package List

See `packages-list.txt` for the complete inventory of packages included in the ISO and installed by the wizard.

**Key packages:**
- Ubuntu Desktop Minimal
- Build tools (gcc, cmake, git)
- Python 3 with pip
- Docker and container tools
- NVIDIA drivers and CUDA (when applicable)
- ML frameworks (PyTorch, TensorFlow)
- LLM tools (Ollama, LangChain)
- Vision/speech libraries (OpenCV, Whisper)

## Size Optimization

The ISO is optimized to stay under 1GB by:
- Using Ubuntu Server as base (not Desktop)
- Installing heavy packages (CUDA, models) via first-boot wizard
- Excluding model weights (downloaded as needed)
- Using minimal desktop environment

**Typical sizes:**
- Base ISO: ~1.5-2GB (based on Ubuntu server ISO)
- After customization: ~1.5-2GB
- First-boot downloads: ~5-15GB (depends on hardware)

## Troubleshooting

### ISO Build Issues

**Error: Cannot download Ubuntu ISO**
```bash
# Manually download and place in repo directory
wget https://releases.ubuntu.com/22.04/ubuntu-22.04.3-live-server-amd64.iso
```

**Error: Permission denied**
```bash
# Build script requires root
sudo ./build-autoinstall-22.04.sh
```

### Installation Issues

**Storage configuration doesn't appear**
- Check autoinstall/user-data has `interactive-sections: [storage]`

**First-boot wizard doesn't run**
- Check internet connectivity
- View logs: `journalctl -u superai-first-boot.service`

**NVIDIA drivers not installed**
- Check if GPU detected: `lspci | grep -i nvidia`
- Manually install: `sudo ubuntu-drivers autoinstall`

### Post-Installation Issues

**Docker permission denied**
```bash
# Add user to docker group
sudo usermod -aG docker $USER
# Log out and back in
```

**code-server not accessible**
```bash
# Check service status
systemctl status code-server

# Restart service
sudo systemctl restart code-server
```

**GPU not detected in PyTorch/TensorFlow**
```bash
# Reboot after first-boot wizard completes
sudo reboot

# Verify CUDA
nvidia-smi
```

## Security Notes

⚠️ **Important Security Considerations:**

1. **Change default passwords** immediately:
   - System user password: `passwd`
   - code-server password: Auto-generated, stored in `~/.config/code-server/password.txt`

2. **code-server security:**
   - Bound to localhost (127.0.0.1) by default for security
   - Only accessible locally or via SSH tunnel
   - To access remotely: `ssh -L 8080:localhost:8080 superai@server-ip`
   - DO NOT expose directly to the internet without additional security

3. **Configure firewall** if exposed to internet:
   ```bash
   sudo ufw allow ssh
   sudo ufw allow 8888/tcp  # jupyter (if needed externally)
   sudo ufw enable
   ```

4. **Update system** regularly:
   ```bash
   sudo apt update && sudo apt upgrade -y
   ```

5. **Secure services** exposed on network:
   - Use strong passwords
   - Enable HTTPS/TLS
   - Restrict access by IP if possible
   - Use SSH keys instead of passwords for SSH access

## Contributing

Contributions welcome! Please:
1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Test the ISO build
5. Submit a pull request

## License

This project builds upon Ubuntu 22.04 LTS, which is released under various open-source licenses. Please review Ubuntu's licensing terms.

## Acknowledgments

- Ubuntu Team for Ubuntu 22.04 LTS
- Canonical for cloud-init and autoinstall
- All open-source projects included in this distribution

## Support

**Issues and Questions:**
- GitHub Issues: [Report a problem](https://github.com/powerprogressiA/superai-iso/issues)
- Logs: `/var/log/superai-first-boot.log`
- Setup guide: `/opt/superai/README.txt`

---

**Built with ❤️ for the AI/ML community**

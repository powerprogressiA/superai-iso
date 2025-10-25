#!/bin/bash
################################################################################
# SuperAI First Boot Wizard
# Hardware-aware setup wizard for AI/ML workstations
# Detects GPU, RAM, disk, network and recommends optimal configuration
################################################################################

set -e

LOG_FILE="/var/log/superai-first-boot.log"
SUPERAI_DIR="/opt/superai"

# Logging function
log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" | tee -a "$LOG_FILE"
}

# Color output functions
print_header() {
    echo ""
    echo "================================================================================"
    echo "  $1"
    echo "================================================================================"
    echo ""
}

print_info() {
    echo "ℹ  $1"
}

print_success() {
    echo "✓  $1"
}

print_warning() {
    echo "⚠  $1"
}

################################################################################
# Hardware Detection Functions
################################################################################

detect_gpu() {
    log "Detecting GPU hardware..."
    
    # Detect NVIDIA GPUs
    if lspci | grep -i nvidia > /dev/null 2>&1; then
        GPU_VENDOR="nvidia"
        GPU_MODEL=$(lspci | grep -i nvidia | grep -i vga | head -n1 | cut -d: -f3 | xargs)
        GPU_COUNT=$(lspci | grep -i nvidia | grep -i vga | wc -l)
        HAS_GPU=true
        log "NVIDIA GPU detected: $GPU_MODEL (Count: $GPU_COUNT)"
    # Detect AMD GPUs
    elif lspci | grep -i amd | grep -i vga > /dev/null 2>&1; then
        GPU_VENDOR="amd"
        GPU_MODEL=$(lspci | grep -i amd | grep -i vga | head -n1 | cut -d: -f3 | xargs)
        GPU_COUNT=$(lspci | grep -i amd | grep -i vga | wc -l)
        HAS_GPU=true
        log "AMD GPU detected: $GPU_MODEL (Count: $GPU_COUNT)"
    # Detect Intel GPUs
    elif lspci | grep -i intel | grep -i vga > /dev/null 2>&1; then
        GPU_VENDOR="intel"
        GPU_MODEL=$(lspci | grep -i intel | grep -i vga | head -n1 | cut -d: -f3 | xargs)
        GPU_COUNT=1
        HAS_GPU=true
        log "Intel GPU detected: $GPU_MODEL"
    else
        GPU_VENDOR="none"
        GPU_MODEL="No dedicated GPU"
        GPU_COUNT=0
        HAS_GPU=false
        log "No dedicated GPU detected"
    fi
}

detect_ram() {
    log "Detecting RAM..."
    
    RAM_TOTAL_GB=$(free -g | awk '/^Mem:/{print $2}')
    RAM_TOTAL_MB=$(free -m | awk '/^Mem:/{print $2}')
    log "Total RAM: ${RAM_TOTAL_GB}GB (${RAM_TOTAL_MB}MB)"
}

detect_disk() {
    log "Detecting disk configuration..."
    
    DISK_INFO=$(lsblk -d -o NAME,SIZE,TYPE | grep disk)
    TOTAL_DISK_GB=$(df -BG / | awk 'NR==2 {print $2}' | sed 's/G//')
    AVAILABLE_DISK_GB=$(df -BG / | awk 'NR==2 {print $4}' | sed 's/G//')
    
    log "Total disk space: ${TOTAL_DISK_GB}GB"
    log "Available disk space: ${AVAILABLE_DISK_GB}GB"
    
    # Check for NVMe
    if lsblk | grep nvme > /dev/null 2>&1; then
        HAS_NVME=true
        log "NVMe storage detected"
    else
        HAS_NVME=false
    fi
    
    # Check for SSD
    if cat /sys/block/*/queue/rotational | grep -q 0; then
        HAS_SSD=true
        log "SSD storage detected"
    else
        HAS_SSD=false
    fi
}

detect_network() {
    log "Detecting network configuration..."
    
    # Get network interfaces
    NETWORK_INTERFACES=$(ip -o link show | awk -F': ' '{print $2}' | grep -v lo)
    INTERFACE_COUNT=$(echo "$NETWORK_INTERFACES" | wc -l)
    
    log "Network interfaces found: $INTERFACE_COUNT"
    
    # Check for active connection
    if ping -c 1 8.8.8.8 > /dev/null 2>&1; then
        HAS_INTERNET=true
        log "Internet connectivity: OK"
    else
        HAS_INTERNET=false
        log "Internet connectivity: NOT DETECTED"
    fi
}

detect_cpu() {
    log "Detecting CPU..."
    
    CPU_MODEL=$(lscpu | grep "Model name" | cut -d: -f2 | xargs)
    CPU_CORES=$(nproc)
    CPU_THREADS=$(lscpu | grep "^CPU(s):" | awk '{print $2}')
    
    log "CPU: $CPU_MODEL"
    log "Cores: $CPU_CORES, Threads: $CPU_THREADS"
}

################################################################################
# Installation Functions
################################################################################

install_nvidia_drivers() {
    if [ "$GPU_VENDOR" != "nvidia" ]; then
        return 0
    fi
    
    print_header "Installing NVIDIA Drivers and CUDA"
    
    log "Adding NVIDIA driver repository..."
    apt-get update
    apt-get install -y ubuntu-drivers-common
    
    log "Installing recommended NVIDIA drivers..."
    ubuntu-drivers autoinstall
    
    log "Installing CUDA toolkit..."
    # Add NVIDIA CUDA repository
    wget https://developer.download.nvidia.com/compute/cuda/repos/ubuntu2204/x86_64/cuda-keyring_1.1-1_all.deb
    dpkg -i cuda-keyring_1.1-1_all.deb
    apt-get update
    apt-get install -y cuda-toolkit-12-3 || apt-get install -y cuda-toolkit
    
    # Install cuDNN (for deep learning)
    log "CUDA installation complete. cuDNN can be installed separately if needed."
    
    # Verify CUDA installation
    if ! command -v nvcc &> /dev/null; then
        log "WARNING: CUDA installation may have failed. nvcc not found in PATH."
    fi
    
    print_success "NVIDIA drivers and CUDA installed. Reboot required to activate."
}

install_docker() {
    print_header "Installing Docker"
    
    log "Installing Docker prerequisites..."
    apt-get update
    apt-get install -y ca-certificates curl gnupg lsb-release
    
    log "Adding Docker GPG key..."
    mkdir -p /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
    
    log "Adding Docker repository..."
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null
    
    log "Installing Docker Engine..."
    apt-get update
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    
    # Add user to docker group
    usermod -aG docker superai || true
    
    # Install NVIDIA Container Toolkit if NVIDIA GPU present
    if [ "$GPU_VENDOR" = "nvidia" ]; then
        log "Installing NVIDIA Container Toolkit..."
        distribution=$(. /etc/os-release;echo $ID$VERSION_ID)
        curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg
        curl -s -L https://nvidia.github.io/libnvidia-container/$distribution/libnvidia-container.list | \
            sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
            tee /etc/apt/sources.list.d/nvidia-container-toolkit.list
        apt-get update
        apt-get install -y nvidia-container-toolkit
        nvidia-ctk runtime configure --runtime=docker
        systemctl restart docker
        print_success "Docker with NVIDIA GPU support installed"
    else
        print_success "Docker installed"
    fi
}

install_python_ml_stack() {
    print_header "Installing Python and ML Stack"
    
    log "Installing Python development tools..."
    apt-get update
    apt-get install -y python3 python3-pip python3-dev python3-venv
    
    log "Upgrading pip..."
    python3 -m pip install --upgrade pip
    
    log "Installing common ML/AI packages..."
    python3 -m pip install --upgrade \
        numpy \
        pandas \
        scikit-learn \
        matplotlib \
        jupyter \
        jupyterlab \
        ipython
    
    # Install PyTorch or TensorFlow based on GPU
    if [ "$GPU_VENDOR" = "nvidia" ]; then
        log "Installing PyTorch with CUDA support..."
        # Detect CUDA version if possible, fallback to CUDA 12.1
        CUDA_VERSION="cu121"
        if command -v nvcc &> /dev/null; then
            CUDA_VER=$(nvcc --version | grep "release" | awk '{print $5}' | cut -d',' -f1)
            log "Detected CUDA version: $CUDA_VER"
            # Map CUDA version to PyTorch variant (simplified)
            case "$CUDA_VER" in
                12.*) CUDA_VERSION="cu121" ;;
                11.*) CUDA_VERSION="cu118" ;;
                *) CUDA_VERSION="cu121" ;;
            esac
        fi
        python3 -m pip install torch torchvision torchaudio --index-url https://download.pytorch.org/whl/${CUDA_VERSION}
        
        log "Installing TensorFlow with GPU support..."
        python3 -m pip install tensorflow[and-cuda]
    else
        log "Installing PyTorch (CPU version)..."
        python3 -m pip install torch torchvision torchaudio
        
        log "Installing TensorFlow (CPU version)..."
        python3 -m pip install tensorflow
    fi
    
    log "Installing transformers and ML utilities..."
    python3 -m pip install \
        transformers \
        datasets \
        accelerate \
        safetensors \
        tokenizers
    
    print_success "Python ML stack installed"
}

install_llm_tools() {
    print_header "Installing LLM Development Tools"
    
    log "Installing LLM frameworks and tools..."
    
    # Install Ollama for local LLM serving
    log "Installing Ollama..."
    curl -fsSL https://ollama.com/install.sh | sh
    
    # Install LangChain
    python3 -m pip install \
        langchain \
        langchain-community \
        langchain-core \
        langgraph \
        langserve
    
    # Install LlamaIndex
    python3 -m pip install llama-index
    
    # Install vector database clients
    python3 -m pip install \
        chromadb \
        pinecone-client \
        qdrant-client \
        weaviate-client
    
    # Install text generation web UI dependencies
    python3 -m pip install \
        gradio \
        fastapi \
        uvicorn \
        pydantic
    
    print_success "LLM tools installed"
}

install_vision_speech_tools() {
    print_header "Installing Vision and Speech Processing Tools"
    
    log "Installing computer vision libraries..."
    apt-get install -y \
        libopencv-dev \
        python3-opencv \
        ffmpeg \
        libavcodec-dev \
        libavformat-dev \
        libswscale-dev
    
    python3 -m pip install \
        opencv-python \
        opencv-contrib-python \
        pillow \
        imageio \
        scikit-image
    
    log "Installing speech processing libraries..."
    apt-get install -y \
        portaudio19-dev \
        libsndfile1-dev \
        libportaudio2
    
    python3 -m pip install \
        openai-whisper \
        TTS \
        soundfile \
        librosa \
        pyaudio \
        pydub \
        speechrecognition
    
    log "Installing YOLO and detection frameworks..."
    python3 -m pip install \
        ultralytics \
        supervision
    
    print_success "Vision and speech tools installed"
}

install_code_server() {
    print_header "Installing code-server (VS Code in Browser)"
    
    log "Downloading and installing code-server..."
    curl -fsSL https://code-server.dev/install.sh | sh
    
    # Generate a random password for code-server
    log "Generating secure password for code-server..."
    CODE_SERVER_PASSWORD=$(openssl rand -base64 24)
    
    # Create systemd service
    log "Creating code-server systemd service..."
    mkdir -p /home/superai/.config/code-server
    
    cat > /home/superai/.config/code-server/config.yaml <<EOF
bind-addr: 127.0.0.1:8080
auth: password
password: ${CODE_SERVER_PASSWORD}
cert: false
EOF
    
    chown -R superai:superai /home/superai/.config
    
    cat > /etc/systemd/system/code-server.service <<EOF
[Unit]
Description=code-server
After=network.target

[Service]
Type=exec
User=superai
Environment="PATH=/usr/local/bin:/usr/bin:/bin"
ExecStart=/usr/bin/code-server --bind-addr 127.0.0.1:8080 --auth password
Restart=always

[Install]
WantedBy=multi-user.target
EOF
    
    systemctl daemon-reload
    systemctl enable code-server
    systemctl start code-server
    
    # Save password to a file
    echo "$CODE_SERVER_PASSWORD" > /home/superai/.config/code-server/password.txt
    chown superai:superai /home/superai/.config/code-server/password.txt
    chmod 600 /home/superai/.config/code-server/password.txt
    
    print_success "code-server installed and running on localhost:8080"
    print_info "Password saved to: ~/.config/code-server/password.txt"
    print_warning "To access remotely, use SSH port forwarding: ssh -L 8080:localhost:8080 user@host"
}

install_development_tools() {
    print_header "Installing Development Tools"
    
    log "Installing common development tools..."
    apt-get update
    apt-get install -y \
        git \
        vim \
        neovim \
        tmux \
        htop \
        btop \
        ncdu \
        tree \
        jq \
        curl \
        wget \
        unzip \
        zip \
        build-essential \
        cmake \
        pkg-config \
        gdb \
        valgrind
    
    # Install Node.js (LTS)
    log "Installing Node.js..."
    curl -fsSL https://deb.nodesource.com/setup_lts.x | bash -
    apt-get install -y nodejs
    
    # Install Go
    log "Installing Go..."
    wget -q https://go.dev/dl/go1.21.5.linux-amd64.tar.gz
    rm -rf /usr/local/go
    tar -C /usr/local -xzf go1.21.5.linux-amd64.tar.gz
    echo 'export PATH=$PATH:/usr/local/go/bin' >> /etc/profile.d/go.sh
    rm go1.21.5.linux-amd64.tar.gz
    
    # Install Rust
    log "Installing Rust (for superai user)..."
    sudo -u superai sh -c 'curl --proto "=https" --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y'
    
    print_success "Development tools installed"
}

################################################################################
# Main Wizard Flow
################################################################################

main() {
    print_header "SuperAI First Boot Wizard"
    
    log "Starting SuperAI first boot configuration..."
    
    # Detect hardware
    print_header "Hardware Detection"
    detect_cpu
    detect_gpu
    detect_ram
    detect_disk
    detect_network
    
    # Display hardware summary
    print_header "Hardware Summary"
    echo "CPU: $CPU_MODEL"
    echo "Cores: $CPU_CORES | Threads: $CPU_THREADS"
    echo "RAM: ${RAM_TOTAL_GB}GB"
    echo "GPU: $GPU_MODEL ($GPU_VENDOR)"
    if [ "$HAS_GPU" = true ]; then
        echo "GPU Count: $GPU_COUNT"
    fi
    echo "Disk: ${TOTAL_DISK_GB}GB total, ${AVAILABLE_DISK_GB}GB available"
    if [ "$HAS_SSD" = true ]; then
        echo "Storage Type: SSD/NVMe"
    fi
    echo "Network: $INTERFACE_COUNT interface(s)"
    if [ "$HAS_INTERNET" = true ]; then
        echo "Internet: Connected"
    else
        echo "Internet: Not connected"
        print_warning "Internet connection required for package installation"
    fi
    echo ""
    
    # Recommendations
    print_header "Installation Recommendations"
    
    if [ "$RAM_TOTAL_GB" -lt 8 ]; then
        print_warning "Low RAM detected (${RAM_TOTAL_GB}GB). Large models may not run well."
        print_info "Consider using quantized models or cloud solutions."
    elif [ "$RAM_TOTAL_GB" -ge 32 ]; then
        print_success "Excellent RAM (${RAM_TOTAL_GB}GB). Can run large models locally."
    fi
    
    if [ "$HAS_GPU" = true ]; then
        if [ "$GPU_VENDOR" = "nvidia" ]; then
            print_success "NVIDIA GPU detected. Will install CUDA and GPU-accelerated tools."
        else
            print_info "$GPU_VENDOR GPU detected. Limited ML acceleration available."
        fi
    else
        print_warning "No dedicated GPU. ML training will be CPU-only (slower)."
    fi
    
    if [ "$AVAILABLE_DISK_GB" -lt 50 ]; then
        print_warning "Low disk space (${AVAILABLE_DISK_GB}GB). May need to manage storage carefully."
    fi
    
    echo ""
    print_info "Starting automated installation in 10 seconds..."
    print_info "Press Ctrl+C to cancel"
    sleep 10
    
    # Check internet connectivity
    if [ "$HAS_INTERNET" = false ]; then
        print_warning "No internet connection. Skipping package installation."
        log "First boot wizard completed (no internet)"
        return 0
    fi
    
    # Install components
    if [ "$GPU_VENDOR" = "nvidia" ]; then
        install_nvidia_drivers
    fi
    
    install_docker
    install_python_ml_stack
    install_llm_tools
    install_vision_speech_tools
    install_code_server
    install_development_tools
    
    # Create helpful scripts
    print_header "Creating Helper Scripts"
    
    cat > "$SUPERAI_DIR/start-jupyter.sh" <<'EOF'
#!/bin/bash
jupyter lab --ip=0.0.0.0 --port=8888 --no-browser --allow-root
EOF
    chmod +x "$SUPERAI_DIR/start-jupyter.sh"
    
    cat > "$SUPERAI_DIR/start-ollama.sh" <<'EOF'
#!/bin/bash
echo "Starting Ollama service..."
systemctl start ollama
echo "Ollama is running. Try: ollama run llama2"
EOF
    chmod +x "$SUPERAI_DIR/start-ollama.sh"
    
    cat > "$SUPERAI_DIR/README.txt" <<EOF
SuperAI Workstation Setup Complete!

Hardware Summary:
- CPU: $CPU_MODEL ($CPU_CORES cores, $CPU_THREADS threads)
- RAM: ${RAM_TOTAL_GB}GB
- GPU: $GPU_MODEL ($GPU_VENDOR)
- Disk: ${TOTAL_DISK_GB}GB total, ${AVAILABLE_DISK_GB}GB available

Installed Services:
- Docker (with GPU support if applicable)
- code-server: http://localhost:8080 (password in ~/.config/code-server/password.txt)
- Ollama: Local LLM serving
- JupyterLab: Run with ./start-jupyter.sh

Quick Start:
1. Change default password: passwd
2. View code-server password: cat ~/.config/code-server/password.txt
3. Access code-server locally at http://localhost:8080
4. For remote access: ssh -L 8080:localhost:8080 superai@server-ip
5. Start JupyterLab: $SUPERAI_DIR/start-jupyter.sh
6. Run local LLM: ollama run llama2
7. Test GPU: nvidia-smi (if NVIDIA GPU)

Python Packages Installed:
- PyTorch / TensorFlow (with GPU support if applicable)
- Transformers, LangChain, LlamaIndex
- OpenCV, Whisper, TTS
- Jupyter, pandas, scikit-learn

Next Steps:
- Update system: sudo apt update && sudo apt upgrade
- Install additional models as needed
- Configure firewall if exposed to internet
- Change default user password
- Consider enabling SSH key authentication

For more information, see: /var/log/superai-first-boot.log
EOF
    
    chown -R superai:superai "$SUPERAI_DIR"
    
    # Final message
    print_header "Installation Complete!"
    
    print_success "SuperAI workstation setup complete!"
    echo ""
    print_info "Important: REBOOT REQUIRED to activate GPU drivers"
    print_info "After reboot:"
    print_info "  - code-server will be available at http://localhost:8080"
    print_info "  - Check $SUPERAI_DIR/README.txt for details"
    print_info "  - Review logs: $LOG_FILE"
    echo ""
    print_warning "Default passwords must be changed for security!"
    echo ""
    
    log "First boot wizard completed successfully"
}

# Run main function
main 2>&1 | tee -a "$LOG_FILE"

exit 0

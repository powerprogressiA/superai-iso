#!/bin/bash
################################################################################
# Ubuntu 22.04 Autoinstall ISO Builder
# Creates a custom Ubuntu 22.04 ISO with autoinstall nocloud seed
# and first-boot hardware-aware wizard
################################################################################

set -e

# Configuration
UBUNTU_VERSION="22.04.3"
UBUNTU_ISO_URL="https://releases.ubuntu.com/22.04/ubuntu-22.04.3-live-server-amd64.iso"
UBUNTU_ISO_NAME="ubuntu-22.04.3-live-server-amd64.iso"
OUTPUT_ISO_NAME="superai-ubuntu-22.04-autoinstall.iso"
WORK_DIR="$(pwd)/iso-build"
MOUNT_DIR="$WORK_DIR/mnt"
EXTRACT_DIR="$WORK_DIR/iso"
AUTOINSTALL_DIR="$(pwd)/autoinstall"
SCRIPT_DIR="$(pwd)"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Logging functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if running as root
check_root() {
    if [ "$EUID" -ne 0 ]; then
        log_error "This script must be run as root (use sudo)"
        exit 1
    fi
}

# Check required tools
check_dependencies() {
    log_info "Checking dependencies..."
    
    local missing_deps=()
    
    for cmd in wget xorriso genisoimage; do
        if ! command -v $cmd &> /dev/null; then
            missing_deps+=($cmd)
        fi
    done
    
    if [ ${#missing_deps[@]} -ne 0 ]; then
        log_error "Missing dependencies: ${missing_deps[*]}"
        log_info "Install with: apt-get install wget xorriso genisoimage"
        exit 1
    fi
    
    log_info "All dependencies found"
}

# Download Ubuntu ISO if not present
download_ubuntu_iso() {
    if [ -f "$UBUNTU_ISO_NAME" ]; then
        log_info "Ubuntu ISO already downloaded: $UBUNTU_ISO_NAME"
        return 0
    fi
    
    log_info "Downloading Ubuntu $UBUNTU_VERSION ISO..."
    log_warn "This may take a while depending on your connection..."
    
    wget -O "$UBUNTU_ISO_NAME" "$UBUNTU_ISO_URL" || {
        log_error "Failed to download Ubuntu ISO"
        exit 1
    }
    
    log_info "Download complete"
}

# Clean up any previous build
cleanup_old_build() {
    log_info "Cleaning up previous build artifacts..."
    
    # Unmount if mounted
    if mountpoint -q "$MOUNT_DIR" 2>/dev/null; then
        umount "$MOUNT_DIR" || true
    fi
    
    # Remove work directory
    rm -rf "$WORK_DIR"
    
    log_info "Cleanup complete"
}

# Extract ISO
extract_iso() {
    log_info "Extracting Ubuntu ISO..."
    
    mkdir -p "$MOUNT_DIR"
    mkdir -p "$EXTRACT_DIR"
    
    # Mount the ISO
    mount -o loop "$UBUNTU_ISO_NAME" "$MOUNT_DIR"
    
    # Copy contents (preserve permissions and symlinks)
    log_info "Copying ISO contents..."
    rsync -a "$MOUNT_DIR/" "$EXTRACT_DIR/"
    
    # Unmount
    umount "$MOUNT_DIR"
    
    # Make writable
    chmod -R u+w "$EXTRACT_DIR"
    
    log_info "ISO extracted successfully"
}

# Create autoinstall structure
create_autoinstall() {
    log_info "Creating autoinstall configuration..."
    
    # Create nocloud directory structure
    local nocloud_dir="$EXTRACT_DIR/nocloud"
    mkdir -p "$nocloud_dir"
    
    # Copy autoinstall files
    if [ ! -f "$AUTOINSTALL_DIR/user-data" ]; then
        log_error "user-data file not found at $AUTOINSTALL_DIR/user-data"
        exit 1
    fi
    
    if [ ! -f "$AUTOINSTALL_DIR/meta-data" ]; then
        log_error "meta-data file not found at $AUTOINSTALL_DIR/meta-data"
        exit 1
    fi
    
    cp "$AUTOINSTALL_DIR/user-data" "$nocloud_dir/"
    cp "$AUTOINSTALL_DIR/meta-data" "$nocloud_dir/"
    
    log_info "Autoinstall files copied to ISO"
    
    # Copy first-boot wizard to ISO
    log_info "Adding first-boot wizard to ISO..."
    mkdir -p "$EXTRACT_DIR/superai"
    cp "$SCRIPT_DIR/first-boot-wizard.sh" "$EXTRACT_DIR/superai/"
    chmod +x "$EXTRACT_DIR/superai/first-boot-wizard.sh"
    
    # Modify grub.cfg to use autoinstall
    log_info "Modifying boot configuration for autoinstall..."
    
    local grub_cfg="$EXTRACT_DIR/boot/grub/grub.cfg"
    
    if [ -f "$grub_cfg" ]; then
        # Backup original
        cp "$grub_cfg" "$grub_cfg.backup"
        
        # Add autoinstall kernel parameters
        # We want to keep storage interactive but automate other parts
        sed -i 's|---|autoinstall ds=nocloud;s=/cdrom/nocloud/ ---|g' "$grub_cfg"
        
        log_info "GRUB configuration updated"
    else
        log_warn "GRUB config not found at expected location, trying alternatives..."
        
        # Try alternate locations
        for cfg in "$EXTRACT_DIR/isolinux/txt.cfg" "$EXTRACT_DIR/boot/grub/loopback.cfg"; do
            if [ -f "$cfg" ]; then
                sed -i 's|---|autoinstall ds=nocloud;s=/cdrom/nocloud/ ---|g' "$cfg"
                log_info "Updated boot config: $cfg"
            fi
        done
    fi
}

# Install first-boot wizard into late-commands
integrate_wizard() {
    log_info "Integrating first-boot wizard into installation..."
    
    local nocloud_dir="$EXTRACT_DIR/nocloud"
    local user_data="$nocloud_dir/user-data"
    
    # Append late command to copy wizard to target system
    cat >> "$user_data" <<'EOF'
    - cp /cdrom/superai/first-boot-wizard.sh /target/opt/superai/first-boot-wizard.sh
    - chmod +x /target/opt/superai/first-boot-wizard.sh
    - chown root:root /target/opt/superai/first-boot-wizard.sh
EOF
    
    log_info "First-boot wizard integrated"
}

# Update ISO metadata
update_iso_metadata() {
    log_info "Updating ISO metadata..."
    
    # Update disk info
    local disk_info="$EXTRACT_DIR/.disk/info"
    if [ -f "$disk_info" ]; then
        echo "SuperAI Ubuntu 22.04 LTS - Autoinstall ISO" > "$disk_info"
    fi
    
    # Calculate new md5sums
    log_info "Calculating checksums..."
    cd "$EXTRACT_DIR"
    find . -type f -print0 | xargs -0 md5sum > md5sum.txt
    cd - > /dev/null
    
    log_info "Metadata updated"
}

# Build the new ISO
build_iso() {
    log_info "Building new ISO image..."
    
    # Remove old output ISO if exists
    rm -f "$OUTPUT_ISO_NAME"
    
    # Use xorriso to create bootable ISO
    # Note: We filter verbose output but preserve errors
    if ! xorriso -as mkisofs \
        -r -V "SuperAI Ubuntu 22.04" \
        -o "$OUTPUT_ISO_NAME" \
        -J -l \
        -b boot/grub/i386-pc/eltorito.img \
        -no-emul-boot \
        -boot-load-size 4 \
        -boot-info-table \
        --grub2-boot-info \
        --grub2-mbr "$EXTRACT_DIR/boot/grub/i386-pc/boot_hybrid.img" \
        -eltorito-alt-boot \
        -e boot/grub/efi.img \
        -no-emul-boot \
        -append_partition 2 0xef "$EXTRACT_DIR/boot/grub/efi.img" \
        -partition_cyl_align all \
        "$EXTRACT_DIR" 2>&1 | tee /tmp/xorriso.log | grep -v "xorriso : UPDATE" | grep -v "xorriso : NOTE"; then
        log_error "Failed to build ISO. Check /tmp/xorriso.log for details"
        cat /tmp/xorriso.log
        exit 1
    fi
    
    # Verify ISO was created
    if [ ! -f "$OUTPUT_ISO_NAME" ]; then
        log_error "ISO file not created"
        exit 1
    fi
    
    log_info "ISO build complete: $OUTPUT_ISO_NAME"
}

# Display final information
show_summary() {
    echo ""
    echo "================================================================================"
    echo "  SuperAI Ubuntu 22.04 Autoinstall ISO - Build Complete"
    echo "================================================================================"
    echo ""
    echo "Output ISO: $OUTPUT_ISO_NAME"
    
    if [ -f "$OUTPUT_ISO_NAME" ]; then
        local size=$(du -h "$OUTPUT_ISO_NAME" | cut -f1)
        echo "ISO Size: $size"
        echo ""
        log_info "ISO is ready to use!"
        echo ""
        echo "Next steps:"
        echo "  1. Write ISO to USB: dd if=$OUTPUT_ISO_NAME of=/dev/sdX bs=4M status=progress"
        echo "  2. Or use in VM: qemu-system-x86_64 -cdrom $OUTPUT_ISO_NAME -m 4G -boot d"
        echo "  3. Boot from USB/CD and follow installation"
        echo "  4. Storage configuration will be interactive"
        echo "  5. After first boot, the hardware wizard will run automatically"
        echo ""
        echo "Default credentials:"
        echo "  Username: superai"
        echo "  Password: superai (CHANGE AFTER FIRST LOGIN!)"
        echo ""
        echo "Services after setup:"
        echo "  - code-server: http://localhost:8080"
        echo "  - JupyterLab: /opt/superai/start-jupyter.sh"
        echo ""
    else
        log_error "ISO file not found after build!"
        exit 1
    fi
}

# Main execution
main() {
    log_info "Starting SuperAI Ubuntu 22.04 Autoinstall ISO builder..."
    echo ""
    
    check_root
    check_dependencies
    
    download_ubuntu_iso
    cleanup_old_build
    extract_iso
    create_autoinstall
    integrate_wizard
    update_iso_metadata
    build_iso
    
    # Cleanup work directory (optional - comment out to inspect)
    log_info "Cleaning up work directory..."
    rm -rf "$WORK_DIR"
    
    show_summary
}

# Run main function
main "$@"

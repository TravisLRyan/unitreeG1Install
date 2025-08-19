#!/usr/bin/env bash
set -euo pipefail

# --- helpers ---
has_cmd() { command -v "$1" >/dev/null 2>&1; }
is_root() { [ "${EUID:-$(id -u)}" -eq 0 ]; }
sudo_if_needed() { if is_root; then "$@"; else sudo "$@"; fi; }

# --- check if net-tools is present ---
nettools_present() {
  has_cmd ifconfig || has_cmd netstat
}

install_nettools() {
  if [ "$(uname -s)" = "Darwin" ]; then
    echo "macOS detected. Skipping 'net-tools' (ifconfig/netstat are already available)."
    return 0
  fi

  if has_cmd apt-get; then
    sudo_if_needed apt-get update -y
    sudo_if_needed apt-get install -y net-tools
  elif has_cmd dnf; then
    sudo_if_needed dnf install -y net-tools
  elif has_cmd yum; then
    sudo_if_needed yum install -y net-tools
  elif has_cmd pacman; then
    sudo_if_needed pacman -Sy --noconfirm net-tools
  elif has_cmd zypper; then
    sudo_if_needed zypper install -y net-tools
  elif has_cmd apk; then
    sudo_if_needed apk add --no-cache net-tools
  else
    echo "Error: No supported package manager found to install net-tools." >&2
    exit 1
  fi
}

# --- Ubuntu SSH server setup ---
install_openssh_server() {
  if ! dpkg -s openssh-server >/dev/null 2>&1; then
    echo "Installing openssh-server..."
    sudo apt-get update -y
    sudo apt-get install -y openssh-server
  else
    echo "openssh-server already installed."
  fi
}

ensure_sshd_running() {
  echo "Enabling and starting sshd..."
  sudo systemctl enable --now ssh
  if ! ss -lntp | grep -q ":22"; then
    echo "Warning: sshd not listening on :22. Checking config..."
    if grep -Eq '^\s*ListenAddress\s+127\.0\.0\.1' /etc/ssh/sshd_config; then
      echo "Found ListenAddress bound to 127.0.0.1; fixing to allow all interfaces..."
      sudo sed -i 's/^\s*ListenAddress\s\+127\.0\.0\.1/# ListenAddress 127.0.0.1/' /etc/ssh/sshd_config
      sudo systemctl restart ssh
    fi
  fi
}

allow_firewall_ssh_if_active() {
  if command -v ufw >/dev/null 2>&1 && sudo ufw status | grep -q "Status: active"; then
    echo "UFW active: allowing OpenSSH..."
    sudo ufw allow OpenSSH || true
  else
    echo "UFW not active; skipping firewall rule."
  fi
}

show_connection_hint() {
  echo "You can SSH to this machine using one of these IPs:"
  hostname -I || true
  echo "Example: ssh \$USER@\$(hostname -I | awk '{print \$1}')"
}

# --- Git setup ---
install_git() {
  if ! command -v git >/dev/null 2>&1; then
    echo "Installing Git..."
    sudo apt-get update -y
    sudo apt-get install -y git
  else
    echo "Git already installed: $(git --version)"
  fi
}

# --- ROS 2 setup ---
install_ros2() {
  # Detect Ubuntu version
  . /etc/os-release
  case "$VERSION_CODENAME" in
    focal)
      ROS_DISTRO="foxy"
      ;;
    jammy)
      ROS_DISTRO="humble"
      ;;
    *)
      echo "Unsupported Ubuntu version: $VERSION_CODENAME"
      echo "Only Ubuntu 20.04 (Focal) and 22.04 (Jammy) are supported."
      return 1
      ;;
  esac

  echo "Detected Ubuntu $VERSION_CODENAME → Installing ROS 2 $ROS_DISTRO Desktop-Full"

  # Add ROS 2 apt repo if not already added
  if ! grep -q "packages.ros.org/ros2" /etc/apt/sources.list.d/* 2>/dev/null; then
    sudo apt-get update -y && sudo apt-get install -y curl gnupg lsb-release
    sudo curl -sSL https://raw.githubusercontent.com/ros/rosdistro/master/ros.key \
      -o /usr/share/keyrings/ros-archive-keyring.gpg
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/ros-archive-keyring.gpg] \
      http://packages.ros.org/ros2/ubuntu $VERSION_CODENAME main" \
      | sudo tee /etc/apt/sources.list.d/ros2.list > /dev/null
  fi

  # Install ROS 2 desktop full
  sudo apt-get update -y
  sudo apt-get install -y ros-$ROS_DISTRO-desktop

  # Install development tools (optional but useful)
  sudo apt-get install -y python3-colcon-common-extensions python3-rosdep python3-argcomplete

  # Init rosdep if not done
  if [ ! -f /etc/ros/rosdep/sources.list.d/20-default.list ]; then
    sudo rosdep init || true
  fi
  rosdep update

  # Add to bashrc if not already there
  if ! grep -q "source /opt/ros/$ROS_DISTRO/setup.bash" ~/.bashrc; then
    echo "source /opt/ros/$ROS_DISTRO/setup.bash" >> ~/.bashrc
  fi

  echo "ROS 2 $ROS_DISTRO installation complete."
}

# --- ROS 2 utilities (Foxy/Humble) ---
install_ros2_utilities() {
  # Make sure ROS_DISTRO is set (from install_ros2), else detect quickly
  if [ -z "${ROS_DISTRO:-}" ]; then
    . /etc/os-release
    case "$VERSION_CODENAME" in
      focal) ROS_DISTRO="foxy" ;;
      jammy) ROS_DISTRO="humble" ;;
      *) echo "Unsupported Ubuntu version for ROS utilities."; return 1 ;;
    esac
  fi

  echo "Installing ROS 2 ($ROS_DISTRO) utility packages and build tools..."

  # General build/dev tools
  sudo apt-get update -y
  sudo apt-get install -y \
    build-essential cmake git ccache clang-format \
    python3-pip python3-vcstool \
    python3-rosdep python3-colcon-common-extensions python3-argcomplete \
    "ros-$ROS_DISTRO-ament-cmake-auto" \
    "ros-$ROS_DISTRO-ament-cmake" \
    "ros-$ROS_DISTRO-ament-cmake-gtest" \
    "ros-$ROS_DISTRO-ament-cmake-python" \
    "ros-$ROS_DISTRO-rosidl-generator-dds-idl" \
    gedit

  # Extra compilation libraries often needed for ROS2 projects
  sudo apt-get install -y \
    pkg-config ninja-build \
    python3-empy python3-pytest python3-pytest-cov \
    libboost-all-dev libeigen3-dev libyaml-cpp-dev \
    libopencv-dev libasio-dev libtinyxml2-dev

  # Useful ROS 2 packages common to dev workflows
  sudo apt-get install -y \
    "ros-$ROS_DISTRO-joint-state-publisher" \
    "ros-$ROS_DISTRO-joint-state-publisher-gui" \
    "ros-$ROS_DISTRO-xacro" \
    "ros-$ROS_DISTRO-tf2-tools" \
    "ros-$ROS_DISTRO-teleop-twist-keyboard" \
    "ros-$ROS_DISTRO-joy" \
    "ros-$ROS_DISTRO-rmw-cyclonedds-cpp" \
    "ros-$ROS_DISTRO-rmw-fastrtps-cpp"

  # rosdep init/update (safe to re-run)
  if [ ! -f /etc/ros/rosdep/sources.list.d/20-default.list ]; then
    sudo rosdep init || true
  fi
  rosdep update || true

  # Enable colcon tab-completion for Bash if not already present
  if command -v register-python-argcomplete3 >/dev/null 2>&1; then
    if ! grep -q 'register-python-argcomplete3 colcon' ~/.bashrc; then
      echo 'eval "$(register-python-argcomplete3 colcon)"' >> ~/.bashrc
    fi
  elif command -v register-python-argcomplete >/dev/null 2>&1; then
    if ! grep -q 'register-python-argcomplete colcon' ~/.bashrc; then
      echo 'eval "$(register-python-argcomplete colcon)"' >> ~/.bashrc
    fi
  fi

  echo "ROS 2 utilities installed."
}

#unitree stuff
# --- Livox-SDK2 build & install ---
install_livox_sdk2() {
  if [ ! -d "$HOME/Livox-SDK2" ]; then
    echo "Cloning Livox-SDK2 repo..."
    git clone https://github.com/Livox-SDK/Livox-SDK2.git "$HOME/Livox-SDK2"
  else
    echo "Livox-SDK2 already cloned at $HOME/Livox-SDK2"
  fi

  echo "Building Livox-SDK2..."
  cd "$HOME/Livox-SDK2"
  mkdir -p build && cd build
  cmake .. 
  make -j"$(nproc)"
  sudo make install

  echo "Livox-SDK2 installation complete."
}

# --- Unitree ROS repo clone ---
clone_unitree_ros() {
  local target_dir="$HOME/unitree_ros"

  if [ ! -d "$target_dir/.git" ]; then
    echo "Cloning Unitree ROS repo into $target_dir..."
    git clone git@github.com:unitreerobotics/unitree_ros.git "$target_dir"
  else
    echo "Unitree ROS repo already exists at $target_dir"
  fi
}

# --- Unitree ROS 2 repo clone ---
clone_unitree_ros2() {
  local target_dir="$HOME/unitree_ros2"
  if [ ! -d "$target_dir/.git" ]; then
    echo "Cloning Unitree ROS 2 repo into $target_dir..."
    git clone git@github.com:unitreerobotics/unitree_ros2.git "$target_dir"
  else
    echo "Unitree ROS 2 repo already exists at $target_dir"
  fi
}

# --- Unitree ROS 2 dependencies (Foxy/Humble) ---
install_unitree_ros2_deps() {
  . /etc/os-release
  case "$VERSION_CODENAME" in
    focal)
      ROS_DISTRO="foxy"
      echo "Installing Unitree ROS 2 deps for ROS 2 Foxy..."
      sudo apt-get update -y
      sudo apt-get install -y \
        ros-foxy-rmw-cyclonedds-cpp \
        ros-foxy-rosidl-generator-dds-idl \
        gedit
      ;;
    jammy)
      ROS_DISTRO="humble"
      echo "Installing Unitree ROS 2 deps for ROS 2 Humble..."
      sudo apt-get update -y
      # Humble already uses CycloneDDS by default; rmw package for completeness
      sudo apt-get install -y ros-humble-rmw-cyclonedds-cpp || true
      ;;
    *)
      echo "Unsupported Ubuntu version: $VERSION_CODENAME (need 20.04 or 22.04)."
      return 1
      ;;
  esac
}

# --- Build CycloneDDS from source for Foxy (as Unitree docs suggest) ---
build_cyclonedds_for_foxy() {
  . /etc/os-release
  [ "$VERSION_CODENAME" != "focal" ] && { echo "Skipping CycloneDDS build (not Foxy)."; return 0; }

  local ws="$HOME/unitree_ros2/cyclonedds_ws"
  mkdir -p "$ws/src"
  cd "$ws/src"

  # Clone exact branches if not already present
  if [ ! -d rmw_cyclonedds ]; then
    git clone https://github.com/ros2/rmw_cyclonedds -b foxy
  else
    echo "rmw_cyclonedds already present."
  fi

  if [ ! -d cyclonedds ]; then
    git clone https://github.com/eclipse-cyclonedds/cyclonedds -b releases/0.10.x
  else
    echo "cyclonedds already present."
  fi

  cd "$ws"

  # Preemptively set LD_LIBRARY_PATH as advised in some setups
  export LD_LIBRARY_PATH="/opt/ros/foxy/lib:${LD_LIBRARY_PATH:-}"

  # Build only cyclonedds package as per instructions
  colcon build --packages-select cyclonedds

  # Source on new shells (append once)
  if ! grep -q 'cyclonedds_ws/install/setup.bash' "$HOME/.bashrc"; then
    echo "source \"$ws/install/setup.bash\"" >> "$HOME/.bashrc"
  fi

  echo "CycloneDDS build for Foxy completed."
}

# --- Unitree Python SDK2 dependencies + install ---
install_unitree_sdk2_python() {
  local target_dir="$HOME/unitree_sdk2_python"

  echo "Checking Python version..."
  PYTHON_VER=$(python3 -c "import sys; print(f'{sys.version_info.major}.{sys.version_info.minor}')" || echo "0")
  if python3 -c "import sys; exit(0 if sys.version_info >= (3,8) else 1)"; then
    echo "Python version OK ($PYTHON_VER ≥ 3.8)"
  else
    echo "Error: Python 3.8+ required, found $PYTHON_VER"
    return 1
  fi

  echo "Ensuring pip3 is installed..."
  sudo apt-get update -y
  sudo apt-get install -y python3-pip

  echo "Installing Python dependencies..."
  pip3 install --upgrade pip
  pip3 install "cyclonedds==0.10.2" numpy opencv-python

  # Clone repo if missing
  if [ ! -d "$target_dir/.git" ]; then
    echo "Cloning Unitree SDK2 Python repo..."
    git clone https://github.com/unitreerobotics/unitree_sdk2_python.git "$target_dir"
  else
    echo "Unitree SDK2 Python repo already exists at $target_dir"
  fi

  echo "Installing Unitree SDK2 Python package (editable mode)..."
  cd "$target_dir"
  pip3 install -e .

  echo "Unitree SDK2 Python installation complete."
}

# --- HumanoidMimicry ROS 2 workspace setup ---
setup_humanoid_ws() {
  local ws_dir="$HOME/humanoid_ws"
  local repo_dir="$ws_dir/.git"
  local custom_build="$ws_dir/compile.sh"

  # Clone repo directly into humanoid_ws if missing
  if [ ! -d "$repo_dir" ]; then
    echo "Cloning HumanoidMimicry repo into $ws_dir..."
    git clone git@github.com:TravisLRyan/HumanoidMimicry.git "$ws_dir"
  else
    echo "HumanoidMimicry already exists at $ws_dir"
  fi

  # Resolve dependencies
  cd "$ws_dir"
  echo "Resolving HumanoidMimicry dependencies with rosdep..."
  sudo rosdep init 2>/dev/null || true
  rosdep update || true
  rosdep install --from-paths src --ignore-src -r -y || true

  echo "HumanoidMimicry workspace setup complete at $ws_dir"
}
# --- main flow ---
main() {
  # Install net-tools if missing
  if nettools_present; then
    echo "'net-tools' already present. Skipping install."
  else
    echo "'net-tools' not found. Installing..."
    install_nettools
    echo "net-tools installed."
  fi
   #ssh server
   install_openssh_server
   ensure_sshd_running
   allow_firewall_ssh_if_active
   show_connection_hint

   #Git
   install_git

   #Ros2
   install_ros2

   #Ros2 Utilities
   install_ros2_utilities

   #Livox
   install_livox_sdk2

   #Unitree ROS
   clone_unitree_ros

   #Unitree ROS 2
   clone_unitree_ros2
   install_unitree_ros2_deps
   build_cyclonedds_for_foxy

   #Unitree Python SDK2
   install_unitree_sdk2_python
  
   #Humanoid Mimicry workspace
   setup_humanoid_ws
}

main "$@"

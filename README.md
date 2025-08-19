# Humanoid Mimicry Setup Script

This repository includes a Bash setup script that automates the installation and configuration of all dependencies, tools, and repositories required for the **HumanoidMimicry** project.

---

##  What the Script Does

The script performs the following steps automatically:

1. **System Tools**
   - Installs `net-tools` (ifconfig, netstat).
   - Installs and starts `ssh-agent`.
   - Installs and starts **OpenSSH server** for remote login.
   - Ensures **Git** is installed.

2. **ROS 2 Installation**
   - Detects Ubuntu version:
     - **20.04 (Focal)** → Installs **ROS 2 Foxy Desktop-Full**.
     - **22.04 (Jammy)** → Installs **ROS 2 Humble Desktop-Full**.
   - Sets up `rosdep` and adds ROS environment sourcing to your `~/.bashrc`.

3. **ROS 2 Utilities & Build Tools**
   - Installs common development tools (`build-essential`, `cmake`, `ninja-build`, `pkg-config`, etc.).
   - Installs Python build/testing tools (`colcon`, `rosdep`, `pytest`, etc.).
   - Installs common ROS 2 packages (`tf2-tools`, `joy`, `teleop-twist-keyboard`, etc.).
   - Installs libraries often required for robotics (`boost`, `eigen3`, `yaml-cpp`, `opencv`, etc.).

4. **Third-Party SDKs**
   - Clones, builds, and installs **Livox-SDK2** from source.
   - Clones **unitree_ros** (ROS 1 repo).
   - Clones **unitree_ros2** (ROS 2 repo).
     - Installs Unitree dependencies depending on ROS distro.
     - On Foxy: builds CycloneDDS from source in a dedicated workspace.

5. **Python SDKs**
   - Ensures Python ≥ 3.8 and `pip3`.
   - Installs Python dependencies (`cyclonedds==0.10.2`, `numpy`, `opencv-python`).
   - Clones and installs **unitree_sdk2_python**.

6. **Humanoid Mimicry Workspace**
   - Creates `~/humanoid_ws/src`.
   - Clones the **HumanoidMimicry** repo.
   - Runs `colcon build --symlink-install`.
   - Adds workspace sourcing (`source ~/humanoid_ws/install/setup.bash`) to your `~/.bashrc`.

---

##  Requirements

- Ubuntu **20.04 (Focal)** or **22.04 (Jammy)**.
- Internet connection.
- A GitHub account with **SSH keys configured** (required for cloning private/SSH repos like `unitree_ros`, `unitree_ros2`, and `HumanoidMimicry`).

---

##  How to Run

1. **Download the script**  
   Save the script file, e.g. `setup_humanoid.sh`, into your home directory.

2. **Make it executable**  
   ```bash
   chmod +x setup_humanoid.sh

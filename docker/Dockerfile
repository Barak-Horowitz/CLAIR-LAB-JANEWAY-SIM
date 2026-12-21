# syntax=docker/dockerfile:1
#
# The lab environment in one container: the Gazebo cell (UR5e, RG6, wrist
# RealSense, lab camera), MoveIt and the skill server (/lab_skills/execute).
#
#   docker build -f docker/Dockerfile -t janeway-env-lab .     # in the repo's top directory
#
# In JANEWAY_ENVIRONMENT_STACK, envs/lab.compose.yml builds and runs it.
# docker/start.sh is the container's process.
#
# The SAM 3 weights are not in the image (a gated licence). The skill server
# downloads them when it first starts, with $HF_TOKEN, into
# /root/.cache/huggingface (a volume in the compose file).

FROM osrf/ros:humble-desktop

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
ENV DEBIAN_FRONTEND=noninteractive

# The system packages: run/setup.sh's list, the README's simulation line, the
# Python packages of src/lab_replica/package.xml, and web_video_server (the
# cameras in a browser on a machine without a display).
RUN apt-get update && apt-get install -y \
        ros-humble-control-msgs ros-humble-controller-manager-msgs ros-humble-xacro \
        ros-humble-ur-description ros-humble-moveit-ros-move-group ros-humble-moveit-planners-ompl \
        ros-humble-moveit-kinematics ros-humble-moveit-simple-controller-manager \
        python3.10-venv python3-colcon-common-extensions \
        ros-humble-ros-gz-sim ros-humble-ros-gz-bridge ros-humble-ign-ros2-control \
        ros-humble-controller-manager ros-humble-joint-state-broadcaster \
        ros-humble-joint-trajectory-controller ros-humble-position-controllers \
        python3-numpy python3-yaml python3-opencv python3-pil python3-scipy \
        ros-humble-web-video-server \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /ws

# The .venv before the code, so that a code change does not install torch again.
# --system-site-packages: it sees ROS and Ubuntu's Python packages (as run/setup.sh makes it).
COPY requirements.txt .
RUN python3 -m venv --system-site-packages .venv \
    && .venv/bin/pip install --no-cache-dir --disable-pip-version-check -r requirements.txt

COPY . .
RUN source /opt/ros/humble/setup.bash && colcon build --symlink-install

# Every process uses the .venv's python (the nodes' "#!/usr/bin/env python3").
ENV LAB_REPLICA_WS=/ws \
    PATH=/ws/.venv/bin:$PATH \
    PYTHONUNBUFFERED=1

# run/setup.sh's final check, without the GPU (none at build time), plus
# Gazebo's command line and SAM 3's classes.
RUN source /opt/ros/humble/setup.bash && source install/setup.bash && ign gazebo --versions && python - <<'EOF'
import control_msgs.action  # noqa: F401
import controller_manager_msgs.srv  # noqa: F401
import cv2  # noqa: F401
import numpy
import rclpy  # noqa: F401
import scipy  # noqa: F401
import torch
import transformers
import yaml  # noqa: F401
from transformers import Sam3Model, Sam3Processor  # noqa: F401

from lab_replica import config
from lab_replica.robot.kinematics import URKinematics
from lab_replica.tamp import planner, task
from lab_replica.tamp.goal import parse_goal
from lab_skills_msgs.action import ExecuteAction  # noqa: F401

assert numpy.__version__.startswith("1."), f"numpy {numpy.__version__}: ROS Humble needs numpy 1"
print(f"lab_replica from {config.workspace_root()}")
URKinematics("ur5e")
print(f"torch {torch.__version__}, transformers {transformers.__version__}")
plan = task.solve(task.most_permissive_init(), parse_goal("(in-basket green-mug)")[0])
print(f"planner (UPF, {planner.ENGINE}): (in-basket green-mug) -> {' '.join(plan)}")
EOF

# Shells opened with docker exec get ROS, the workspace and the .venv.
RUN printf '%s\n' 'source /opt/ros/humble/setup.bash' 'source /ws/install/setup.bash' \
        'source /ws/.venv/bin/activate' >> /root/.bashrc

# web_video_server
EXPOSE 8080
CMD ["/ws/docker/start.sh"]

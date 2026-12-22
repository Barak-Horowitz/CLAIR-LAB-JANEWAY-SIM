#!/usr/bin/env bash
# The container's process (docker/Dockerfile): the simulated cell, then the
# skill server (and gazebo_truth_node with FULLY_OBSERVABLE_STATE=true), and
# web_video_server for the cameras. When one of them stops, the others are
# stopped and the container exits.
#
# Environment:
#   LAB_SCENE        the scene: a directory name in problems/, problems_tamp/ or
#                    problems_gen/ (default all_on_table: every item on the table)
#   LAB_GUI          true: also the Gazebo window (needs DISPLAY; default false)
#   FULLY_OBSERVABLE_STATE  true: also gazebo_truth_node, the true state on /sim/truth (default false)
#   LAB_SIM_TIMEOUT  seconds to wait for the cell to come up (default 600)
#   HF_TOKEN         for the skill server's first download of SAM 3

set -eo pipefail

source /opt/ros/humble/setup.bash
source /ws/install/setup.bash
source /ws/.venv/bin/activate

scene=${LAB_SCENE:-all_on_table}
gui=${LAB_GUI:-false}
fully_observable=${FULLY_OBSERVABLE_STATE:-false}
timeout=${LAB_SIM_TIMEOUT:-600}
sim_log=/tmp/sim.log
pids=()

stop_all() {
    trap - TERM INT
    kill -INT "${pids[@]}" 2>/dev/null || true
    wait || true
}
trap 'stop_all; exit 0' TERM INT

echo "[start.sh] scene $scene, gui $gui, fully observable state $fully_observable, ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-0}"
# A restarted container keeps the last run's log, whose "RG6 driver ready" would end the wait below at once.
rm -f "$sim_log"
ros2 launch lab_replica sim.launch.py problem:="$scene" gui:="$gui" > >(tee "$sim_log") 2>&1 &
pids+=($!)

# The cameras in a browser: http://<host>:8080
ros2 run web_video_server web_video_server --ros-args -p port:=8080 &
pids+=($!)

# The skill server needs the arm, the gripper and the camera: wait for them
# as solve.py does.
for ((t = 0; ; t++)); do
    grep -q "RG6 driver ready" "$sim_log" 2>/dev/null && break
    if ! kill -0 "${pids[0]}" 2>/dev/null; then
        echo "[start.sh] sim.launch.py exited"
        stop_all
        exit 1
    fi
    if ((t >= timeout)); then
        echo "[start.sh] the cell did not come up in ${timeout} s"
        stop_all
        exit 1
    fi
    sleep 1
done
echo "[start.sh] the cell is up after ${t} s"

if [ "$fully_observable" = true ]; then
    ros2 run lab_truth gazebo_truth_node &
    pids+=($!)
fi
ros2 run lab_replica skill_server.py --sim &
pids+=($!)

# Until one of them stops, or docker stop.
set +e
wait -n "${pids[@]}"
status=$?
echo "[start.sh] a process exited (status $status): stopping the others"
stop_all
exit "$status"

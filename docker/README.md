# The lab cell in a container

The simulated cell in one image: Gazebo (UR5e, RG6, wrist RealSense, the fixed lab camera),
MoveIt and the skill server. A task executor drives it through one ROS 2 action. In
[JANEWAY_ENVIRONMENT_STACK](https://github.com/Barak-Horowitz/JANEWAY_ENVIRONMENT_STACK) it is
container 3, built and started by `envs/lab.compose.yml`; the stack's `CONTRACTS.md` is the
contract it meets.

## Build

In the repo's top directory:
```bash
docker build -f docker/Dockerfile -t janeway-env-lab .
```
The SAM 3 weights are not in the image (a gated licence). The skill server downloads them
(3.4 GB) when it first starts, with `HF_TOKEN`, a Hugging Face token whose account has accepted
the `facebook/sam3` licence.

## Run

With an NVIDIA GPU (the NVIDIA Container Toolkit installed):
```bash
docker run --rm --init --gpus all --shm-size 2g \
    -e NVIDIA_DRIVER_CAPABILITIES=all -e HF_TOKEN=<token> -e ROS_DOMAIN_ID=<id> \
    -v hf_cache:/root/.cache/huggingface -p 8080:8080 janeway-env-lab
```
- `--init` reaps the processes `ros2 launch` and Gazebo leave behind.
- `--shm-size 2g`: Fast DDS passes the camera images through shared memory.
- `NVIDIA_DRIVER_CAPABILITIES=all`: Gazebo renders the cameras through EGL on the GPU.
- The `hf_cache` volume keeps the SAM 3 weights between runs.

Without a GPU (WSL2 with WSLg): drop `--gpus all` and `NVIDIA_DRIVER_CAPABILITIES`, and add
`-e LIBGL_ALWAYS_SOFTWARE=1`. For the Gazebo window, also `-e LAB_GUI=true`, the display
variables (`DISPLAY`, `WAYLAND_DISPLAY`, `XDG_RUNTIME_DIR=/mnt/wslg/runtime-dir`) and the
mounts `/tmp/.X11-unix` and `/mnt/wslg`. SAM 3 then runs on the CPU and the cameras are slow:
for wiring checks only.

The container is up when its log shows `ready: /lab_skills/execute`. `docker/start.sh` is its
process: it launches the cell, waits for the arm, the gripper and the camera, then starts the
skill server. When any of its processes stops, it stops the others and the container exits.

## Settings

| Environment variable | Default | Effect |
|---|---|---|
| `LAB_SCENE` | `all_on_table` | The scene: a folder name in `problems/`, `problems_tamp/` or `problems_gen/` |
| `LAB_GUI` | `false` | `true`: also the Gazebo window (needs a display) |
| `FULLY_OBSERVABLE_STATE` | `false` | `true`: also `gazebo_truth_node`, the true state on `/sim/truth`. The stack sets `true` |
| `LAB_SIM_TIMEOUT` | `600` | Seconds to wait for the cell to come up |
| `HF_TOKEN` | — | For the first download of SAM 3 |
| `ROS_DOMAIN_ID` | `0` | Must match the task executor's ROS side |

## What it provides

- **`/lab_skills/execute`** (`lab_skills_msgs/action/ExecuteAction`), the skill server. The goal
  is one PDDL action, `(<action> <item>)`. `src/lab_skills_msgs` must stay identical to the copy
  on the task executor's side.
- **Cameras** (`sensor_msgs/Image`): `/lab_camera/image` (fixed) and
  `/camera/camera/color/image_raw` (wrist). Also in a browser, through web_video_server:
  `http://<host>:8080`.
- **`/sim/truth`** (`std_msgs/String`, JSON `{"time": <epoch s>, "state": {<variable>: <value>}}`),
  from `src/lab_truth` when `FULLY_OBSERVABLE_STATE=true`. The variables are the `features`
  of the plan on the latched `/eaas/plan`; it publishes once a plan arrives.
- **`janeway_task/`**: the task in the task executor's format, `domain.pddl` plus a
  `<task>_problem.pddl` and `<task>_plan.txt` per task.

## By hand

In the running container (`docker exec -it <container> bash` loads ROS, the workspace and the
.venv):
```bash
ros2 action send_goal --feedback /lab_skills/execute lab_skills_msgs/action/ExecuteAction \
    "{action: '(<action> <item>)'}"
ros2 topic echo /lab_skills/status    # the skill server's current phase
```

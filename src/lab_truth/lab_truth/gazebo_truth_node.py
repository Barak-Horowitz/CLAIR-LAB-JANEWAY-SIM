"""The simulated cell's true state on /sim/truth.

Simulation only: the variables to publish come from the task executor's plan
(/eaas/plan). This is the one place the environment reads the plan; a real cell
has no truth to publish.

The plan message: std_msgs/String, JSON {"data": {"features": [{"variable", "values"}, ...]}}.
Each variable <object>.<predicate> comes from lab_replica's SimTruth facts:
  boolean       true when (predicate object) holds, or the argument-less
                (predicate): (robot-gripper-empty) for ur5e.robot-gripper-empty
  multi-valued  the value v of (predicate object v), else false

Publishes {"time": <epoch s>, "state": {variable: value}} on every change and at
least every publish_period seconds.
"""

import json
import sys
import threading
import time

import rclpy
from rclpy.executors import ExternalShutdownException, SingleThreadedExecutor
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, QoSProfile, ReliabilityPolicy
from std_msgs.msg import String

from lab_replica.tamp.sim_truth import SimTruth

# The plan is latched: a node that starts later still gets it.
PLAN_QOS = QoSProfile(depth=1, durability=DurabilityPolicy.TRANSIENT_LOCAL,
                      reliability=ReliabilityPolicy.RELIABLE)

# SimTruth's inputs: its reader is created once Gazebo publishes them all.
GAZEBO_TOPICS = ("/lab/model_poses", "/joint_states", "/rg6/grip_detected")


def variable_value(variable, values, facts):
    obj, pred = variable.lower().split(".", 1)
    if all(isinstance(v, bool) for v in values):
        return (pred, obj) in facts or (pred,) in facts
    for v in values:
        if (pred, obj, str(v).lower()) in facts:
            return v
    return False


class GazeboTruthNode(Node):
    def __init__(self):
        super().__init__("gazebo_truth")
        self.publish_period = float(self.declare_parameter("publish_period", 1.0).value)
        self.publisher = self.create_publisher(String, "/sim/truth", 10)
        self.create_subscription(String, "/eaas/plan", self._on_plan, PLAN_QOS)
        self.lock = threading.Lock()
        self.features = None
        self.failed = False
        self.truth = None
        threading.Thread(target=self._run, daemon=True).start()

    def _on_plan(self, msg):
        try:
            features = (json.loads(msg.data).get("data") or {}).get("features") or []
        except ValueError as e:
            self.get_logger().error(f"unreadable plan on /eaas/plan: {e}")
            return
        with self.lock:
            self.features = features
        self.get_logger().info(f"plan received: {len(features)} variables")

    def _run(self):
        log = self.get_logger()
        try:
            while rclpy.ok() and not all(self.count_publishers(t) for t in GAZEBO_TOPICS):
                log.info("waiting for Gazebo", throttle_duration_sec=10.0)
                time.sleep(0.5)
            # facts() spins SimTruth's node for about 1 s, so it gets a node of its own,
            # read in this worker thread.
            self.truth = SimTruth(rclpy.create_node("gazebo_truth_reader"))
            while rclpy.ok() and not self.truth.available():
                log.info("waiting for Gazebo's poses and the joint states", throttle_duration_sec=10.0)
            last, last_time = None, 0.0
            while rclpy.ok():
                facts = self.truth.facts()
                with self.lock:
                    features = self.features
                if features is None:
                    log.info("waiting for a plan on /eaas/plan", throttle_duration_sec=30.0)
                    continue
                state = {f["variable"]: variable_value(f["variable"], f.get("values") or [], facts)
                         for f in features}
                now = time.time()
                if state != last:
                    log.info(" ".join(f"{k}={v}" for k, v in state.items()
                                      if last is None or last.get(k) != v))
                if state != last or now - last_time >= self.publish_period:
                    self.publisher.publish(String(data=json.dumps({"time": now, "state": state})))
                    last, last_time = state, now
        except Exception as e:  # noqa: BLE001
            if rclpy.ok():
                log.error(f"{type(e).__name__}: {e}")
                self.failed = True
                rclpy.try_shutdown()


def main():
    rclpy.init()
    node = GazeboTruthNode()
    executor = SingleThreadedExecutor()
    executor.add_node(node)
    try:
        executor.spin()
    except (KeyboardInterrupt, ExternalShutdownException):
        pass
    finally:
        rclpy.try_shutdown()
    sys.exit(1 if node.failed else 0)


if __name__ == "__main__":
    main()

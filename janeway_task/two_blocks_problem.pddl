(define (problem two-blocks)
    (:domain lab-order-assembly)

    (:objects
        red-block blue-block - item
        ur5e - robot
    )

    (:init
        (on-table red-block)
        (on-table blue-block)
        (robot-gripper-empty ur5e)
    )

    (:goal (and
        (in-basket red-block)
        (in-basket blue-block)
    ))
)

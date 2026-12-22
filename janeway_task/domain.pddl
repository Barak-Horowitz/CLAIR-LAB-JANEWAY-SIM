(define (domain lab-order-assembly)
    (:requirements :strips :typing :durative-actions :duration-inequalities)
    (:types item robot)
    (:predicates
        (on-table ?i - item)
        (in-basket ?i - item)
        (robot-gripping ?i - item)
        (robot-gripper-empty ?r - robot)
    )

    ;uncontrollable
    (:durative-action pick-up
        :parameters (?r - robot ?i - item)
        :duration (and (>= ?duration 1) (<= ?duration 1000))
        :condition (and
            (at start (on-table ?i))
            (at start (robot-gripper-empty ?r))
        )
        :effect (and
            (at start (not (robot-gripper-empty ?r)))
            (at end (robot-gripping ?i))
            (at end (not (on-table ?i)))
        )
    )

    ;uncontrollable
    (:durative-action put-on-table
        :parameters (?r - robot ?i - item)
        :duration (and (>= ?duration 1) (<= ?duration 1000))
        :condition (and
            (at start (robot-gripping ?i))
        )
        :effect (and
            (at start (not (robot-gripping ?i)))
            (at end (on-table ?i))
            (at end (robot-gripper-empty ?r))
        )
    )

    ;uncontrollable
    (:durative-action put-in-basket
        :parameters (?r - robot ?i - item)
        :duration (and (>= ?duration 1) (<= ?duration 1000))
        :condition (and
            (at start (robot-gripping ?i))
        )
        :effect (and
            (at start (not (robot-gripping ?i)))
            (at end (in-basket ?i))
            (at end (robot-gripper-empty ?r))
        )
    )
)

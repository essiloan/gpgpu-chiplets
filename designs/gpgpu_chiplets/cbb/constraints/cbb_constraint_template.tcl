# CBB constraint intent template. This file is not sourced automatically.
# Replace every placeholder with an exact MAS-derived instance path and review
# the resulting collection size before applying a timing exception.

proc cbb_require_single_object {collection label} {
    set count [sizeof_collection $collection]
    if {$count != 1} {
        error "CBB constraint expected one object for $label, found $count"
    }
    return $collection
}

# 2FF synchronizer policy:
#   - clocks are defined and related at top level;
#   - only the asynchronous launch to first-stage D can be excepted;
#   - inter-stage setup/hold timing remains analyzed;
#   - do not false-path the whole synchronizer chain.

# Async FIFO policy:
#   - constrain Gray-pointer skew/max delay using the fastest participating clock;
#   - keep pointer synchronization chains recognizable;
#   - never waive the storage crossing by module-name wildcard alone.

# Bundled-data req/ack policy:
#   - request/ack levels use recognized synchronizer chains;
#   - payload uses an instance-specific stable-data/multicycle contract;
#   - do not blanket-false-path the payload bus.

# Reset policy:
#   - preserve recovery/removal analysis and synchronous release checks;
#   - review reset reconvergence and reset-during-traffic behavior separately.

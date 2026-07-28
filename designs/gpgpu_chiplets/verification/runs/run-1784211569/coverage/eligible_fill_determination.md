# Eligible-coverage fill — determination (run-1784211569)

Task: "add legal stimulus to eligible product RTL to reach line>=90 / branch>=80 / toggle>=70;
ONLY pursue if the audit shows it is mathematically reachable."

## Determination: toggle target is NOT mathematically reachable → do not stack exclusions, stay blocked.

The read-only denominator audit (`ceiling_analysis.json`) proves:
- The single authorized exclusion (M15 store_q.data/.check) removes **0 toggle points**
  (Verilator emits no toggle points for the large unpacked store_q array). Eligible toggle == raw toggle == **28.9%**.
- Absolute toggle ceiling, even if the ENTIRE (unauthorized) M15 behavioral model were removed:
  (13187−741)/(45636−4564) = **30.3%**. Still far below 70%.
- The toggle gap lives in product control logic (M14 13.1%) and wide synthesizable/frozen
  datapaths (other_project_RTL 41.5%, frozen_GPGPU 38.0%), which the directive FORBIDS excluding.

Because the toggle gate cannot be met this round under the authorized scope, no amount of
additional legal stimulus changes the release verdict (BLOCKED). Per the directive
("若仅排除M15非综合内部状态后，70% toggle仍在数学上不可达，不得继续叠加排除；提交精确ceiling分析并保持blocked")
and the resource-conservation directive, further large stimulus/rebuild effort is NOT pursued.

## What stimulus COULD recover (for the record, not pursued — would not change verdict)
Heavy constrained-random DRAM traffic could reach some product-control arrays
(`txn_id_q`, `queue_age_counter_q`, `lat_op_q`, `txn_len_q`, `txn_beat_q`, `open_row_q`),
optimistically ~+2200 toggle points system-wide → ~34% system toggle. Fault-only/wide buses
(`first_fault_snapshot[167:0]`, `tsv_wmask[127:0]`) and frozen 1024-bit datapaths remain
structurally hard. None of this reaches 70%.

## Honest eligible coverage (== raw, since 0 points excluded)
| metric | eligible = raw | target | met |
|---|---|---|---|
| line   | 77.8% (706/907)      | 90 | ✗ |
| branch | 68.7% (789/1148)     | 80 | ✗ |
| toggle | 28.9% (13187/45636)  | 70 | ✗ |

All 6 WP + E2E functional tests PASS (50/50); the shortfall is coverage completeness on
frozen/wide product logic, not a functional failure and not a stimulus-effort gap that legal
stimulus can close to target.

## Path forward (outside verification's authority — not expanded this round)
The toggle target for a chiplet dominated by frozen wide datapaths + behavioral models is only
reachable via one of: (1) an architecture-owned coverage-contract re-scope of toggle targets
for frozen-IP / behavioral models; (2) RTL/architecture changes reducing dead wide-datapath
toggle points (rtl/arch-needs-fix; RTL is frozen to verification); (3) a broader, separately
authorized eligibility policy. This round's authorization was narrow (M15 store_q.data/.check
only) and is NOT expanded.

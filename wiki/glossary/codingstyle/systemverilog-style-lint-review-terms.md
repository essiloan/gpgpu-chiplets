---
title: SystemVerilog Style Lint and Review Terms
type: glossary
status: reviewed
scope: Babel/cadence_harness
source_links:
  - "local:wiki/codingstyle/systemverilog/systemverilog-1800-language-subset-for-rtl.md"
  - "local:wiki/codingstyle/systemverilog/lowrisc-opentitan-rtl-style-contract.md"
  - "local:wiki/codingstyle/synthesizable-rtl/always-ff-comb-assignment-rules.md"
  - "local:wiki/codingstyle/synthesizable-rtl/combinational-defaults-latch-avoidance.md"
  - "local:wiki/codingstyle/review-checklists/enterprise-rtl-code-review-checklist.md"
  - "local:wiki/codingstyle/review-checklists/verible-lint-ci-gate.md"
source_quality: internal-derived
last_verified: 2026-07-09
flow_stages: [rtl, verification, synthesis]
topic_tags:
  - "area/rtl"
  - "area/digital-ic-design"
  - "concept/coding-style"
  - "concept/lint"
  - "concept/glossary"
confidence: high
---

# SystemVerilog Style Lint and Review Terms

This glossary defines style, lint and review terms used by the coding-style wiki. It does not make every legal SystemVerilog construct acceptable for the local synthesizable RTL subset.

## Style and Lint Terms

| term | aliases | definition | project use | do not confuse with |
|---|---|---|---|---|
| synthesizable subset | RTL subset | Language features allowed for synthesis and local tool compatibility. | Local codingstyle notes narrow legal SystemVerilog to a reviewable subset. | Full IEEE language legality. |
| `always_ff` | sequential block | SystemVerilog procedural block intended for flip-flop/sequential logic. | Preferred for sequential RTL when tool support is available. | Generic `always` block. |
| `always_comb` | combinational block | SystemVerilog block intended for combinational logic with inferred sensitivity. | Preferred for combinational RTL with default assignments. | Latch modeling. |
| blocking assignment | `=` | Procedural assignment that updates immediately in simulation scheduling. | Used carefully in combinational logic per local rules. | Nonblocking sequential assignment. |
| nonblocking assignment | `<=` | Procedural assignment scheduled for later update. | Preferred for sequential flops. | Combinational temporary assignment by default. |
| default assignment | default-first pattern | Assigning safe defaults before conditional overrides in combinational logic. | Required to avoid accidental latches and improve reviewability. | Reset value. |
| inferred latch | accidental latch | Level-sensitive storage inferred from incomplete combinational assignment. | Banned unless explicitly justified and reviewed. | Flip-flop. |
| `unique case` | unique/priority case | Case qualifier expressing coverage/exclusivity assumptions to tools. | Must match actual decoded state and verification assumptions. | Magic bug fix for incomplete cases. |
| enum state | enumerated FSM state | Named state type for finite-state machines. | Improves readability and lint/formal checks. | Arbitrary localparam encoding with no type. |
| package | SV package | Namespace for typedefs, parameters and shared declarations. | Must be ordered in filelists before users. | Include file dump. |
| interface | SV interface | Bundle of signals and optional modports/tasks for a protocol boundary. | Use only when local tool flow and style contract allow it. | Physical chiplet interface. |
| modport | interface role | Direction/role view of a SystemVerilog interface. | Helps distinguish requester/responder or driver/monitor roles. | Security mode. |
| parameter | elaboration config | Compile/elaboration-time setting. | Use for documented legal CBB configuration ranges. | Runtime CSR. |
| localparam | local constant | Non-overridable elaboration-time constant. | Use to derive widths/encodings from public parameters. | Software-visible register. |
| reset suffix | `_rst_ni`, `_rst_i` | Naming convention indicating reset polarity and direction. | Required for CDC/RDC readability and tooling. | Reset behavior proof. |
| clock suffix | `_clk_i` | Naming convention indicating clock input. | Supports filelist, CDC and review automation. | Generated clock definition in SDC. |
| lint rule | static check | Rule detecting style, syntax, structural or suspicious RTL patterns. | Verible and related tools form early quality gates. | Formal proof. |
| waiver | reviewed exception | Narrowly scoped exception to a lint/style/tool finding. | Must carry rationale, owner and expiration where possible. | Deleting or ignoring a finding. |
| severity | error/warning/info | Classification of finding urgency or flow impact. | Review checklists decide which severities block handoff. | Source confidence. |
| review checklist | code review gate | Structured list of issues to inspect before accepting RTL. | Enterprise checklist bridges architecture, interface, CDC, verification and synthesis concerns. | Personal preference list. |

## Project Guardrails

- A construct being legal SystemVerilog does not make it acceptable in the local RTL subset.
- Waivers must be narrower than a whole project or directory when practical.
- Style terms should not override frozen third-party RTL; wrappers and new RTL should follow local style.
- Review outcomes should cite findings, not only state "looks good".

## Read Next

| question | local note |
|---|---|
| What SV subset is allowed? | `wiki/codingstyle/systemverilog/systemverilog-1800-language-subset-for-rtl.md` |
| What style baseline is used? | `wiki/codingstyle/systemverilog/lowrisc-opentitan-rtl-style-contract.md` |
| How are assignments handled? | `wiki/codingstyle/synthesizable-rtl/always-ff-comb-assignment-rules.md` |
| How are latches avoided? | `wiki/codingstyle/synthesizable-rtl/combinational-defaults-latch-avoidance.md` |
| How are lint gates applied? | `wiki/codingstyle/review-checklists/verible-lint-ci-gate.md` |

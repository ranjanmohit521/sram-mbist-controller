# SRAM Memory BIST Controller

A synthesizable Verilog controller that tests an embedded SRAM with the March C- algorithm and reports where the first fault is. A fault-injection testbench measures its coverage over every cell and every ordered pair of cells.

**Result:** 163,312 of 163,312 targeted faults detected on a 16 x 8 memory, using 69 LUTs and 47 flip-flops for the controller.

## Architecture

```mermaid
flowchart LR
    F[Functional port] --> MX{Port mux}
    subgraph BIST [mbist_ctrl]
        FSM[Sequencer<br/>element, operation, address] --> DEC[March C- decode<br/>and data background]
        CMP[Comparator] --> DIAG[Fail flag, address,<br/>bits, March element]
    end
    DEC --> MX
    MX --> SRAM[(Single-port SRAM)]
    SRAM -- read data --> CMP
    DEC -- expected data --> CMP
    ST[bist_start] --> FSM
    FSM --> BD[bist_busy / bist_done]
```

| File | Purpose |
|---|---|
| `rtl/mbist_ctrl.v` | March C- sequencer, comparator and diagnosis registers |
| `rtl/mbist_wrapper.v` | Switches the SRAM between normal use and test |
| `tb/sram_fault_model.v` | Simulation-only SRAM with one injectable fault |
| `tb/tb_mbist.v` | Self-checking tests and the fault campaign |
| `scripts/synth.ys` | Yosys synthesis |

### Sequencer

```mermaid
stateDiagram-v2
    [*] --> IDLE
    IDLE --> RUN: start
    RUN --> RUN: next operation, address,<br/>element or background
    RUN --> DRAIN: last read issued
    DRAIN --> IDLE: last read compared, done = 1
```

### March C-

| Element | Address order | Operations |
|---|---|---|
| M0 | any | write 0 |
| M1 | up | read 0, write 1 |
| M2 | up | read 1, write 0 |
| M3 | down | read 0, write 1 |
| M4 | down | read 1, write 0 |
| M5 | any | read 0 |

One operation runs every clock, so a test takes `10 x depth x backgrounds + 2` clocks. That is 642 clocks for a 16 x 8 memory.

**Data backgrounds.** If every bit of a word is always written with the same value, a fault that makes one bit follow its neighbour can stay hidden. The sequence is therefore repeated with `0000`, `0101`, `0011` and so on, which is `log2(width) + 1` patterns.

## Results

Exhaustive single-fault injection, 16 x 8 memory, 4 backgrounds:

| Fault class | Injected | Detected | Coverage |
|---|---|---|---|
| Stuck-at | 256 | 256 | 100% |
| Transition | 256 | 256 | 100% |
| Address decoder | 240 | 240 | 100% |
| Inversion coupling | 32,512 | 32,512 | 100% |
| Idempotent coupling | 65,024 | 65,024 | 100% |
| State coupling | 65,024 | 65,024 | 100% |
| **Total** | **163,312** | **163,312** | **100%** |

What the extra backgrounds buy, on an 8 x 4 memory:

| Backgrounds | Clocks | Idempotent coupling | State coupling |
|---|---|---|---|
| 1 | 82 | 95.1% | 95.1% |
| 3 | 242 | 100% | 100% |

Controller size after Yosys synthesis for Xilinx 7-series:

| Memory | LUTs | Flip-flops |
|---|---|---|
| 16 x 8 | 69 | 47 |
| 1024 x 32 | 207 | 113 |

## Limits

- **Stuck-open faults** are mostly missed (12.5% on 16 x 8). March C- does not target them, because a cell that cannot be reached just repeats the previous read value.
- Data-retention faults are not tested; they need a pause between elements.
- The address-fault model covers one address being decoded as another.
- Results come from simulation and synthesis. The design has not been run on an FPGA.

## Run it

```bash
make test         # 8 x 4 memory, under a second to simulate
make test-large   # 16 x 8 memory, 163,312 faults
make synth        # Yosys area report
```

Needs [Verilator](https://verilator.org) 5 for the tests and [Yosys](https://yosyshq.net/yosys/) for synthesis. Results above are from Verilator 5.54 and Yosys 0.72.

## Interface

| Signal | Direction | Meaning |
|---|---|---|
| `bist_start` | in | Pulse to start; the test overwrites the memory |
| `bist_busy` | out | High while the controller owns the memory |
| `bist_done` | out | High after a test until the next start |
| `bist_fail` | out | At least one mismatch |
| `bist_fail_addr` | out | Address of the first mismatch |
| `bist_fail_bits` | out | Bits that differed |
| `bist_fail_elem` | out | March element that caught it |

Built with AI assistance.

## Reference

A. J. van de Goor, "Using March Tests to Test SRAMs," *IEEE Design & Test of Computers*, 1993.

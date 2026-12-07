# Custom ISA extensions: SADD and CPOP

Both instructions use the RISC-V custom-0 major opcode `0001011` and the R-type layout.

```
 31      25 24   20 19   15 14  12 11    7 6      0
+----------+-------+-------+------+-------+--------+
|  funct7  |  rs2  |  rs1  |funct3|  rd   | opcode |
+----------+-------+-------+------+-------+--------+
```

| Instruction | funct7 | rs2 | funct3 | opcode | Operation |
|---|---|---|---|---|---|
| `SADD rd, rs1, rs2` | `0000000` | rs2 | `000` | `0001011` | `rd = saturate(rs1 + rs2)` (signed) |
| `CPOP rd, rs1` | `0000000` | `00000` | `001` | `0001011` | `rd = number of set bits in rs1` (0 to 32) |

Any other funct7/funct3 combination under custom-0, and a CPOP with a non-zero rs2 field, decodes as an illegal instruction.

## SADD

The 32-bit operands are sign extended to 33 bits and added. If both operands have the same sign and the sum has the opposite sign, the result saturates: `0x7FFFFFFF` for positive overflow, `0x80000000` for negative overflow. Otherwise the result is the ordinary 32-bit sum.

| rs1 | rs2 | rd |
|---|---|---|
| `0x7FFFFFFF` | `0x00000001` | `0x7FFFFFFF` |
| `0x80000000` | `0xFFFFFFFF` | `0x80000000` |
| `0xFFFFFFFB` (-5) | `0x00000003` | `0xFFFFFFFE` (-2) |
| `0x7FFFFFFF` | `0x80000000` | `0xFFFFFFFF` |

## CPOP

| rs1 | rd |
|---|---|
| `0x00000000` | 0 |
| `0xFFFFFFFF` | 32 |
| `0x80000001` | 2 |
| `0xAAAAAAAA` | 16 |

## Example encodings

| Assembly | Word |
|---|---|
| `sadd x3, x1, x2` | `0x0020818B` |
| `cpop x7, x6` | `0x0003138B` |

## Where each extension lives and how it is verified

| Item | File |
|---|---|
| Decode (selects `RES_CUSTOM`, `CUSTOM_SADD` or `CPOP`, flags `uses_rs1/uses_rs2`) | `rtl/decoder.v`, verified by `tb_decoder` |
| Execution | `rtl/custom_alu_extension.v`, instantiated in `rtl/riscv_core.v` |
| Unit test (Phase 2 vectors, boundary cases, 20,000 random pairs against a behavioural model) | `tb/unit/tb_custom_alu_extension.v` |
| System test (SADD and CPOP in directed and random programs, with forwarding and load-use hazards, checked against the instruction-set model in `tb_riscv_core`) | `tb/unit/tb_riscv_core.v` |

Status of each test is recorded in `docs/TEST_RESULTS.md`.

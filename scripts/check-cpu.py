"""Compare both RTL retirement streams and physical stores against the Spike fixture."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile

BASE = 0x80000000
BUILD = Path("build")
ELF = BUILD / "rv32i_regression.elf"
GOLDEN = Path("tb/rv32i_spike.trace")


def masked(data, lanes):
    return sum(data & (0xff << (8 * i)) for i in range(4) if lanes & (1 << i))


def run_core(binary, image, pc, cause):
    args = [binary, f"+image={image}", f"+trap_pc={pc:x}", f"+cause={cause}"]
    output = subprocess.run(args, capture_output=True, text=True, timeout=15)
    if output.returncode or "PASS trap_pc=" not in output.stdout:
        raise RuntimeError(f"{args}\n{output.stdout}\n{output.stderr}")
    trace, stores = [], []
    for line in output.stdout.splitlines():
        if line.startswith("RET "):
            row = [int(x, 16) for x in line.split()[1:]]
            row[-1] = masked(row[-1], row[-2])
            trace.append(tuple(row))
        if line.startswith("STORE "):
            addr, lanes, data = (int(x, 16) for x in line.split()[1:])
            stores.append((addr, lanes, masked(data, lanes)))
    return trace, stores


def spike_trace(spike, end):
    with tempfile.NamedTemporaryFile(mode="w") as commands:
        commands.write(f"until pc 0 {end:x}\npc 0\nq\n")
        commands.flush()
        output = subprocess.run(
            [spike, "--isa=RV32I", "-m0x7ffff000:0x14000", "-d",
             f"--debug-cmd={commands.name}", "--log-commits", "--instructions=1000", ELF],
            capture_output=True, text=True, check=True, timeout=15)
    log = output.stdout + output.stderr
    if not re.search(rf"^0x{end:08x}$", log, re.M):
        raise RuntimeError(f"Spike did not reach test_done\n{log[-2000:]}")
    rows = []
    for pc, insn, suffix in re.findall(
            r"^core\s+0:\s+3 0x(\w+) \(0x(\w+)\)([^\n]*)", log, re.M):
        pc, insn = int(pc, 16), int(insn, 16)
        if pc < BASE:
            continue  # Skip Spike's reset ROM.
        register = re.search(r"\bx(\d+)\s+0x([0-9a-f]+)", suffix)
        rd, value = (int(register[1]), int(register[2], 16)) if register else (0, 0)
        addr = rmask = wmask = data = 0
        mem = re.search(r"\bmem 0x([0-9a-f]+)(?: 0x([0-9a-f]+))?", suffix)
        if mem:
            addr = int(mem[1], 16)
            offset = addr & 3
            addr &= ~3
            size = 1 << ((insn >> 12) & 3)
            lanes = ((1 << size) - 1) << offset
            if mem[2] is None:
                rmask = lanes
            else:
                wmask = lanes
                data = masked(int(mem[2], 16) << (offset * 8), lanes)
        rows.append((pc, insn, rd, value, addr, rmask, wmask, data))
    if not rows or rows[0][0] != BASE:
        raise RuntimeError("Spike commit log has no program entry")
    return [(r[0], r[1], nxt, *r[2:]) for r, nxt in
            zip(rows, [r[0] for r in rows[1:]] + [end])]


def compare(name, actual, expected):
    if actual != expected:
        for i, (a, b) in enumerate(zip(actual, expected)):
            if a != b:
                raise AssertionError(f"{name} entry {i}: actual {a}, expected {b}")
        raise AssertionError(f"{name}: got {len(actual)} entries, expected {len(expected)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sim-dir", type=Path, default=BUILD)
    parser.add_argument("--nm", default="riscv64-unknown-elf-nm")
    parser.add_argument("--spike")
    args = parser.parse_args()
    symbols = subprocess.check_output([args.nm, ELF], text=True)
    end = int(re.search(r"^([\da-f]+) \w test_done$", symbols, re.M)[1], 16)
    expected = [tuple(int(n, 16) for n in line.split())
                for line in GOLDEN.read_text().splitlines() if line and not line.startswith("#")]
    if args.spike:
        compare("live Spike vs saved trace", spike_trace(args.spike, end), expected)
        print(f"PASS live Spike: {len(expected)} retired instructions before EBREAK")
    stores = [(r[5], r[7], r[8]) for r in expected if r[7]]
    faults = [
        ("ecall", [0x00000073], 11), ("ebreak", [0x00100073], 3),
        ("illegal", [0xffffffff], 2), ("reserved_shift", [0x02001013], 2),
        ("jal_align", [0x002000ef], 0), ("jalr_align", [0x002000e7], 0),
        ("taken_align", [0x00000163], 0),
        ("untaken_align", [0x00001163, 0x00100073], 3),
        ("load_align", [0x00202083], 4), ("store_align", [0x000011a3], 6),
    ]
    for core in ("single", "pipeline"):
        binary = args.sim_dir / core / "Vtb_rv32i"
        trace, writes = run_core(binary, BUILD / "rv32i_regression.hex", end, 3)
        compare(f"{core} retire", trace, expected)
        compare(f"{core} bus stores", writes, stores)
        with tempfile.TemporaryDirectory() as temp:
            for name, words, cause in faults:
                image = Path(temp) / f"{name}.hex"
                # A younger store must never reach the bus after a precise trap.
                image.write_text("".join(f"{word:08x}\n" for word in [*words, 0x00002023]))
                retired, writes = run_core(binary, image, BASE + 4 * (len(words) - 1), cause)
                compare(name + " older PCs", [r[0] for r in retired],
                        [BASE + 4*i for i in range(len(words)-1)])
                compare(name + " writes", writes, [])
        print(f"PASS {core}: {len(trace)} retirements, {len(stores)} bus stores, {len(faults)} trap cases")


if __name__ == "__main__":
    main()

# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, FallingEdge, Timer, ClockCycles
import random

# ---------------------------------------------------------------------------
# Global shadow of uio_in -- lets rd_clk coroutine and test body share the
# 8-bit bus without stepping on each other (cocotb is single-threaded).
# ---------------------------------------------------------------------------
_uio = 0

def _set_bit(dut, bit, val):
    global _uio
    if val:
        _uio |= (1 << bit)
    else:
        _uio &= ~(1 << bit)
    dut.uio_in.value = _uio

async def _rd_clk_gen(dut, half_ns):
    """Toggle uio_in[2] (rd_clk) at the given half-period."""
    while True:
        _set_bit(dut, 2, 0)
        await Timer(half_ns, unit='ns')
        _set_bit(dut, 2, 1)
        await Timer(half_ns, unit='ns')

async def _reset(dut):
    """Full reset: deassert all enables, apply rst_n pulse."""
    global _uio
    _uio = 0
    dut.ena.value    = 1
    dut.rst_n.value  = 0
    dut.ui_in.value  = 0
    dut.uio_in.value = 0
    await Timer(120, unit='ns')
    dut.rst_n.value  = 1
    await Timer(60,  unit='ns')

async def _write_byte(dut, data):
    """Push one byte: drive data+wr_en on a wr_clk falling edge so they are
    stable at the next rising edge (no race with the capturing edge)."""
    await FallingEdge(dut.clk)
    dut.ui_in.value = data & 0xFF
    _set_bit(dut, 0, 1)              # wr_en = 1
    await RisingEdge(dut.clk)
    await Timer(1, unit='ns')        # tiny hold
    _set_bit(dut, 0, 0)              # wr_en = 0

async def _read_byte(dut, half_ns=None):
    """Pop one byte. The FIFO shows the head entry combinationally on uo_out,
    so sample it while rd_en is high, *before* the rd_clk edge that pops it.
    Returns -1 if uo_out is X/Z (e.g. reading an empty, never-written slot)."""
    await FallingEdge(dut.rd_clk_mon)
    _set_bit(dut, 1, 1)              # rd_en = 1
    await Timer(1, unit='ns')
    v = dut.uo_out.value
    val = int(v) if v.is_resolvable else -1
    await RisingEdge(dut.rd_clk_mon) # this edge pops the entry
    await Timer(1, unit='ns')
    _set_bit(dut, 1, 0)              # rd_en = 0
    return val

def _empty(dut): return (int(dut.uio_out.value) >> 4) & 1
def _full(dut):  return (int(dut.uio_out.value) >> 3) & 1


# ===========================================================================
# TEST 01 -- Reset state
# ===========================================================================
@cocotb.test()
async def test_01_reset_state(dut):
    """After reset: empty=1, full=0."""
    cocotb.start_soon(Clock(dut.clk, 20, unit='ns').start())
    cocotb.start_soon(_rd_clk_gen(dut, 20))
    await _reset(dut)
    await ClockCycles(dut.clk, 4)

    assert _empty(dut) == 1, f"[FAIL] empty should be 1, got {_empty(dut)}"
    assert _full(dut)  == 0, f"[FAIL] full should be 0, got {_full(dut)}"
    dut._log.info("[PASS] 01_reset_state")


# ===========================================================================
# TEST 02 -- Fill to full
# ===========================================================================
@cocotb.test()
async def test_02_fill_to_full(dut):
    """Write 8 items; full must assert, empty must deassert."""
    cocotb.start_soon(Clock(dut.clk, 20, unit='ns').start())
    cocotb.start_soon(_rd_clk_gen(dut, 20))
    await _reset(dut)

    for i in range(8):
        assert _full(dut) == 0, f"[FAIL] full premature at write {i}"
        await _write_byte(dut, 0xA0 + i)

    await Timer(300, unit='ns')   # allow sync to propagate
    assert _full(dut)  == 1, "[FAIL] full should be 1 after 8 writes"
    assert _empty(dut) == 0, "[FAIL] empty should be 0 after 8 writes"
    dut._log.info("[PASS] 02_fill_to_full")


# ===========================================================================
# TEST 03 -- Drain to empty
# ===========================================================================
@cocotb.test()
async def test_03_drain_to_empty(dut):
    """Write 8 items then read 8; empty must assert."""
    cocotb.start_soon(Clock(dut.clk, 20, unit='ns').start())
    cocotb.start_soon(_rd_clk_gen(dut, 20))
    await _reset(dut)

    for i in range(8):
        await _write_byte(dut, 0xB0 + i)
    await Timer(250, unit='ns')

    for i in range(8):
        assert _empty(dut) == 0, f"[FAIL] empty premature at read {i}"
        await _read_byte(dut, 20)

    await Timer(250, unit='ns')
    assert _empty(dut) == 1, "[FAIL] empty should be 1 after all reads"
    assert _full(dut)  == 0, "[FAIL] full should be 0 after all reads"
    dut._log.info("[PASS] 03_drain_to_empty")


# ===========================================================================
# TEST 04 -- Data integrity (FIFO ordering)
# ===========================================================================
@cocotb.test()
async def test_04_data_integrity(dut):
    """Read data must match written data in FIFO (first-in first-out) order."""
    cocotb.start_soon(Clock(dut.clk, 20, unit='ns').start())
    cocotb.start_soon(_rd_clk_gen(dut, 20))
    await _reset(dut)

    golden = [random.randint(0, 255) for _ in range(8)]
    dut._log.info(f"  Write sequence: {[hex(v) for v in golden]}")

    for d in golden:
        await _write_byte(dut, d)
    await Timer(300, unit='ns')

    for idx, expected in enumerate(golden):
        got = await _read_byte(dut, 20)
        assert got == expected, \
            f"[FAIL] idx={idx} expected=0x{expected:02X} got=0x{got:02X}"

    dut._log.info("[PASS] 04_data_integrity")


# ===========================================================================
# TEST 05 -- Overflow protection
# ===========================================================================
@cocotb.test()
async def test_05_overflow_protection(dut):
    """Extra writes when FIFO is full must be silently dropped."""
    cocotb.start_soon(Clock(dut.clk, 20, unit='ns').start())
    cocotb.start_soon(_rd_clk_gen(dut, 20))
    await _reset(dut)

    golden = list(range(0x10, 0x18))
    for d in golden:
        await _write_byte(dut, d)
    await Timer(250, unit='ns')
    assert _full(dut) == 1, "[FAIL] should be full before overflow test"

    # 3 extra writes -- should be ignored
    for _ in range(3):
        await _write_byte(dut, 0xFF)
    await Timer(200, unit='ns')

    # Read back must still return original 8 values
    for idx, expected in enumerate(golden):
        got = await _read_byte(dut, 20)
        assert got == expected, \
            f"[FAIL] overflow corrupted idx={idx}: expected=0x{expected:02X} got=0x{got:02X}"

    dut._log.info("[PASS] 05_overflow_protection")


# ===========================================================================
# TEST 06 -- Underflow protection
# ===========================================================================
@cocotb.test()
async def test_06_underflow_protection(dut):
    """Reads from empty FIFO must not corrupt state; FIFO must still work after."""
    cocotb.start_soon(Clock(dut.clk, 20, unit='ns').start())
    cocotb.start_soon(_rd_clk_gen(dut, 20))
    await _reset(dut)

    # Read from empty (rd_ctrl blocks increment when empty=1)
    for _ in range(3):
        await _read_byte(dut, 20)
    await Timer(100, unit='ns')
    assert _empty(dut) == 1, "[FAIL] should still be empty after underflow reads"

    # Must still function normally
    await _write_byte(dut, 0x42)
    await Timer(250, unit='ns')
    got = await _read_byte(dut, 20)
    assert got == 0x42, f"[FAIL] expected 0x42 after underflow test, got 0x{got:02X}"
    dut._log.info("[PASS] 06_underflow_protection")


# ===========================================================================
# TEST 07 -- Simultaneous read + write (streaming)
# ===========================================================================
@cocotb.test()
async def test_07_simultaneous_rw(dut):
    """wr_en and rd_en asserted together -- pointers must stay consistent."""
    cocotb.start_soon(Clock(dut.clk, 20, unit='ns').start())
    cocotb.start_soon(_rd_clk_gen(dut, 20))
    await _reset(dut)

    # Pre-fill half
    for i in range(4):
        await _write_byte(dut, 0x30 + i)
    await Timer(200, unit='ns')

    # Both enables high for 8 wr_clk cycles
    _set_bit(dut, 0, 1)   # wr_en
    _set_bit(dut, 1, 1)   # rd_en
    for i in range(8):
        await RisingEdge(dut.clk)
        dut.ui_in.value = 0x50 + i
    _set_bit(dut, 0, 0)
    _set_bit(dut, 1, 0)
    await Timer(300, unit='ns')

    # No X/Z on outputs
    assert dut.uo_out.value.is_resolvable, "[FAIL] rd_data has X/Z during simultaneous RW"
    assert dut.uio_out.value.is_resolvable, "[FAIL] uio_out has X/Z"
    dut._log.info("[PASS] 07_simultaneous_rw")


# ===========================================================================
# TEST 08 -- Mid-operation reset
# ===========================================================================
@cocotb.test()
async def test_08_mid_op_reset(dut):
    """Reset during active write must cleanly restore empty=1, full=0."""
    cocotb.start_soon(Clock(dut.clk, 20, unit='ns').start())
    cocotb.start_soon(_rd_clk_gen(dut, 20))
    await _reset(dut)

    for i in range(4):
        await _write_byte(dut, 0xC0 + i)

    # Apply reset mid-operation
    dut.rst_n.value = 0
    await Timer(80, unit='ns')
    dut.rst_n.value = 1
    _set_bit(dut, 0, 0)   # clear wr_en
    await Timer(120, unit='ns')

    assert _empty(dut) == 1, "[FAIL] post-reset: empty should be 1"
    assert _full(dut)  == 0, "[FAIL] post-reset: full should be 0"

    # Verify normal operation resumes
    await _write_byte(dut, 0xBE)
    await Timer(250, unit='ns')
    got = await _read_byte(dut, 20)
    assert got == 0xBE, f"[FAIL] post-reset data mismatch: expected 0xBE got 0x{got:02X}"
    dut._log.info("[PASS] 08_mid_op_reset")


# ===========================================================================
# TEST 09 -- Asymmetric clocks (5:1 ratio stress)
# ===========================================================================
@cocotb.test()
async def test_09_asymmetric_clocks(dut):
    """wr_clk=50MHz, rd_clk=10MHz (5:1 ratio) -- stresses CDC synchronizers."""
    cocotb.start_soon(Clock(dut.clk, 20,  unit='ns').start())   # 50 MHz
    cocotb.start_soon(_rd_clk_gen(dut, 50))                       # 10 MHz
    await _reset(dut)
    await Timer(300, unit='ns')

    test_data = [random.randint(0, 255) for _ in range(8)]
    dut._log.info(f"  Async clock test data: {[hex(v) for v in test_data]}")

    # Write at 50 MHz
    for d in test_data:
        await _write_byte(dut, d)

    # Wait for full to propagate through synchronizer (3+ rd_clk cycles)
    await Timer(700, unit='ns')
    assert _full(dut) == 1, "[FAIL] should be full after 8 writes at 50MHz"

    # Read at 10 MHz
    for idx, expected in enumerate(test_data):
        got = await _read_byte(dut, 50)
        assert got == expected, \
            f"[FAIL] 5:1 ratio test: idx={idx} expected=0x{expected:02X} got=0x{got:02X}"

    await Timer(300, unit='ns')
    assert _empty(dut) == 1, "[FAIL] should be empty after all reads at 10MHz"
    dut._log.info("[PASS] 09_asymmetric_clocks (5:1 ratio)")


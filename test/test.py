import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles


@cocotb.test()
async def test_hart_infinity_loop_and_soc(dut):
    clock = Clock(dut.clk, 20, units="ns")
    cocotb.start_soon(clock.start())

    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)

    for cycle in range(64):
        dut.ui_in.value = (cycle * 3 + 1) & 0xFF
        dut.uio_in.value = 0x01
        await ClockCycles(dut.clk, 2)

    uo_str = str(dut.uo_out.value)
    uio_str = str(dut.uio_out.value)
    assert "x" not in uo_str.lower() and "z" not in uo_str.lower(), f"Invalid uo_out: {uo_str}"
    assert "x" not in uio_str.lower() and "z" not in uio_str.lower(), f"Invalid uio_out: {uio_str}"
